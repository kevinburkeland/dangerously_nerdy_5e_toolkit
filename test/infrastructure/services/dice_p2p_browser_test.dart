@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:vtt_engine_core/ports/i_network_time_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/local_wifi_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';

import '../../test_doubles/in_memory_relay_hub.dart';
import '../../test_doubles/loopback_signaling.dart';

class _EmptyCampaignRepo implements ICampaignRepository {
  final _ctrl = StreamController<CampaignProfile?>.broadcast();
  final _allCtrl = StreamController<List<CampaignProfile>>.broadcast();

  @override
  String? get activeProfileId => null;

  @override
  CampaignProfile? get activeProfile => null;

  @override
  List<CampaignProfile> get allProfiles => const [];

  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => const [];

  @override
  Future<CampaignProfile?> getProfile(String id) async => null;

  @override
  Future<CampaignProfile?> getActiveProfile() async => null;

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) updater,
  ) async {
    throw StateError('No active campaign in dice-only room');
  }

  @override
  Future<void> putProfile(CampaignProfile profile) async {}

  @override
  Future<void> deleteProfile(String id) async {}

  @override
  Future<void> setActiveProfileId(String id) async {}

  @override
  Stream<CampaignProfile?> watchActiveProfile() => _ctrl.stream;

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => _allCtrl.stream;

  void dispose() {
    _ctrl.close();
    _allCtrl.close();
  }
}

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

