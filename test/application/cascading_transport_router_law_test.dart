import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';

/// Stateful fake MeshTransportPort with NO settable viability flag:
/// openPeers changes only via explicit law events, and disconnect() empties it
/// and increments disconnectCount.
class _StatefulFakeWebRtcAdapter implements MeshTransportPort {
  final StreamController<String> _incoming = StreamController<String>.broadcast();
  final StreamController<Set<String>> _peersChanged =
      StreamController<Set<String>>.broadcast();
  final Set<String> _openPeers = <String>{};
  final Map<String, int> _peerLastHeard = <String, int>{};
  final List<({String peerId, int atMs})> connectAttempts = [];
  int disconnectCount = 0;
  int payloadWriteCount = 0;
  bool initialized = false;

  @override
  TransportState get currentState =>
      initialized ? TransportState.webRtc : TransportState.offline;

  @override
  Set<String> get openPeers => Set.unmodifiable(_openPeers);

  @override
  Map<String, int> get peerLastHeard => Map.unmodifiable(_peerLastHeard);

  @override
  Map<String, int> get peerLastSeen => Map.unmodifiable(_peerLastHeard);

  @override
  Stream<Set<String>> get onPeersChanged => _peersChanged.stream;

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  void hearHandshake(String peerId, int nowMs) {
    _peerLastHeard[peerId] = nowMs;
  }

  void openChannel(String peerId, int nowMs) {
    _openPeers.add(peerId);
    _peerLastHeard[peerId] = nowMs;
    if (!_peersChanged.isClosed) {
      _peersChanged.add(Set.unmodifiable(_openPeers));
    }
  }

  void closeChannel(String peerId) {
    _openPeers.remove(peerId);
    if (!_peersChanged.isClosed) {
      _peersChanged.add(Set.unmodifiable(_openPeers));
    }
  }

  @override
  Future<void> connectToPeer(String peerId) async {
    connectAttempts.add((peerId: peerId, atMs: _nowMsProvider()));
  }

  late int Function() _nowMsProvider;

  @override
  Future<void> prepareSession() async {}

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async =>
      initialized && _openPeers.isNotEmpty;

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    initialized = true;
  }

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    if (_openPeers.isEmpty) {
      throw StateError('No open channels');
    }
    payloadWriteCount++;
  }

  @override
  Stream<String> watchIncomingPayloads() => _incoming.stream;

  @override
  Future<void> disconnect() async {
    disconnectCount++;
    initialized = false;
    _openPeers.clear();
  }
}

class _CountingFakeRelayAdapter implements IP2pTransportPort {
  final StreamController<String> _incoming = StreamController<String>.broadcast();
  int payloadWriteCount = 0;
  int heartbeatWriteCount = 0;
  final List<int> heartbeatTimesMs = [];
  bool initialized = false;
  late int Function() _nowMsProvider;

  @override
  TransportState get currentState =>
      initialized ? TransportState.fallbackRelay : TransportState.offline;

  @override
  Map<String, int> get peerLastSeen => const {};

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  void emitRelayFrom(String peerId, int seq) {
    if (!_incoming.isClosed) {
      _incoming.add(jsonEncode({'from': peerId, 'relaySeq': seq}));
    }
  }

  @override
  Future<void> prepareSession() async {}

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async => true;

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    initialized = true;
  }

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    var isHb = false;
    try {
      final decoded = jsonDecode(jsonPayload);
      if (decoded is Map && decoded['_protocol'] == 'relay_heartbeat') {
        isHb = true;
      }
    } catch (_) {}
    if (isHb) {
      heartbeatWriteCount++;
      heartbeatTimesMs.add(_nowMsProvider());
    } else {
      payloadWriteCount++;
    }
  }

  @override
  Stream<String> watchIncomingPayloads() => _incoming.stream;

  @override
  Future<void> disconnect() async {
    initialized = false;
  }
}

