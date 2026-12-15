@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/party_loot_writer.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/local_wifi_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_event_helpers.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_codec.dart';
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

class _InMemoryVaultCampaignRepo implements ICampaignRepository {
  final Map<String, CampaignProfile> _profiles = {};
  String? _activeId;
  final _activeCtrl = StreamController<CampaignProfile?>.broadcast();
  final _allCtrl = StreamController<List<CampaignProfile>>.broadcast();

  _InMemoryVaultCampaignRepo(CampaignProfile initial) {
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
  int lastFullProfilePayloadLength = 0;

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
      if (decoded is Map && decoded['type'] == 'room_sync_full') {
        outgoingFullProfileBroadcasts++;
        lastFullProfilePayloadLength = jsonPayload.length;
      }
    } catch (_) {}
    return super.broadcastPayload(jsonPayload);
  }
}

const _vaultTestTimings = TransportTimings(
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
    name: 'Browser Vault Room $roomCode',
    stagingTitle: 'Vault Hall',
    rulesetId: 'dnd5e_2024',
    createdAt: DateTime.utc(2026, 12, 7),
    lastPlayedAt: DateTime.utc(2026, 12, 7),
  );
}

PartyLootItem _makeLootItem(
  String id, {
  required String name,
  String category = 'gem',
  int count = 1,
  double gpValue = 50.0,
  String? source,
  DateTime? createdAt,
}) {
  final created = createdAt ?? DateTime.utc(2026, 12, 7, 12, 0);
  return PartyLootItem(
    id: id,
    name: name,
    category: category,
    count: count,
    gpValue: gpValue,
    sourceTableOrMonster: source,
    createdAt: created,
    expiresAt: created.add(const Duration(days: 365)),
  );
}

class _VaultDevice {
  final String nodeId;
  final WebRtcMeshAdapter rtc;
  final _CountingBroadcastRouter router;
  final _InMemoryVaultCampaignRepo repo;
  final StatefulHlcClock clock;
  final RoomSyncOrchestrator orchestrator;

  _VaultDevice._({
    required this.nodeId,
    required this.rtc,
    required this.router,
    required this.repo,
    required this.clock,
    required this.orchestrator,
  });

