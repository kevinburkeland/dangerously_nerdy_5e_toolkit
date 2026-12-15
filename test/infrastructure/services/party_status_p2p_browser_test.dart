@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/character_status_writer.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/local_wifi_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_telemetry_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import '../../test_doubles/in_memory_relay_hub.dart';
import '../../test_doubles/loopback_signaling.dart';

class _FixedTimePort implements INetworkTimePort {
  final int Function() _nowMs;
  _FixedTimePort(this._nowMs);

  @override
  Future<int> getNetworkTimeMs() async => _nowMs();
}

class _NoopSessionStarter implements RoomSessionStarter {
  @override
  final RoomSyncOrchestrator orchestrator;

  _NoopSessionStarter(this.orchestrator);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  void start({required bool isHost}) {
    orchestrator.startSynchronization(isHost: isHost);
  }
}

class _InMemoryStatusCampaignRepo implements ICampaignRepository {
  final Map<String, CampaignProfile> _profiles = {};
  String? _activeId;
  final _activeCtrl = StreamController<CampaignProfile?>.broadcast();
  final _allCtrl = StreamController<List<CampaignProfile>>.broadcast();

  _InMemoryStatusCampaignRepo(CampaignProfile initial) {
    _profiles[initial.id] = initial;
    _activeId = initial.id;
  }

  @override
  String? get activeProfileId => _activeId;

  @override
  CampaignProfile? get activeProfile =>
      _activeId == null ? null : _profiles[_activeId!];

  @override
  List<CampaignProfile> get allProfiles => _profiles.values.toList();

  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => allProfiles;

  @override
  Future<CampaignProfile?> getProfile(String id) async => _profiles[id];

  @override
  Future<CampaignProfile?> getActiveProfile() async => activeProfile;

  @override
  Future<void> putProfile(CampaignProfile profile) async {
    _profiles[profile.id] = profile;
    if (_activeId == profile.id || _activeId == null) {
      _activeId = profile.id;
      if (!_activeCtrl.isClosed) _activeCtrl.add(profile);
    }
    if (!_allCtrl.isClosed) _allCtrl.add(allProfiles);
  }

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) async {
    final current = _profiles[id];
    if (current == null) throw StateError('Profile $id not found');
    final next = transform(current);
    await putProfile(next);
    return next;
  }

  @override
  Future<void> deleteProfile(String id) async {
    _profiles.remove(id);
    if (_activeId == id) {
      _activeId = null;
      if (!_activeCtrl.isClosed) _activeCtrl.add(null);
    }
    if (!_allCtrl.isClosed) _allCtrl.add(allProfiles);
  }

  @override
  Future<void> setActiveProfileId(String id) async {
    _activeId = id;
    if (!_activeCtrl.isClosed) _activeCtrl.add(activeProfile);
  }

  @override
  Stream<CampaignProfile?> watchActiveProfile() => _activeCtrl.stream;

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => _allCtrl.stream;

  void dispose() {
    _activeCtrl.close();
    _allCtrl.close();
  }
}

class _CountingBroadcastRouter extends CascadingTransportRouter {
  int outgoingFullProfileBroadcasts = 0;

  _CountingBroadcastRouter({
    required super.localWifiAdapter,
    required super.webRtcAdapter,
    required super.firebaseFallbackAdapter,
    required super.timings,
    required super.nowMs,
  });

  @override
  Future<void> broadcastPayload(String jsonPayload) {
    try {
      final decoded = jsonDecode(jsonPayload);
      if (decoded is Map && decoded['type'] == 'crdt_campaign_profile') {
        outgoingFullProfileBroadcasts++;
      }
    } catch (_) {}
    return super.broadcastPayload(jsonPayload);
  }
}

const _statusTestTimings = TransportTimings(
  unreachableGrace: Duration(seconds: 2),
  knownPeerWindow: Duration(seconds: 30),
  relayHeartbeatInterval: Duration(seconds: 1),
  evaluationInterval: Duration(milliseconds: 250),
  reconnectBackoffSchedule: [Duration(seconds: 1), Duration(seconds: 2)],
  reconnectSteadyInterval: Duration(seconds: 4),
  offerTimeout: Duration(seconds: 3),
);

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
  Duration pollInterval = const Duration(milliseconds: 50),
}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('Condition not met within $timeout');
    }
    await Future<void>.delayed(pollInterval);
  }
}

CampaignProfile _makeSharedInitialProfile(String roomCode) {
  return CampaignProfile.placeholder(
    id: 'camp_$roomCode',
    roomCode: roomCode,
    name: 'Browser Status Room $roomCode',
    stagingTitle: 'Tavern',
    rulesetId: 'dnd5e_2024',
    createdAt: DateTime.utc(2026, 12, 6),
    lastPlayedAt: DateTime.utc(2026, 12, 6),
  );
}