class _AlwaysFailWifiAdapter implements IP2pTransportPort {
  @override
  TransportState get currentState => TransportState.offline;
  @override
  Map<String, int> get peerLastSeen => const {};
  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);
  @override
  Future<void> prepareSession() async {}
  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async => false;
  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    throw StateError('No Wi-Fi');
  }
  @override
  Future<void> broadcastPayload(String jsonPayload) async {}
  @override
  Stream<String> watchIncomingPayloads() => const Stream.empty();
  @override
  Future<void> disconnect() async {}
}

void main() {
  test('Fix 6.7 router law (200 seeds, 100+ events)', () {
    const timings = TransportTimings.production;
    final peersPool = ['node-a', 'node-p', 'node-z']; // node-a < node-m < node-p < node-z
    const localId = 'node-m';

    for (var seed = 0; seed < 200; seed++) {
      fakeAsync((async) {
        final rng = math.Random(seed + 20261203);
        const startEpochMs = 1764800000000;
        int nowMs() => startEpochMs + async.elapsed.inMilliseconds;

        final webRtc = _StatefulFakeWebRtcAdapter().._nowMsProvider = nowMs;
        final relay = _CountingFakeRelayAdapter().._nowMsProvider = nowMs;
        final router = CascadingTransportRouter(
          localWifiAdapter: _AlwaysFailWifiAdapter(),
          webRtcAdapter: webRtc,
          firebaseFallbackAdapter: relay,
          timings: timings,
          nowMs: nowMs,
        );

        router.initializeRoom('ROOM-LAW', localId);
        async.flushMicrotasks();

        // Oracle state tracking known peers & without-channel timestamps
        final oracleHeard = <String, int>{};
        final oracleWithoutSince = <String, int>{};
        var seq = 0;

        void syncOracleAt(int t) {
          for (final p in webRtc.openPeers) {
            oracleHeard[p] = t;
            oracleWithoutSince.remove(p);
          }
          oracleHeard.removeWhere(
            (p, last) =>
                !webRtc.openPeers.contains(p) &&
                t - last >= timings.knownPeerWindow.inMilliseconds,
          );
          oracleWithoutSince.removeWhere((p, _) => !oracleHeard.containsKey(p));
          for (final p in oracleHeard.keys) {
            if (!webRtc.openPeers.contains(p)) {
              oracleWithoutSince.putIfAbsent(p, () => t);
            }
          }
        }

        for (var eventIdx = 0; eventIdx < 110; eventIdx++) {
          final kind = rng.nextInt(7);
          final peer = peersPool[rng.nextInt(peersPool.length)];
          final relayPayloadBefore = relay.payloadWriteCount;
          final relayHbBefore = relay.heartbeatWriteCount;

          switch (kind) {
            case 0: // Peer heard by handshake
              webRtc.hearHandshake(peer, nowMs());
              oracleHeard[peer] = nowMs();
              router.checkHeartbeats();
              syncOracleAt(nowMs());
            case 1: // Channel opens
              webRtc.openChannel(peer, nowMs());
              oracleHeard[peer] = nowMs();
              oracleWithoutSince.remove(peer);
              async.flushMicrotasks();
              syncOracleAt(nowMs());
            case 2: // Channel closes
              if (webRtc.openPeers.contains(peer)) {
                webRtc.closeChannel(peer);
                async.flushMicrotasks();
                syncOracleAt(nowMs());
              }
            case 3: // Peer heard on relay
              relay.emitRelayFrom(peer, seq++);
              async.flushMicrotasks();
              oracleHeard[peer] = nowMs();
              syncOracleAt(nowMs());
            case 4: // Time advances by 1..15 seconds (stepped 1s at a time)
              final secs = 1 + rng.nextInt(15);
              for (var s = 0; s < secs; s++) {
                async.elapse(const Duration(seconds: 1));
                syncOracleAt(nowMs());
              }
            case 5: // Device sends payload
              final t = nowMs();
              syncOracleAt(t);
              final hasUnreachable = oracleHeard.keys.any((p) =>
                  !webRtc.openPeers.contains(p) &&
                  oracleWithoutSince[p] != null &&
                  t - oracleWithoutSince[p]! >=
                      timings.unreachableGrace.inMilliseconds);
              router.broadcastPayload('{"seq":${seq++}}');
              async.flushMicrotasks();
              // Law (d): every send when some known peer is unreachable makes exactly 1 relay write
              if (hasUnreachable) {
                expect(
                  relay.payloadWriteCount,
                  equals(relayPayloadBefore + 1),
                  reason:
                      'seed=$seed event=$eventIdx law=(d) expected +1 relay write; state=${router.currentState}',
                );
              }
              // Law (a) for sends: when no peer is known, 0 relay writes
              if (oracleHeard.isEmpty) {
                expect(
                  relay.payloadWriteCount,
                  equals(relayPayloadBefore),
                  reason:
                      'seed=$seed event=$eventIdx law=(a) relay wrote while alone; state=${router.currentState}',
                );
              }
            case 6: // Peer goes silent (advance 50s to let any closed peer expire)
              for (var s = 0; s < 50; s++) {
                async.elapse(const Duration(seconds: 1));
                syncOracleAt(nowMs());
              }
          }

          final t = nowMs();
          syncOracleAt(t);

          // Law (a): while no peer is known, state is never fallbackRelay and 0 relay writes during this step
          if (oracleHeard.isEmpty) {
            expect(
              router.currentState,
              isNot(TransportState.fallbackRelay),
              reason:
                  'seed=$seed event=$eventIdx law=(a) state=${router.currentState} with no known peers',
            );
            if (kind == 5) {
              expect(
                relay.payloadWriteCount + relay.heartbeatWriteCount,
                equals(relayPayloadBefore + relayHbBefore),
                reason:
                    'seed=$seed event=$eventIdx law=(a) relay write with no known peers',
              );
            }
          }

          // Law (b): one evaluation interval after every known peer has an open channel, state is webRtc
          final allKnownOpen =
              oracleHeard.keys.every((p) => webRtc.openPeers.contains(p));
          if (allKnownOpen) {
            async.elapse(timings.evaluationInterval);
            syncOracleAt(nowMs());
            expect(
              router.currentState,
              equals(TransportState.webRtc),
              reason:
                  'seed=$seed event=$eventIdx law=(b) expected webRtc when all known peers open, got ${router.currentState}',
            );
            final relayBeforeSend =
                relay.payloadWriteCount + relay.heartbeatWriteCount;
            router.broadcastPayload('{"lawB":${seq++}}');
            async.flushMicrotasks();
            expect(
              relay.payloadWriteCount + relay.heartbeatWriteCount,
              equals(relayBeforeSend),
              reason:
                  'seed=$seed event=$eventIdx law=(b) unexpected relay write when all known peers open',
            );
          }

          // Law (c): WebRTC adapter disconnect count is 0 while room is open
          expect(
            webRtc.disconnectCount,
            equals(0),
            reason:
                'seed=$seed event=$eventIdx law=(c) webRtc disconnectCount=${webRtc.disconnectCount}',
          );

          // Law (e): heartbeat writes spaced by at least relayHeartbeatInterval
          if (relay.heartbeatTimesMs.length >= 2) {
            final last = relay.heartbeatTimesMs.last;
            final prev = relay.heartbeatTimesMs[relay.heartbeatTimesMs.length - 2];
            expect(
              last - prev,
              greaterThanOrEqualTo(timings.relayHeartbeatInterval.inMilliseconds),
              reason:
                  'seed=$seed event=$eventIdx law=(e) heartbeat interval ${last - prev}ms < ${timings.relayHeartbeatInterval.inMilliseconds}ms',
            );
          }

          // Law (f): connect requests only from lower node id (localId < peerId)
          for (final attempt in webRtc.connectAttempts) {
            expect(
              localId.compareTo(attempt.peerId),
              lessThan(0),
              reason:
                  'seed=$seed event=$eventIdx law=(f) $localId should not initiate reconnect to ${attempt.peerId}',
            );
          }
        }
      });
    }
  });
}