const _diceTestTimings = TransportTimings(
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

class _DiceDevice {
  final String nodeId;
  final WebRtcMeshAdapter rtc;
  final CascadingTransportRouter router;
  final _EmptyCampaignRepo repo;
  final RoomSyncOrchestrator orchestrator;
  final DiceRoomService diceService;
  final List<String> incomingRawPayloads = [];
  StreamSubscription<String>? _rawSub;

  _DiceDevice._({
    required this.nodeId,
    required this.rtc,
    required this.router,
    required this.repo,
    required this.orchestrator,
    required this.diceService,
  });

  static _DiceDevice create({
    required String nodeId,
    required LoopbackSignalingHub sigHub,
    required InMemoryRelayHub relayHub,
    required int Function() nowMs,
    Map<String, dynamic>? rtcConfiguration,
  }) {
    final rtc = WebRtcMeshAdapter(
      signalingAdapter: LoopbackSignaling(sigHub),
      nowMs: nowMs,
      offerTimeout: _diceTestTimings.offerTimeout,
      rtcConfiguration: rtcConfiguration,
    );
    final router = CascadingTransportRouter(
      localWifiAdapter: LocalWifiTransportAdapter(),
      webRtcAdapter: rtc,
      firebaseFallbackAdapter: relayHub.createAdapter(nodeId),
      timings: _diceTestTimings,
      nowMs: nowMs,
    );
    final repo = _EmptyCampaignRepo();
    final clockSync = ClockSyncService(networkTimePort: _FixedTimePort(nowMs));
    final reconciliation = RoomStateReconciliationService(
      networkTimeProvider: nowMs,
    );
    final diceService = DiceRoomService.newInstance();
    final replica = ReplicaId(nodeId);
    final orchestrator = RoomSyncOrchestrator(
      router: router,
      campaignRepo: repo,
      reconciliationService: reconciliation,
      clockSyncService: clockSync,
      diceRoomService: diceService,
      payloadMapper: const RoomSyncPayloadMapper(),
      localTimeProvider: nowMs,
      replicaId: replica,
      clock: StatefulHlcClock(replicaId: replica, timeProvider: nowMs),
    );
    final starter = _NoopSessionStarter(orchestrator);
    diceService.bind(
      transport: router,
      orchestrator: orchestrator,
      sessionStarter: starter,
      nowMs: nowMs,
    );
    final device = _DiceDevice._(
      nodeId: nodeId,
      rtc: rtc,
      router: router,
      repo: repo,
      orchestrator: orchestrator,
      diceService: diceService,
    );
    device._rawSub =
        router.watchIncomingPayloads().listen(device.incomingRawPayloads.add);
    return device;
  }

  Future<void> join(String roomCode) async {
    await router.initializeRoom(roomCode, nodeId);
    orchestrator.startSynchronization(isHost: false);
  }

  Future<void> dispose(String roomCode) async {
    await _rawSub?.cancel();
    diceService.disposeRoomStream(roomCode);
    orchestrator.stopSynchronization();
    await router.disconnect();
    repo.dispose();
  }
}

RoomRoll _makeRoll({
  required String id,
  required String roomCode,
  required String playerName,
  required int nowMs,
  int total = 15,
}) {
  return RoomRoll(
    id: id,
    roomCode: roomCode,
    playerName: playerName,
    timestamp: DateTime.fromMillisecondsSinceEpoch(nowMs),
    formulaString: '1d20+3',
    total: total,
    individualRolls: const [12],
    isCrit: false,
    isFumble: false,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Fix 6.1 Real-Browser P2P Dice Roll Tests', () {
    test(
      'TD0 (control): two devices connect over WebRTC and B receives 3 rolls from A with 0 relay writes',
      () async {
        final sigHub = LoopbackSignalingHub();
        final relayHub = InMemoryRelayHub();
        int nowMs() => DateTime.now().millisecondsSinceEpoch;
        const roomCode = 'ROOM-TD0';

        final devA = _DiceDevice.create(
          nodeId: 'node-a',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
        );
        final devB = _DiceDevice.create(
          nodeId: 'node-b',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
        );

        final receivedB = <String>{};
        final subB = devB.diceService.streamRoomRolls(roomCode).listen((rolls) {
          receivedB
            ..clear()
            ..addAll(rolls.map((r) => r.id));
        });

        try {
          await devA.join(roomCode);
          await devB.join(roomCode);

          await _waitFor(() =>
              devA.rtc.openPeers.contains('node-b') &&
              devB.rtc.openPeers.contains('node-a'));

          final ids = ['td0-r1', 'td0-r2', 'td0-r3'];
          for (var i = 0; i < ids.length; i++) {
            await devA.diceService.broadcastRoll(_makeRoll(
              id: ids[i],
              roomCode: roomCode,
              playerName: 'Alice',
              nowMs: nowMs() + i,
            ));
          }

          await _waitFor(() => ids.every(receivedB.contains));
          // ignore: avoid_print
          print(
            'TD0: receivedB=${receivedB.length} relayWrites=${relayHub.totalWrites()}',
          );
          expect(receivedB, containsAll(ids));
          expect(relayHub.totalWrites(), equals(0));
        } finally {
          await subB.cancel();
          await devA.dispose(roomCode);
          await devB.dispose(roomCode);
        }
      },
      timeout: const Timeout(Duration(seconds: 45)),
    );

    test(
      'TD1 late joiner: A rolls 5 times alone, B joins later and receives all 5 via 1 history message with 0 relay writes',
      () async {
        final sigHub = LoopbackSignalingHub();
        final relayHub = InMemoryRelayHub();
        int nowMs() => DateTime.now().millisecondsSinceEpoch;
        const roomCode = 'ROOM-TD1';

        final devA = _DiceDevice.create(
          nodeId: 'node-a',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
        );
        final devB = _DiceDevice.create(
          nodeId: 'node-b',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
        );

        final receivedB = <String>{};
        final subB = devB.diceService.streamRoomRolls(roomCode).listen((rolls) {
          receivedB
            ..clear()
            ..addAll(rolls.map((r) => r.id));
        });

        try {
          await devA.join(roomCode);
          final ids = ['td1-r1', 'td1-r2', 'td1-r3', 'td1-r4', 'td1-r5'];
          for (var i = 0; i < ids.length; i++) {
            await devA.diceService.broadcastRoll(_makeRoll(
              id: ids[i],
              roomCode: roomCode,
              playerName: 'Alice',
              nowMs: nowMs() + i,
            ));
          }
          expect(devA.router.currentState, equals(TransportState.webRtc));
          expect(relayHub.totalWrites(), equals(0));

          await devB.join(roomCode);
          await _waitFor(() =>
              devA.rtc.openPeers.contains('node-b') &&
              devB.rtc.openPeers.contains('node-a'));

          // Wait up to 6s for late-joiner history delivery.
          final deadline = DateTime.now().add(const Duration(seconds: 6));
          while (DateTime.now().isBefore(deadline) &&
              !ids.every(receivedB.contains)) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }

          final historyMsgs = devB.incomingRawPayloads.where((raw) {
            try {
              final m = jsonDecode(raw);
              return m is Map && m['type'] == 'dice_roll_history';
            } catch (_) {
              return false;
            }
          }).length;

          // ignore: avoid_print
          print(
            'TD1: receivedB=${receivedB.length} historyMsgs=$historyMsgs '
            'relayWrites=${relayHub.totalWrites()}',
          );
          expect(receivedB, containsAll(ids));
          expect(historyMsgs, equals(1));
          expect(relayHub.totalWrites(), equals(0));
        } finally {
          await subB.cancel();
          await devA.dispose(roomCode);
          await devB.dispose(roomCode);
        }
      },
      timeout: const Timeout(Duration(seconds: 45)),
    );

    test(
      'TD2 relay: A and B keep WebRTC channel while blocked C exchanges rolls with both via relay at most once per roll',
      () async {
        final sigHub = LoopbackSignalingHub();
        final relayHub = InMemoryRelayHub();
        int nowMs() => DateTime.now().millisecondsSinceEpoch;
        const roomCode = 'ROOM-TD2';

        final devA = _DiceDevice.create(
          nodeId: 'node-a',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
        );
        final devB = _DiceDevice.create(
          nodeId: 'node-b',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
        );
        final devC = _DiceDevice.create(
          nodeId: 'node-c',
          sigHub: sigHub,
          relayHub: relayHub,
          nowMs: nowMs,
          rtcConfiguration: const {
            'iceServers': <Map<String, dynamic>>[],
            'iceTransportPolicy': 'relay',
          },
        );

        final receivedA = <String>{};
        final receivedB = <String>{};
        final receivedC = <String>{};
        final subA = devA.diceService.streamRoomRolls(roomCode).listen((rolls) {
          receivedA
            ..clear()
            ..addAll(rolls.map((r) => r.id));
        });
        final subB = devB.diceService.streamRoomRolls(roomCode).listen((rolls) {
          receivedB
            ..clear()
            ..addAll(rolls.map((r) => r.id));
        });
        final subC = devC.diceService.streamRoomRolls(roomCode).listen((rolls) {
          receivedC
            ..clear()
            ..addAll(rolls.map((r) => r.id));
        });

        try {
          await devA.join(roomCode);
          await devB.join(roomCode);
          await devC.join(roomCode);

          await _waitFor(() =>
              devA.rtc.openPeers.contains('node-b') &&
              devB.rtc.openPeers.contains('node-a'));
          expect(devC.rtc.openPeers, isEmpty);

          // Wait past unreachableGrace (2s) so relay writing activates.
          await Future<void>.delayed(const Duration(seconds: 3));

          await devA.diceService.broadcastRoll(_makeRoll(
            id: 'td2-from-a',
            roomCode: roomCode,
            playerName: 'Alice',
            nowMs: nowMs(),
          ));
          await devC.diceService.broadcastRoll(_makeRoll(
            id: 'td2-from-c',
            roomCode: roomCode,
            playerName: 'Charlie',
            nowMs: nowMs() + 1,
          ));
          await devB.diceService.broadcastRoll(_makeRoll(
            id: 'td2-from-b',
            roomCode: roomCode,
            playerName: 'Bob',
            nowMs: nowMs() + 2,
          ));

          await _waitFor(
            () =>
                receivedB.contains('td2-from-a') &&
                receivedC.contains('td2-from-a') &&
                receivedA.contains('td2-from-c') &&
                receivedB.contains('td2-from-c') &&
                receivedA.contains('td2-from-b') &&
                receivedC.contains('td2-from-b'),
            timeout: const Duration(seconds: 10),
          );

          int countRollRelayWrites(String nodeId, String rollId) {
            return relayHub.writes.where((w) {
              if (w.nodeId != nodeId || w.isHeartbeat) return false;
              try {
                final m = jsonDecode(w.payload);
                if (m is Map && m['type'] == 'dice_roll') {
                  final p = m['payload'];
                  return p is Map && p['id'] == rollId;
                }
              } catch (_) {}
              return false;
            }).length;
          }

          final aRollRelay = countRollRelayWrites('node-a', 'td2-from-a');
          final bRollRelay = countRollRelayWrites('node-b', 'td2-from-b');
          final cRollRelay = countRollRelayWrites('node-c', 'td2-from-c');

          // ignore: avoid_print
          print(
            'TD2: receivedA=${receivedA.length} receivedB=${receivedB.length} '
            'receivedC=${receivedC.length} '
            'relayRollWrites=(A:$aRollRelay,B:$bRollRelay,C:$cRollRelay) '
            'relayPayloadWrites=(A:${relayHub.payloadWrites(byNodeId: 'node-a')},'
            'B:${relayHub.payloadWrites(byNodeId: 'node-b')},'
            'C:${relayHub.payloadWrites(byNodeId: 'node-c')}) '
            'relayHeartbeats=(A:${relayHub.heartbeatWrites(byNodeId: 'node-a')},'
            'B:${relayHub.heartbeatWrites(byNodeId: 'node-b')},'
            'C:${relayHub.heartbeatWrites(byNodeId: 'node-c')})',
          );

          expect(aRollRelay, lessThanOrEqualTo(1));
          expect(bRollRelay, lessThanOrEqualTo(1));
          expect(cRollRelay, lessThanOrEqualTo(1));
          expect(devA.rtc.openPeers, contains('node-b'));
          expect(devB.rtc.openPeers, contains('node-a'));
          expect(devC.rtc.openPeers, isEmpty);
        } finally {
          await subA.cancel();
          await subB.cancel();
          await subC.cancel();
          await devA.dispose(roomCode);
          await devB.dispose(roomCode);
          await devC.dispose(roomCode);
        }
      },
      timeout: const Timeout(Duration(seconds: 45)),
    );
  });
}