CharacterTelemetryDto _makeStatusDto(String slug, String name, int hp) {
  return CharacterTelemetryDto(
    id: slug,
    name: name,
    speciesSlug: 'human',
    classPointers: const [
      ClassLevelPointerDto(classSlug: 'fighter', level: 5),
    ],
    currentHp: hp,
    maxHp: 45,
    tempHp: 0,
    armorClass: 16,
    speed: 30,
    level: 5,
    passivePerception: 12,
    exhaustionLevel: 0,
    deathSaveSuccesses: 0,
    deathSaveFailures: 0,
    conditions: const ['Blessed'],
    rulesEdition: 'v2024',
    timestamp: 0,
  );
}

class _StatusDevice {
  final String nodeId;
  final WebRtcMeshAdapter rtc;
  final _CountingBroadcastRouter router;
  final _InMemoryStatusCampaignRepo repo;
  final StatefulHlcClock clock;
  final RoomSyncOrchestrator orchestrator;

  _StatusDevice._({
    required this.nodeId,
    required this.rtc,
    required this.router,
    required this.repo,
    required this.clock,
    required this.orchestrator,
  });

  static _StatusDevice create({
    required String nodeId,
    required CampaignProfile initialProfile,
    required LoopbackSignalingHub sigHub,
    required InMemoryRelayHub relayHub,
    required int Function() nowMs,
    Map<String, dynamic>? rtcConfiguration,
  }) {
    final rtc = WebRtcMeshAdapter(
      signalingAdapter: LoopbackSignaling(sigHub),
      nowMs: nowMs,
      offerTimeout: _statusTestTimings.offerTimeout,
      rtcConfiguration: rtcConfiguration,
    );
    final router = _CountingBroadcastRouter(
      localWifiAdapter: LocalWifiTransportAdapter(),
      webRtcAdapter: rtc,
      firebaseFallbackAdapter: relayHub.createAdapter(nodeId),
      timings: _statusTestTimings,
      nowMs: nowMs,
    );
    final repo = _InMemoryStatusCampaignRepo(initialProfile);
    final clockSync = ClockSyncService(networkTimePort: _FixedTimePort(nowMs));
    final reconciliation = RoomStateReconciliationService(
      networkTimeProvider: nowMs,
    );
    final diceService = DiceRoomService.newInstance();
    final replica = ReplicaId(nodeId);
    final clock = StatefulHlcClock(replicaId: replica, timeProvider: nowMs);
    final orchestrator = RoomSyncOrchestrator(
      router: router,
      campaignRepo: repo,
      reconciliationService: reconciliation,
      clockSyncService: clockSync,
      diceRoomService: diceService,
      payloadMapper: const RoomSyncPayloadMapper(),
      localTimeProvider: nowMs,
      replicaId: replica,
      clock: clock,
    );
    diceService.bind(
      transport: router,
      orchestrator: orchestrator,
      sessionStarter: _NoopSessionStarter(orchestrator),
      nowMs: nowMs,
    );
    return _StatusDevice._(
      nodeId: nodeId,
      rtc: rtc,
      router: router,
      repo: repo,
      clock: clock,
      orchestrator: orchestrator,
    );
  }

  Future<void> join(String roomCode) async {
    await router.initializeRoom(roomCode, nodeId);
    orchestrator.startSynchronization(isHost: false);
  }

  Future<bool> writeStatus(CharacterTelemetryDto dto) {
    final profileId = repo.activeProfileId!;
    return writeCharacterStatus(
      repo: repo,
      profileId: profileId,
      characterSlug: dto.id,
      statusJson: encodeCharacterStatus(dto),
      nextTimestamp: clock.nextTimestamp,
      validateStatus: validateCharacterStatusForWriter,
      logSink: const ForwardingLoggingServiceSink(),
    );
  }