  static _VaultDevice create({
    required String nodeId,
    required CampaignProfile initialProfile,
    required LoopbackSignalingHub sigHub,
    required InMemoryRelayHub relayHub,
    required int Function() nowMs,
  }) {
    final rtc = WebRtcMeshAdapter(
      signalingAdapter: LoopbackSignaling(sigHub),
      nowMs: nowMs,
      offerTimeout: _vaultTestTimings.offerTimeout,
    );
    final router = _CountingBroadcastRouter(
      localWifiAdapter: LocalWifiTransportAdapter(),
      webRtcAdapter: rtc,
      firebaseFallbackAdapter: relayHub.createAdapter(nodeId),
      timings: _vaultTestTimings,
      nowMs: nowMs,
    );
    final repo = _InMemoryVaultCampaignRepo(initialProfile);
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
    return _VaultDevice._(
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

  Future<LootWriteResult> writeLoot({
    required String roomCode,
    required PartyLootItem item,
    required String playerName,
    DateTime? eventTime,
  }) {
    final profileId = repo.activeProfileId!;
    return writeLootChange(
      repo: repo,
      profileId: profileId,
      lootId: item.id,
      change: (_) => LootChangeApply(item),
      event: (_, after) => buildPartyEvent(
        roomCode: roomCode,
        type: 'itemAdd',
        playerName: playerName,
        details: 'Added ${after.count}x ${after.name} to party vault.',
        timestamp: eventTime ?? DateTime.utc(2026, 12, 7, 12, 0),
      ),
      nextTimestamp: clock.nextTimestamp,
      encodeItem: encodeLootItem,
      checkItem: checkLootItemForWriter,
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
    'TL1 two devices: A adds loot item over WebRTC with 0 relay writes and writing same item again broadcasts nothing',
    () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      int nowMs() => DateTime.now().millisecondsSinceEpoch;
      const roomCode = 'TL1ROOM';
      final initial = _makeSharedInitialProfile(roomCode);

      final devA = _VaultDevice.create(
        nodeId: 'node-a',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devB = _VaultDevice.create(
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

        final item = _makeLootItem('loot_tl1_1', name: 'Azurite', gpValue: 10.0);
        final expectedJson = encodeLootItem(item);
        final res = await devA.writeLoot(
          roomCode: roomCode,
          item: item,
          playerName: 'DM',
        );
        expect(res.status, equals(LootWriteStatus.written));

        await _waitFor(
          () => devB.repo.activeProfile?.partyLootItemOf('loot_tl1_1') == expectedJson,
        );

        final receivedJson = devB.repo.activeProfile!.partyLootItemOf('loot_tl1_1')!;
        final checked = checkLootItem(lootId: 'loot_tl1_1', itemJson: receivedJson);
        expect(checked, isA<PartyLootAccepted>());
        expect((checked as PartyLootAccepted).item.name, equals('Azurite'));
        expect(
          devB.repo.activeProfile!.changeLog.any((e) => e.type == 'itemAdd'),
          isTrue,
        );
        expect(relayHub.totalWrites(), equals(0));

        // Writing the exact same item again must not broadcast a new full profile.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final broadcastsBefore = devA.router.outgoingFullProfileBroadcasts;
        final resAgain = await devA.writeLoot(
          roomCode: roomCode,
          item: item,
          playerName: 'DM',
        );
        expect(resAgain.status, equals(LootWriteStatus.unchanged));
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
    'TL2 late joiner: A adds two items alone, B joins later and receives both items and events via Trigger C with 0 relay writes',
    () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      int nowMs() => DateTime.now().millisecondsSinceEpoch;
      const roomCode = 'TL2ROOM';
      final initial = _makeSharedInitialProfile(roomCode);

      final devA = _VaultDevice.create(
        nodeId: 'node-a',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devB = _VaultDevice.create(
        nodeId: 'node-b',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );

      try {
        await devA.join(roomCode);

        final item1 = _makeLootItem('loot_tl2_1', name: 'Silver Ring', gpValue: 25.0);
        final item2 = _makeLootItem(
          'loot_tl2_2',
          name: 'Gold Ewer',
          category: 'art',
          gpValue: 250.0,
        );
        expect(
          (await devA.writeLoot(
            roomCode: roomCode,
            item: item1,
            playerName: 'DM',
            eventTime: DateTime.utc(2026, 12, 7, 12, 1),
          ))
              .status,
          equals(LootWriteStatus.written),
        );
        expect(
          (await devA.writeLoot(
            roomCode: roomCode,
            item: item2,
            playerName: 'DM',
            eventTime: DateTime.utc(2026, 12, 7, 12, 2),
          ))
              .status,
          equals(LootWriteStatus.written),
        );
        expect(relayHub.totalWrites(), equals(0));

        await devB.join(roomCode);
        await _waitFor(() =>
            devA.rtc.openPeers.contains('node-b') &&
            devB.rtc.openPeers.contains('node-a'));

        await _waitFor(() {
          final prof = devB.repo.activeProfile;
          return prof != null &&
              prof.partyLootItemOf('loot_tl2_1') == encodeLootItem(item1) &&
              prof.partyLootItemOf('loot_tl2_2') == encodeLootItem(item2);
        });

        expect(
          devB.repo.activeProfile!.changeLog.where((e) => e.type == 'itemAdd').length,
          equals(2),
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
    'TL3 both caps: 200 hoard vault items and 200 events sync over one real WebRTC channel with 0 relay writes',
    () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      int nowMs() => DateTime.now().millisecondsSinceEpoch;
      const roomCode = 'TL3ROOM';
      final initial = _makeSharedInitialProfile(roomCode);

      final devA = _VaultDevice.create(
        nodeId: 'node-a',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );
      final devB = _VaultDevice.create(
        nodeId: 'node-b',
        initialProfile: initial,
        sigHub: sigHub,
        relayHub: relayHub,
        nowMs: nowMs,
      );

      try {
        // Populate A's profile directly to both caps (200 hoard items + 200 events).
        const gemNames = [
          'Azurite',
          'Banded Agate',
          'Bloodstone',
          'Carnelian',
          'Citrine',
          'Garnet',
          'Jade',
          'Onyx',
          'Pearl',
          'Quartz',
        ];
        const artNames = [
          'Silver Ewer',
          'Carved Bone Statuette',
          'Gold Bracelet',
          'Cloth-of-Gold Vestments',
          'Black Velvet Mask',
          'Copper Chalice',
          'Gold Locket',
          'Silk Robe',
          'Jeweled Anklet',
          'Painted Gold War Mask',
        ];

        await devA.repo.updateProfile(initial.id, (current) {
          var next = current;
          for (var i = 0; i < CampaignProfile.maxPartyLootItems; i++) {
            final isGem = i.isEven;
            final name = isGem
                ? '${gemNames[i % gemNames.length]} #${i + 1}'
                : '${artNames[i % artNames.length]} #${i + 1}';
            final item = _makeLootItem(
              'hoard_item_${i.toString().padLeft(3, '0')}',
              name: name,
              category: isGem ? 'gem' : 'art',
              count: (i % 4) + 1,
              gpValue: isGem ? 50.0 : 250.0,
              source: 'Treasure Hoard: Challenge 5-10',
              createdAt: DateTime.utc(2026, 12, 7, 10, 0).add(Duration(minutes: i)),
            );
            next = next.withPartyLootItem(
              item.id,
              encodeLootItem(item),
              devA.clock.nextTimestamp(),
            );
            final evt = buildPartyEvent(
              roomCode: roomCode,
              type: 'itemAdd',
              playerName: 'DM',
              details: 'Added ${item.count}x ${item.name} to party vault.',
              timestamp: DateTime.utc(2026, 12, 7, 10, 0).add(Duration(minutes: i)),
            );
            next = next.withEvent(evt);
          }
          return next;
        });

        expect(
          devA.repo.activeProfile!.partyLoot.activeValues.length,
          equals(CampaignProfile.maxPartyLootItems),
        );
        expect(
          devA.repo.activeProfile!.changeLog.length,
          equals(CampaignProfile.maxChangeLogEvents),
        );

        await devA.join(roomCode);
        await devB.join(roomCode);

        await _waitFor(() =>
            devA.rtc.openPeers.contains('node-b') &&
            devB.rtc.openPeers.contains('node-a'));

        await _waitFor(() {
          final profB = devB.repo.activeProfile;
          final profA = devA.repo.activeProfile;
          return profB != null &&
              profA != null &&
              profB.partyLoot.activeValues.length == CampaignProfile.maxPartyLootItems &&
              profB.changeLog.length == CampaignProfile.maxChangeLogEvents;
        }, timeout: const Duration(seconds: 25));

        final profA = devA.repo.activeProfile!;
        final profB = devB.repo.activeProfile!;
        final payloadLen = devA.router.lastFullProfilePayloadLength;
        final summary =
            'TL3_RESULT: items=${profB.partyLoot.activeValues.length} '
            'events=${profB.changeLog.length} '
            'encoded_full_profile_length=$payloadLen '
            'max_relay_payload_length=$maxRelayPayloadLength '
            'relay_writes=${relayHub.totalWrites()}';
        printOnFailure(summary);
        debugPrint(summary);

        expect(payloadLen, greaterThan(0));
        expect(payloadLen, lessThan(maxRelayPayloadLength));
        expect(profB.partyLoot, equals(profA.partyLoot));
        expect(profB.changeLog, equals(profA.changeLog));
        expect(relayHub.totalWrites(), equals(0));
      } finally {
        await devA.dispose();
        await devB.dispose();
      }
    },
    timeout: const Timeout(Duration(seconds: 40)),
  );
}
