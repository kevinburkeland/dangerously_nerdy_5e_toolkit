@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/local_wifi_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart';

import '../../test_doubles/in_memory_relay_hub.dart';
import '../../test_doubles/loopback_signaling.dart';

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

class _CountingLoopbackSignaling extends LoopbackSignaling {
  int joinCount = 0;
  int answerCount = 0;

  _CountingLoopbackSignaling(super.hub);

  @override
  Future<String> broadcastJoin() {
    joinCount++;
    return super.broadcastJoin();
  }

  @override
  Future<String> sendAnswer({required String toNodeId, required String sdp}) {
    answerCount++;
    return super.sendAnswer(toNodeId: toNodeId, sdp: sdp);
  }
}

const _testTimings = TransportTimings(
  unreachableGrace: Duration(seconds: 2),
  knownPeerWindow: Duration(seconds: 30),
  relayHeartbeatInterval: Duration(seconds: 1),
  evaluationInterval: Duration(milliseconds: 250),
  reconnectBackoffSchedule: [Duration(seconds: 1), Duration(seconds: 2)],
  reconnectSteadyInterval: Duration(seconds: 4),
);

CascadingTransportRouter _buildRouter({
  required WebRtcMeshAdapter webRtc,
  required InMemoryRelayHub relayHub,
  required String nodeId,
}) {
  return CascadingTransportRouter(
    localWifiAdapter: LocalWifiTransportAdapter(),
    webRtcAdapter: webRtc,
    firebaseFallbackAdapter: relayHub.createAdapter(nodeId),
    timings: _testTimings,
    nowMs: () => DateTime.now().millisecondsSinceEpoch,
  );
}