  Future<void> dispose() async {
    orchestrator.stopSynchronization();
    await router.disconnect();
    repo.dispose();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'TS1 two devices: A writes status over WebRTC with 0 relay writes and writing same status again broadcasts nothing',
    () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      int nowMs() => DateTime.now().millisecondsSinceEpoch;
      const roomCode = 'TS1ROOM';
      final initial = _makeSharedInitialProfile(roomCode);

      final devA = _StatusDevice.create(
        nodeId: 'node-a',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devB = _StatusDevice.create(
        nodeId: 'node-b',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );

      try {
        await devA.join(roomCode);
        await devB.join(roomCode);

        await _waitFor(() =>
            devA.rtc.openPeers.contains('node-b') &&
            devB.rtc.openPeers.contains('node-a'));

        final dto = _makeStatusDto('hero-a', 'Aria Vance', 31);
        final expectedJson = encodeCharacterStatus(dto);
        final wrote = await devA.writeStatus(dto);
        expect(wrote, isTrue);

        await _waitFor(
          () => devB.repo.activeProfile?.partyStatusOf('hero-a') == expectedJson,
        );

        final receivedJson = devB.repo.activeProfile!.partyStatusOf('hero-a')!;
        final check = checkCharacterStatus(
          characterSlug: 'hero-a',
          statusJson: receivedJson,
        );
        expect(check, isA<CharacterStatusAccepted>());
        expect((check as CharacterStatusAccepted).dto.currentHp, equals(31));
        expect(relayHub.totalWrites(), equals(0));

        // Writing the exact same status again must not broadcast a new full profile.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final broadcastsBefore = devA.router.outgoingFullProfileBroadcasts;
        final wroteAgain = await devA.writeStatus(dto);
        expect(wroteAgain, isFalse);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(devA.router.outgoingFullProfileBroadcasts, equals(broadcastsBefore));
        expect(relayHub.totalWrites(), equals(0));
      } finally {
        await devA.dispose();
        await devB.dispose();
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'TS2 late joiner: A writes status alone, B joins later and receives it via Trigger C full profile with 0 relay writes',
    () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      int nowMs() => DateTime.now().millisecondsSinceEpoch;
      const roomCode = 'TS2ROOM';
      final initial = _makeSharedInitialProfile(roomCode);

      final devA = _StatusDevice.create(
        nodeId: 'node-a',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devB = _StatusDevice.create(
        nodeId: 'node-b',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );

      try {
        await devA.join(roomCode);
        final dto = _makeStatusDto('hero-late', 'Kaelen Stone', 27);
        final expectedJson = encodeCharacterStatus(dto);
        expect(await devA.writeStatus(dto), isTrue);
        expect(relayHub.totalWrites(), equals(0));

        await devB.join(roomCode);
        await _waitFor(() =>
            devA.rtc.openPeers.contains('node-b') &&
            devB.rtc.openPeers.contains('node-a'));

        await _waitFor(
          () => devB.repo.activeProfile?.partyStatusOf('hero-late') == expectedJson,
        );
        expect(relayHub.totalWrites(), equals(0));
      } finally {
        await devA.dispose();
        await devB.dispose();
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'TS3 the relay: blocked peer C exchanges status with A and B over relay while A and B keep direct WebRTC',
    () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      int nowMs() => DateTime.now().millisecondsSinceEpoch;
      const roomCode = 'TS3ROOM';
      final initial = _makeSharedInitialProfile(roomCode);

      final devA = _StatusDevice.create(
        nodeId: 'node-a',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devB = _StatusDevice.create(
        nodeId: 'node-b',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devC = _StatusDevice.create(
        nodeId: 'node-c',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
        rtcConfiguration: const {
          'iceServers': <Map<String, Object?>>[],
          'iceTransportPolicy': 'relay',
        },
      );

      try {
        await devA.join(roomCode);
        await devB.join(roomCode);
        await devC.join(roomCode);

        await _waitFor(() =>
            devA.rtc.openPeers.contains('node-b') &&
            devB.rtc.openPeers.contains('node-a'));

        // Wait past unreachableGrace (2s) so relay fallback activates for unreachable C.
        await Future<void>.delayed(const Duration(seconds: 3));
        expect(devC.rtc.openPeers, isEmpty);

        final dtoC = _makeStatusDto('hero-c', 'Dorian Ash', 19);
        final jsonC = encodeCharacterStatus(dtoC);
        expect(await devC.writeStatus(dtoC), isTrue);

        await _waitFor(() =>
            devA.repo.activeProfile?.partyStatusOf('hero-c') == jsonC &&
            devB.repo.activeProfile?.partyStatusOf('hero-c') == jsonC);

        final dtoA = _makeStatusDto('hero-a3', 'Seraphina Dawn', 42);
        final jsonA = encodeCharacterStatus(dtoA);
        expect(await devA.writeStatus(dtoA), isTrue);

        await _waitFor(
          () => devC.repo.activeProfile?.partyStatusOf('hero-a3') == jsonA,
        );

        expect(devC.rtc.openPeers, isEmpty);
        expect(devA.rtc.openPeers, contains('node-b'));
        expect(devB.rtc.openPeers, contains('node-a'));
        expect(relayHub.totalWrites(), greaterThan(0));
      } finally {
        await devA.dispose();
        await devB.dispose();
        await devC.dispose();
      }
    },
    timeout: const Timeout(Duration(seconds: 40)),
  );
}