void main() {
  group('Fix 8.1 Real-Browser Transport Fallback & Recovery Tests', () {
    test('TB0 (control): two devices connect over WebRTC and exchange 5 sends each way with 0 relay writes', () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      final rtcA = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final rtcB = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final routerA = _buildRouter(webRtc: rtcA, relayHub: relayHub, nodeId: 'node-a');
      final routerB = _buildRouter(webRtc: rtcB, relayHub: relayHub, nodeId: 'node-b');

      final gotA = <String>[];
      final gotB = <String>[];
      final subA = routerA.watchIncomingPayloads().listen(gotA.add);
      final subB = routerB.watchIncomingPayloads().listen(gotB.add);

      try {
        await routerA.initializeRoom('ROOM-TB0', 'node-a');
        await routerB.initializeRoom('ROOM-TB0', 'node-b');

        await _waitFor(() =>
            rtcA.openPeers.contains('node-b') &&
            rtcB.openPeers.contains('node-a'));

        for (var i = 0; i < 5; i++) {
          await routerA.broadcastPayload(jsonEncode({'from': 'node-a', 'seq': i}));
          await routerB.broadcastPayload(jsonEncode({'from': 'node-b', 'seq': i}));
        }

        await _waitFor(() => gotA.length >= 5 && gotB.length >= 5);
        // ignore: avoid_print
        print('TB0: gotA=${gotA.length} gotB=${gotB.length} relayWrites=${relayHub.totalWrites()}');
        expect(gotA.length, equals(5));
        expect(gotB.length, equals(5));
        expect(relayHub.totalWrites(), equals(0));
      } finally {
        await subA.cancel();
        await subB.cancel();
        await routerA.disconnect();
        await routerB.disconnect();
      }
    }, timeout: const Timeout(Duration(seconds: 45)));

    test('TB1 alone, then a player: 5 sends alone stay on webRtc with 0 relay writes, then player receives over WebRTC', () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      final rtcDm = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final rtcPl = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final routerDm = _buildRouter(webRtc: rtcDm, relayHub: relayHub, nodeId: 'node-dm');
      final routerPl = _buildRouter(webRtc: rtcPl, relayHub: relayHub, nodeId: 'node-pl');

      final gotPl = <String>[];
      final subPl = routerPl.watchIncomingPayloads().listen(gotPl.add);

      try {
        await routerDm.initializeRoom('ROOM-TB1', 'node-dm');
        for (var i = 0; i < 5; i++) {
          await routerDm.broadcastPayload(jsonEncode({'from': 'node-dm', 'seq': i}));
        }
        expect(routerDm.currentState, equals(TransportState.webRtc));
        expect(relayHub.totalWrites(), equals(0));

        await routerPl.initializeRoom('ROOM-TB1', 'node-pl');
        await _waitFor(() =>
            rtcDm.openPeers.contains('node-pl') &&
            rtcPl.openPeers.contains('node-dm'));

        await routerDm.broadcastPayload(jsonEncode({'from': 'node-dm', 'seq': 99}));
        await _waitFor(() => gotPl.any((p) => p.contains('"seq":99')));
        // ignore: avoid_print
        print('TB1: gotPl=${gotPl.length} relayWrites=${relayHub.totalWrites()} state=${routerDm.currentState}');
        expect(routerDm.currentState, equals(TransportState.webRtc));
        expect(relayHub.totalWrites(), equals(0));
      } finally {
        await subPl.cancel();
        await routerDm.disconnect();
        await routerPl.disconnect();
      }
    }, timeout: const Timeout(Duration(seconds: 45)));

    test('TB2 recovery: DM drops to relay when player leaves, then recovers to webRtc when player returns', () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      final rtcDm = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final sigPl1 = LoopbackSignaling(sigHub);
      final rtcPl1 = WebRtcMeshAdapter(signalingAdapter: sigPl1);
      final routerDm = _buildRouter(webRtc: rtcDm, relayHub: relayHub, nodeId: 'node-dm');
      final routerPl1 = _buildRouter(webRtc: rtcPl1, relayHub: relayHub, nodeId: 'node-pl');
      CascadingTransportRouter? routerPl2;

      try {
        await routerDm.initializeRoom('ROOM-TB2', 'node-dm');
        await routerPl1.initializeRoom('ROOM-TB2', 'node-pl');
        await _waitFor(() =>
            rtcDm.openPeers.contains('node-pl') &&
            rtcPl1.openPeers.contains('node-dm'));

        // Player disconnects
        await routerPl1.disconnect();
        await sigPl1.dispose();
        relayHub.unregister('node-pl');

        // Wait for grace/fallback to kick in on DM
        await Future<void>.delayed(const Duration(seconds: 3));
        await routerDm.broadcastPayload(jsonEncode({'from': 'node-dm', 'phase': 'during'}));
        final writesDuring = relayHub.totalWrites(byNodeId: 'node-dm');

        // Player rejoins with same node id
        final rtcPl2 = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
        routerPl2 = _buildRouter(webRtc: rtcPl2, relayHub: relayHub, nodeId: 'node-pl');
        await routerPl2.initializeRoom('ROOM-TB2', 'node-pl');

        await _waitFor(
          () =>
              routerDm.currentState == TransportState.webRtc &&
              routerPl2!.currentState == TransportState.webRtc &&
              rtcDm.openPeers.contains('node-pl') &&
              rtcPl2.openPeers.contains('node-dm'),
          timeout: const Duration(seconds: 15),
        );

        final writesAtRecovery = relayHub.totalWrites(byNodeId: 'node-dm');
        await routerDm.broadcastPayload(jsonEncode({'from': 'node-dm', 'phase': 'after'}));
        await Future<void>.delayed(const Duration(seconds: 1));
        final writesAfter = relayHub.totalWrites(byNodeId: 'node-dm');

        // ignore: avoid_print
        print('TB2: writesDuring=$writesDuring writesAtRecovery=$writesAtRecovery writesAfter=$writesAfter');
        expect(writesDuring, greaterThan(0));
        expect(writesAfter, equals(writesAtRecovery));
      } finally {
        await routerDm.disconnect();
        await routerPl2?.disconnect();
      }
    }, timeout: const Timeout(Duration(seconds: 45)));

    test('TB3 mixed room: A and B connect via WebRTC while blocked C communicates via relay without splitting room', () async {
      final sigHub = LoopbackSignalingHub();
      final relayHub = InMemoryRelayHub();
      final rtcA = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final rtcB = WebRtcMeshAdapter(signalingAdapter: LoopbackSignaling(sigHub));
      final rtcC = WebRtcMeshAdapter(
        signalingAdapter: LoopbackSignaling(sigHub),
        rtcConfiguration: const {
          'iceServers': <Map<String, dynamic>>[],
          'iceTransportPolicy': 'relay',
        },
      );
      final routerA = _buildRouter(webRtc: rtcA, relayHub: relayHub, nodeId: 'node-a');
      final routerB = _buildRouter(webRtc: rtcB, relayHub: relayHub, nodeId: 'node-b');
      final routerC = _buildRouter(webRtc: rtcC, relayHub: relayHub, nodeId: 'node-c');

      final gotA = <String>[];
      final gotB = <String>[];
      final gotC = <String>[];
      final subA = routerA.watchIncomingPayloads().listen(gotA.add);
      final subB = routerB.watchIncomingPayloads().listen(gotB.add);
      final subC = routerC.watchIncomingPayloads().listen(gotC.add);

      try {
        await routerA.initializeRoom('ROOM-TB3', 'node-a');
        await routerB.initializeRoom('ROOM-TB3', 'node-b');
        await routerC.initializeRoom('ROOM-TB3', 'node-c');

        await _waitFor(() =>
            rtcA.openPeers.contains('node-b') &&
            rtcB.openPeers.contains('node-a'));
        expect(rtcC.openPeers, isEmpty);

        // Wait past grace period
        await Future<void>.delayed(const Duration(seconds: 3));

        await routerA.broadcastPayload(jsonEncode({'from': 'node-a', 'msg': 'fromA'}));
        await routerB.broadcastPayload(jsonEncode({'from': 'node-b', 'msg': 'fromB'}));
        await routerC.broadcastPayload(jsonEncode({'from': 'node-c', 'msg': 'fromC'}));

        await _waitFor(
          () =>
              gotB.any((p) => p.contains('fromA')) &&
              gotC.any((p) => p.contains('fromA')) &&
              gotC.any((p) => p.contains('fromB')) &&
              gotA.any((p) => p.contains('fromC')) &&
              gotB.any((p) => p.contains('fromC')),
          timeout: const Duration(seconds: 10),
        );

        // ignore: avoid_print
        print('TB3: gotA=${gotA.length} gotB=${gotB.length} gotC=${gotC.length} relayWrites=${relayHub.totalWrites()}');
        expect(rtcA.openPeers, contains('node-b'));
        expect(rtcB.openPeers, contains('node-a'));
        expect(rtcC.openPeers, isEmpty);
      } finally {
        await subA.cancel();
        await subB.cancel();
        await subC.cancel();
        await routerA.disconnect();
        await routerB.disconnect();
        await routerC.disconnect();
      }
    }, timeout: const Timeout(Duration(seconds: 45)));

    test('TB4 restart: initializeRoom twice on one WebRtcMeshAdapter answers offer once and sends one join per start', () async {
      final sigHub = LoopbackSignalingHub();
      final sigA = _CountingLoopbackSignaling(sigHub);
      final sigB = _CountingLoopbackSignaling(sigHub);
      final rtcA = WebRtcMeshAdapter(signalingAdapter: sigA);
      final rtcB = WebRtcMeshAdapter(signalingAdapter: sigB);

      try {
        await rtcA.initializeRoom('ROOM-TB4', 'node-a');
        await rtcA.initializeRoom('ROOM-TB4', 'node-a');

        expect(sigA.joinCount, equals(2));

        // Now B sends an offer to A via real loopback
        await rtcB.initializeRoom('ROOM-TB4', 'node-b');
        await _waitFor(() =>
            rtcA.openPeers.contains('node-b') &&
            rtcB.openPeers.contains('node-a'));
        await Future<void>.delayed(const Duration(milliseconds: 500));

        // ignore: avoid_print
        print('TB4: joinsA=${sigA.joinCount} answersTotal=${sigA.answerCount + sigB.answerCount}');
        // Only 1 answer should have been sent (either A answered B or B answered A)
        expect(sigA.answerCount + sigB.answerCount, equals(1));
      } finally {
        await rtcA.disconnect();
        await rtcB.disconnect();
      }
    }, timeout: const Timeout(Duration(seconds: 45)));
  });
}
