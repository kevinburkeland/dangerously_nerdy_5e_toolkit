import 'dart:async';
import 'dart:convert';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/firebase_signaling_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart';

/// Mock transport adapter implementing [MeshTransportPort] for deterministic testing.
class MockTransportAdapter implements MeshTransportPort {
  bool initializeShouldThrow = false;
  bool broadcastShouldThrow = false;
  bool isInitialized = false;
  bool isDisconnected = false;
  int disconnectCount = 0;
  String? currentRoomCode;
  String? currentLocalNodeId;

  final List<String> broadcastedPayloads = [];
  final List<String> connectRequests = [];
  final Set<String> _openPeers = <String>{};
  final Map<String, int> _peerLastHeard = <String, int>{};

  final StreamController<String> _payloadController =
      StreamController<String>.broadcast();
  final StreamController<Set<String>> _peersChangedController =
      StreamController<Set<String>>.broadcast();

  @override
  TransportState currentState = TransportState.connecting;

  @override
  Map<String, int> peerLastSeen = const {};

  @override
  Set<String> get openPeers => Set.unmodifiable(_openPeers);

  @override
  Map<String, int> get peerLastHeard =>
      Map.unmodifiable({...peerLastSeen, ..._peerLastHeard});

  @override
  Stream<Set<String>> get onPeersChanged => _peersChangedController.stream;

  void openChannel(String peerId, int nowMs) {
    _openPeers.add(peerId);
    _peerLastHeard[peerId] = nowMs;
    if (!_peersChangedController.isClosed) {
      _peersChangedController.add(Set.unmodifiable(_openPeers));
    }
  }

  void closeChannel(String peerId) {
    _openPeers.remove(peerId);
    if (!_peersChangedController.isClosed) {
      _peersChangedController.add(Set.unmodifiable(_openPeers));
    }
  }

  void hearPeer(String peerId, int nowMs) {
    _peerLastHeard[peerId] = nowMs;
  }

  @override
  Future<void> connectToPeer(String peerId) async {
    connectRequests.add(peerId);
  }

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  bool prepareSessionCalled = false;
  bool probeViabilityResult = false;

  @override
  Future<void> prepareSession() async {
    prepareSessionCalled = true;
  }

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async {
    return probeViabilityResult;
  }

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    if (initializeShouldThrow) {
      throw StateError('Simulated network initialization failure');
    }
    isInitialized = true;
    currentRoomCode = roomCode;
    currentLocalNodeId = localNodeId;
  }

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    if (broadcastShouldThrow) {
      throw StateError('Simulated transport broadcast failure');
    }
    broadcastedPayloads.add(jsonPayload);
  }

  @override
  Stream<String> watchIncomingPayloads() => _payloadController.stream;

  void emitPayload(String payload) {
    _payloadController.add(payload);
  }

  @override
  Future<void> disconnect() async {
    disconnectCount++;
    isDisconnected = true;
    _openPeers.clear();
    if (!_payloadController.isClosed) {
      await _payloadController.close();
    }
    if (!_peersChangedController.isClosed) {
      await _peersChangedController.close();
    }
  }
}

class FakeRTCDataChannel implements RTCDataChannel {
  @override
  void Function(RTCDataChannelMessage message)? onMessage;

  @override
  void Function(RTCDataChannelState state)? onDataChannelState;

  final List<RTCDataChannelMessage> sentMessages = [];
  bool isClosed = false;

  @override
  Future<void> send(RTCDataChannelMessage message) async {
    if (isClosed) throw StateError('Channel closed');
    sentMessages.add(message);
  }

  @override
  Future<void> close() async {
    isClosed = true;
    onDataChannelState?.call(RTCDataChannelState.RTCDataChannelClosed);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('CascadingTransportRouter 4-Tier Waterfall Verification', () {
    late MockTransportAdapter mockLocalWifi;
    late MockTransportAdapter mockWebRtc;
    late MockTransportAdapter mockFirebase;
    late CascadingTransportRouter router;
    late int fakeNowMs;

    setUp(() {
      mockLocalWifi = MockTransportAdapter();
      mockWebRtc = MockTransportAdapter();
      mockFirebase = MockTransportAdapter();
      fakeNowMs = DateTime(2026, 9, 9, 12, 0, 0).millisecondsSinceEpoch;

      router = CascadingTransportRouter(
        localWifiAdapter: mockLocalWifi,
        webRtcAdapter: mockWebRtc,
        firebaseFallbackAdapter: mockFirebase,
        timings: const TransportTimings(
          knownPeerWindow: Duration(seconds: 6),
          unreachableGrace: Duration(seconds: 3),
          relayHeartbeatInterval: Duration(seconds: 2),
          evaluationInterval: Duration(milliseconds: 100),
          reconnectBackoffSchedule: [
            Duration(seconds: 2),
            Duration(seconds: 4),
          ],
          reconnectSteadyInterval: Duration(seconds: 10),
          offerTimeout: Duration(seconds: 5),
        ),
        nowMs: () => fakeNowMs,
      );
    });

    tearDown(() async {
      await router.disconnect();
    });

    test(
        'Tier 1: Initializes Local Wi-Fi first and enters localWifi state (Zero Cost)',
        () async {
      expect(router.currentState, TransportState.connecting);

      await router.initializeRoom('ROOM-1234', 'node-player-1');

      expect(mockLocalWifi.isInitialized, isTrue);
      expect(mockWebRtc.isInitialized, isFalse);
      expect(mockFirebase.isInitialized, isFalse);
      expect(router.currentState, TransportState.localWifi);
    });

    test('Tier 2: Steps down to WebRTC mesh when Local Wi-Fi fails', () async {
      mockLocalWifi.initializeShouldThrow = true;

      await router.initializeRoom('ROOM-1234', 'node-player-1');

      expect(mockLocalWifi.isInitialized, isFalse);
      expect(mockWebRtc.isInitialized, isTrue);
      // Fix 6.4: relay is started in listen mode so rooms never split, with 0 writes.
      expect(mockFirebase.isInitialized, isTrue);
      expect(mockFirebase.broadcastedPayloads, isEmpty);
      expect(router.currentState, TransportState.webRtc);
    });

    test(
        'Tier 3: Steps down to Firebase relay when both Local Wi-Fi and WebRTC fail',
        () async {
      mockLocalWifi.initializeShouldThrow = true;
      mockWebRtc.initializeShouldThrow = true;

      await router.initializeRoom('ROOM-1234', 'node-player-1');

      expect(mockLocalWifi.isInitialized, isFalse);
      expect(mockWebRtc.isInitialized, isFalse);
      expect(mockFirebase.isInitialized, isTrue);
      expect(router.currentState, TransportState.fallbackRelay);
    });

    test('Tier 4: Enters offline state when all 3 adapters fail initialization',
        () async {
      mockLocalWifi.initializeShouldThrow = true;
      mockWebRtc.initializeShouldThrow = true;
      mockFirebase.initializeShouldThrow = true;

      await router.initializeRoom('ROOM-1234', 'node-player-1');

      expect(router.currentState, TransportState.offline);
      expect(router.activeAdapter, isNull);
    });

    group('Signaling Lifecycle Verification', () {
      test(
          'Wipes ephemeral signaling documents upon WebRTC connection established',
          () async {
        final deletedDocPaths = <String>[];
        final signalingAdapter = FirebaseSignalingAdapter(
          nowMs: () => DateTime.now().millisecondsSinceEpoch,
          onDeleteDocument: (path) async {
            deletedDocPaths.add(path);
          },
        );

        await signalingAdapter.initialize(
            roomCode: 'ROOM-SIG', localNodeId: 'local-node');
        final offerId = await signalingAdapter.sendOffer(
            toNodeId: 'remote-node', sdp: 'fake-sdp');
        expect(signalingAdapter.trackedDocPaths,
            contains('rooms/ROOM-SIG/nodes/remote-node/signals/$offerId'));
        expect(deletedDocPaths, isEmpty);

        final realWebRtcAdapter = WebRtcMeshAdapter(
          signalingAdapter: signalingAdapter,
          nowMs: () => fakeNowMs,
          offerTimeout: TransportTimings.defaultOfferTimeout,
        );
        mockLocalWifi.initializeShouldThrow = true; // Cascade to WebRTC

        final sigRouter = CascadingTransportRouter(
          localWifiAdapter: mockLocalWifi,
          webRtcAdapter: realWebRtcAdapter,
          firebaseFallbackAdapter: mockFirebase,
          timings: TransportTimings.production,
          nowMs: () => fakeNowMs,
        );

        await sigRouter.initializeRoom('ROOM-SIG', 'local-node');
        expect(sigRouter.currentState, TransportState.webRtc);

        // Verify cleanUpSignalingSession() was triggered and wiped prior handshake docs
        expect(deletedDocPaths,
            contains('rooms/ROOM-SIG/nodes/remote-node/signals/$offerId'));
        expect(
            signalingAdapter.trackedDocPaths,
            isNot(
                contains('rooms/ROOM-SIG/nodes/remote-node/signals/$offerId')));
        expect(signalingAdapter.trackedDocPaths.isNotEmpty, isTrue);

        await sigRouter.disconnect();
      });
    });

    group('Failover Step-Down & Payload Routing Test', () {
      test(
          'Relays incoming payloads from active adapter and filters protocol heartbeats',
          () async {
        mockLocalWifi.initializeShouldThrow = true; // WebRTC tier
        await router.initializeRoom('ROOM-1234', 'node-player-1');
        expect(router.currentState, TransportState.webRtc);

        final receivedPayloads = <String>[];
        final sub = router.watchIncomingPayloads().listen(receivedPayloads.add);

        // Protocol heartbeat message should be filtered out from application stream
        mockWebRtc
            .emitPayload('{"_protocol":"heartbeat_ping","from":"peer-2"}');
        await Future<void>.delayed(Duration.zero);
        expect(receivedPayloads, isEmpty);

        // Application payload should be passed through
        const appPayload = '{"type":"crdt_delta","field":"hp","value":35}';
        mockWebRtc.emitPayload(appPayload);
        await Future<void>.delayed(Duration.zero);
        expect(receivedPayloads, [appPayload]);

        await sub.cancel();
      });
    });

    group('Zombie Node Pruning & Heartbeat Cascade Test', () {
      test(
          'Synchronizes peerLastSeen from active adapter preventing premature eviction during silent ping/pongs',
          () async {
        mockLocalWifi.initializeShouldThrow = true; // Cascade to WebRTC tier
        await router.initializeRoom('ROOM-SILENT', 'node-local');
        expect(router.currentState, TransportState.webRtc);

        final initialTime = DateTime(2026, 9, 9, 12, 0, 0);
        fakeNowMs = initialTime.millisecondsSinceEpoch;

        // Open channel for peer-silent at t = 0s
        mockWebRtc.openChannel('peer-silent', fakeNowMs);
        await router.checkHeartbeats(initialTime);
        expect(router.peerLastSeen['peer-silent'], fakeNowMs);

        // Close channel at t = 5s but peer was heard at t = 5s
        final at5Seconds = initialTime.add(const Duration(seconds: 5));
        fakeNowMs = at5Seconds.millisecondsSinceEpoch;
        mockWebRtc.hearPeer('peer-silent', fakeNowMs);
        await router.checkHeartbeats(at5Seconds);

        // At t = 7s (past initial 6s window from t = 0s), peer is still open & heard
        final at7Seconds = initialTime.add(const Duration(seconds: 7));
        fakeNowMs = at7Seconds.millisecondsSinceEpoch;
        await router.checkHeartbeats(at7Seconds);

        expect(router.peerLastSeen.containsKey('peer-silent'), isTrue);
        expect(router.currentState, TransportState.webRtc);

        // Close channel and advance past 6s window from last heard (t = 14s): peer forgotten
        mockWebRtc.closeChannel('peer-silent');
        final at14Seconds = initialTime.add(const Duration(seconds: 14));
        fakeNowMs = at14Seconds.millisecondsSinceEpoch;
        await router.checkHeartbeats(at14Seconds);
        expect(router.peerLastSeen.containsKey('peer-silent'), isFalse);
      });

      test(
          'Default heartbeat TTL is 15 seconds to prevent premature mobile fallback',
          () {
        final defaultRouter = CascadingTransportRouter(
          localWifiAdapter: mockLocalWifi,
          webRtcAdapter: mockWebRtc,
          firebaseFallbackAdapter: mockFirebase,
          timings: TransportTimings.production,
          nowMs: () => fakeNowMs,
        );
        expect(defaultRouter.heartbeatTtl, const Duration(seconds: 15));
      });

      test(
          'Architecture Test: UI state stays locked at 1 peer when left idle for 15 seconds with silent ping/pongs',
          () async {
        final archRouter = CascadingTransportRouter(
          localWifiAdapter: mockLocalWifi,
          webRtcAdapter: mockWebRtc,
          firebaseFallbackAdapter: mockFirebase,
          timings: TransportTimings.production,
          nowMs: () => fakeNowMs,
        );
        mockLocalWifi.initializeShouldThrow = true;
        await archRouter.initializeRoom('ROOM-ARCH-IDLE', 'node-local');

        final initialTime = DateTime(2026, 9, 9, 12, 0, 0);
        fakeNowMs = initialTime.millisecondsSinceEpoch;
        mockWebRtc.openChannel('peer-party-member', fakeNowMs);
        await archRouter.checkHeartbeats(initialTime);
        expect(archRouter.peerLastSeen.length, 1);

        // Simulate 15 seconds passing with silent adapter heartbeats every 4 seconds
        for (int sec = 4; sec <= 15; sec += 4) {
          final checkpoint = initialTime.add(Duration(seconds: sec));
          fakeNowMs = checkpoint.millisecondsSinceEpoch;
          mockWebRtc.hearPeer('peer-party-member', fakeNowMs);
          await archRouter.checkHeartbeats(checkpoint);
          expect(archRouter.peerLastSeen.length, 1);
          expect(archRouter.currentState, TransportState.webRtc);
        }

        final at15Seconds = initialTime.add(const Duration(seconds: 15));
        fakeNowMs = at15Seconds.millisecondsSinceEpoch;
        await archRouter.checkHeartbeats(at15Seconds);
        expect(archRouter.peerLastSeen.length, 1);
        expect(archRouter.currentState, TransportState.webRtc);

        await archRouter.disconnect();
      });
    });

    test(
        'Repeated initializeRoom with differing room codes cancels previous heartbeat timers without accumulating duplicate callbacks',
        () async {
      int providerInvocations = 0;
      final testRouter = CascadingTransportRouter(
        localWifiAdapter: mockLocalWifi,
        webRtcAdapter: mockWebRtc,
        firebaseFallbackAdapter: mockFirebase,
        timings: const TransportTimings(
          knownPeerWindow: Duration(seconds: 45),
          unreachableGrace: Duration(seconds: 20),
          relayHeartbeatInterval: Duration(seconds: 15),
          evaluationInterval: Duration(milliseconds: 20),
          reconnectBackoffSchedule: [Duration(seconds: 2)],
          reconnectSteadyInterval: Duration(seconds: 60),
          offerTimeout: Duration(seconds: 15),
        ),
        nowMs: () => fakeNowMs,
        peerTimestampProvider: () {
          providerInvocations++;
          return {};
        },
      );

      await testRouter.initializeRoom('ROOM-A', 'node-local');
      await testRouter.initializeRoom('ROOM-B', 'node-local');
      await testRouter.initializeRoom('ROOM-C', 'node-local');

      providerInvocations = 0;
      await Future<void>.delayed(const Duration(milliseconds: 70));

      expect(providerInvocations, inInclusiveRange(2, 4));

      await testRouter.disconnect();
    });

    test(
        'Payload events emitted to watchIncomingPayloads() arrive asynchronously on the microtask queue',
        () async {
      await router.initializeRoom('ROOM-ASYNC-PAYLOAD', 'node-local');

      final received = <String>[];
      final sub = router.watchIncomingPayloads().listen(received.add);

      mockLocalWifi.emitPayload('{"msg": "async_delivery"}');

      expect(received, isEmpty,
          reason:
              'Payload must not arrive synchronously in the same call frame');

      await pumpEventQueue();

      expect(received, equals(['{"msg": "async_delivery"}']),
          reason: 'Payload must arrive after microtask execution');

      await sub.cancel();
      await router.disconnect();
    });

    test(
        'Bi-directional Waterfall Recovery: steps up from fallbackRelay to localWifi when probe succeeds',
        () async {
      mockLocalWifi.initializeShouldThrow = true;
      mockWebRtc.initializeShouldThrow = true;
      mockFirebase.currentState = TransportState.fallbackRelay;

      await router.initializeRoom('ROOM-STEP-UP', 'node-local');
      expect(router.currentState, equals(TransportState.fallbackRelay));
      expect(router.activeAdapter, equals(mockFirebase));

      mockLocalWifi.initializeShouldThrow = false;
      mockLocalWifi.probeViabilityResult = true;
      mockLocalWifi.currentState = TransportState.localWifi;

      await router.probeHigherTiers();

      expect(router.currentState, equals(TransportState.localWifi));
      expect(router.activeAdapter, equals(mockLocalWifi));
      expect(mockFirebase.isDisconnected, isTrue);

      await router.disconnect();
    });

    test(
        'Session preparation polymorphism: invokes prepareSession on active adapter during initialization',
        () async {
      await router.initializeRoom('ROOM-PREPARE', 'node-local');
      expect(mockLocalWifi.prepareSessionCalled, isTrue);
      await router.disconnect();
    });

    test(
        'Clean disconnect tears down all adapters, subscriptions, and clears state',
        () async {
      await router.initializeRoom('ROOM-TEARDOWN', 'node-local');
      await router.disconnect();

      expect(mockLocalWifi.isDisconnected, isTrue);
      expect(mockWebRtc.isDisconnected, isTrue);
      expect(mockFirebase.isDisconnected, isTrue);
      expect(router.peerLastSeen, isEmpty);
      expect(router.currentState, TransportState.offline);
    });

    group('Asymmetric Deduplication Cache Tests', () {
      test('silently drops duplicate incoming payloads and updates LRU order',
          () async {
        await router.initializeRoom('ROOM-DEDUP', 'node-local');

        final receivedPayloads = <String>[];
        final sub = router.watchIncomingPayloads().listen(receivedPayloads.add);

        const payloadA = '{"id":"msg-1","data":"hello"}';
        const payloadB = '{"id":"msg-2","data":"world"}';

        mockLocalWifi.emitPayload(payloadA);
        await pumpEventQueue();

        expect(receivedPayloads, equals([payloadA]));
        expect(router.processedPayloadHashes.length, equals(1));

        mockLocalWifi.emitPayload(payloadB);
        await pumpEventQueue();

        expect(receivedPayloads, equals([payloadA, payloadB]));
        expect(router.processedPayloadHashes.length, equals(2));

        mockLocalWifi.emitPayload(payloadA);
        await pumpEventQueue();

        expect(receivedPayloads, equals([payloadA, payloadB]));
        expect(router.processedPayloadHashes.length, equals(2));
        final hashes = router.processedPayloadHashes.toList();
        expect(hashes.last, equals(router.payloadHasher(payloadA)));

        await sub.cancel();
        await router.disconnect();
      });

      test('bounded LRU cache evicts oldest entry when exceeding 500 items',
          () async {
        await router.initializeRoom('ROOM-BOUNDED', 'node-local');

        final receivedPayloads = <String>[];
        final sub = router.watchIncomingPayloads().listen(receivedPayloads.add);

        for (int i = 0; i < 500; i++) {
          mockLocalWifi.emitPayload('{"id":"msg-$i"}');
        }
        await pumpEventQueue();

        expect(receivedPayloads.length, equals(500));
        expect(router.processedPayloadHashes.length, equals(500));
        final firstHash = router.payloadHasher('{"id":"msg-0"}');
        expect(router.processedPayloadHashes.first, equals(firstHash));

        mockLocalWifi.emitPayload('{"id":"msg-500"}');
        await pumpEventQueue();

        expect(receivedPayloads.length, equals(501));
        expect(router.processedPayloadHashes.length, equals(500));
        expect(router.processedPayloadHashes.contains(firstHash), isFalse);

        mockLocalWifi.emitPayload('{"id":"msg-0"}');
        await pumpEventQueue();

        expect(receivedPayloads.length, equals(502));

        await sub.cancel();
        await router.disconnect();
      });

      test(
          'custom injected payloadHasher is invoked to compute deduplication keys',
          () async {
        int hashCallCount = 0;
        final customRouter = CascadingTransportRouter(
          localWifiAdapter: mockLocalWifi,
          webRtcAdapter: mockWebRtc,
          firebaseFallbackAdapter: mockFirebase,
          timings: TransportTimings.production,
          nowMs: () => fakeNowMs,
          payloadHasher: (p) {
            hashCallCount++;
            return 'custom_hash_${p.length}';
          },
        );

        await customRouter.initializeRoom('ROOM-CUSTOM-HASH', 'node-local');
        mockLocalWifi.emitPayload('test-payload');
        await pumpEventQueue();

        expect(hashCallCount, equals(1));
        expect(customRouter.processedPayloadHashes, contains('custom_hash_12'));

        mockLocalWifi.emitPayload('diff-payload');
        await pumpEventQueue();

        expect(hashCallCount, equals(2));
        expect(customRouter.processedPayloadHashes.length, equals(1));

        await customRouter.disconnect();
      });
    });

    group('Network Slice 1 Step 6: WebRTC Primary & Conditional Relay', () {
      test('Fix 6.1: TransportTimings.production satisfies window > 2*heartbeat and grace < window', () {
        const t = TransportTimings.production;
        const signalingStaleWindow = Duration(
          milliseconds: FirebaseSignalingAdapter.defaultSlidingTtlMs,
        );
        expect(t.knownPeerWindow, greaterThan(t.relayHeartbeatInterval * 2));
        expect(t.unreachableGrace, lessThan(t.knownPeerWindow));
        expect(t.knownPeerWindow, equals(const Duration(seconds: 45)));
        expect(t.unreachableGrace, equals(const Duration(seconds: 20)));
        expect(t.relayHeartbeatInterval, equals(const Duration(seconds: 15)));
        expect(t.evaluationInterval, equals(const Duration(seconds: 1)));
        expect(
          t.offerTimeout,
          greaterThan(Duration.zero),
          reason: 'offerTimeout must be positive',
        );
        expect(
          t.offerTimeout,
          lessThan(signalingStaleWindow),
          reason:
              'offerTimeout (${t.offerTimeout}) must be less than the signaling stale window ($signalingStaleWindow)',
        );
        expect(
          t.offerTimeout,
          lessThan(t.reconnectSteadyInterval),
          reason: 'offerTimeout must be less than reconnectSteadyInterval',
        );
        expect(t.offerTimeout, equals(const Duration(seconds: 15)));
      });

      test('Fix 6.1: DM recovers to webRtc when peer channel opens with 0 WebRTC disconnects', () {
        fakeAsync((async) {
          final wifi = MockTransportAdapter()..initializeShouldThrow = true;
          final rtc = MockTransportAdapter();
          final relay = MockTransportAdapter();
          final clockStart = DateTime(2026, 12, 3, 12, 0, 0);
          int clockMs() =>
              clockStart.millisecondsSinceEpoch + async.elapsed.inMilliseconds;

          final r = CascadingTransportRouter(
            localWifiAdapter: wifi,
            webRtcAdapter: rtc,
            firebaseFallbackAdapter: relay,
            timings: TransportTimings.production,
            nowMs: clockMs,
          );
          r.initializeRoom('ROOM-F61', 'node-dm');
          async.flushMicrotasks();

          // Hear peer-pl without an open channel
          rtc.hearPeer('node-pl', clockMs());
          async.elapse(const Duration(seconds: 21));
          expect(r.currentState, equals(TransportState.fallbackRelay));
          expect(rtc.disconnectCount, equals(0));

          // Peer channel opens -> within 1 evaluation interval returns to webRtc and relay writes stop
          rtc.openChannel('node-pl', clockMs());
          async.elapse(const Duration(seconds: 1));
          expect(r.currentState, equals(TransportState.webRtc));
          expect(rtc.disconnectCount, equals(0));

          final writesAtRecovery = relay.broadcastedPayloads.length;
          r.broadcastPayload('{"seq":1}');
          async.elapse(const Duration(seconds: 30));
          expect(relay.broadcastedPayloads.length, equals(writesAtRecovery));
          expect(rtc.disconnectCount, equals(0));
        });
      });

      test('Fix 6.2: alone sends stay webRtc with 0 relay writes; silent peer stops relay after window', () {
        fakeAsync((async) {
          final wifi = MockTransportAdapter()..initializeShouldThrow = true;
          final rtc = MockTransportAdapter();
          final relay = MockTransportAdapter();
          final clockStart = DateTime(2026, 12, 3, 12, 0, 0);
          int clockMs() =>
              clockStart.millisecondsSinceEpoch + async.elapsed.inMilliseconds;

          final r = CascadingTransportRouter(
            localWifiAdapter: wifi,
            webRtcAdapter: rtc,
            firebaseFallbackAdapter: relay,
            timings: TransportTimings.production,
            nowMs: clockMs,
          );
          r.initializeRoom('ROOM-F62', 'node-dm');
          async.flushMicrotasks();

          // 5 sends alone: stays webRtc, 0 relay writes, no error
          for (var i = 0; i < 5; i++) {
            r.broadcastPayload('{"alone":$i}');
            async.flushMicrotasks();
          }
          expect(r.currentState, equals(TransportState.webRtc));
          expect(relay.broadcastedPayloads, isEmpty);

          // Peer joins and then closes channel and goes silent
          rtc.openChannel('node-pl', clockMs());
          async.elapse(const Duration(seconds: 1));
          rtc.closeChannel('node-pl');

          // Before grace (19s): 0 relay writes
          async.elapse(const Duration(seconds: 19));
          expect(r.currentState, equals(TransportState.webRtc));
          expect(relay.broadcastedPayloads, isEmpty);

          // Between grace (20s) and window (45s): relay writing is on
          async.elapse(const Duration(seconds: 2));
          expect(r.currentState, equals(TransportState.fallbackRelay));
          r.broadcastPayload('{"during":1}');
          async.flushMicrotasks();
          final writesDuring = relay.broadcastedPayloads.length;
          expect(writesDuring, greaterThan(0));

          // Past window (45s after last heard): peer forgotten, relay writes stop
          async.elapse(const Duration(seconds: 30));
          expect(r.currentState, equals(TransportState.webRtc));
          final writesAfterWindow = relay.broadcastedPayloads.length;
          r.broadcastPayload('{"after":1}');
          async.elapse(const Duration(seconds: 30));
          expect(relay.broadcastedPayloads.length, equals(writesAfterWindow));
        });
      });

      test('Fix 6.3: before grace sends go over WebRTC only; after grace also relay', () {
        fakeAsync((async) {
          final wifi = MockTransportAdapter()..initializeShouldThrow = true;
          final rtc = MockTransportAdapter();
          final relay = MockTransportAdapter();
          final clockStart = DateTime(2026, 12, 3, 12, 0, 0);
          int clockMs() =>
              clockStart.millisecondsSinceEpoch + async.elapsed.inMilliseconds;

          final r = CascadingTransportRouter(
            localWifiAdapter: wifi,
            webRtcAdapter: rtc,
            firebaseFallbackAdapter: relay,
            timings: TransportTimings.production,
            nowMs: clockMs,
          );
          r.initializeRoom('ROOM-F63', 'node-a');
          async.flushMicrotasks();

          rtc.openChannel('node-b', clockMs());
          rtc.hearPeer('node-c', clockMs());
          async.elapse(const Duration(seconds: 1));

          // Before grace: WebRTC only, 0 relay writes, peerLastSeen has B only
          r.broadcastPayload('{"msg":"before-grace"}');
          async.flushMicrotasks();
          expect(rtc.broadcastedPayloads, contains('{"msg":"before-grace"}'));
          expect(relay.broadcastedPayloads, isEmpty);
          expect(r.peerLastSeen.containsKey('node-b'), isTrue);
          expect(r.peerLastSeen.containsKey('node-c'), isFalse);

          // Advance past grace (20s total since C heard)
          async.elapse(const Duration(seconds: 20));
          expect(r.currentState, equals(TransportState.fallbackRelay));
          expect(r.peerLastSeen.containsKey('node-c'), isTrue);

          final relayBefore = relay.broadcastedPayloads.length;
          r.broadcastPayload('{"msg":"after-grace"}');
          async.flushMicrotasks();
          expect(rtc.broadcastedPayloads, contains('{"msg":"after-grace"}'));
          expect(relay.broadcastedPayloads.length, equals(relayBefore + 1));

          // C's channel opens -> next send has no relay write
          rtc.openChannel('node-c', clockMs());
          async.elapse(const Duration(seconds: 1));
          expect(r.currentState, equals(TransportState.webRtc));
          final relayAfterOpen = relay.broadcastedPayloads.length;
          r.broadcastPayload('{"msg":"after-open"}');
          async.flushMicrotasks();
          expect(relay.broadcastedPayloads.length, equals(relayAfterOpen));
        });
      });

      test('Fix 6.4: device with relay writing off still receives relay payload once and dedups WebRTC duplicate', () async {
        mockLocalWifi.initializeShouldThrow = true;
        await router.initializeRoom('ROOM-F64', 'node-a');
        expect(router.currentState, equals(TransportState.webRtc));
        expect(router.isRelayWritingOn, isFalse);

        final received = <String>[];
        final sub = router.watchIncomingPayloads().listen(received.add);

        const payload = '{"from":"node-c","edit":42}';
        mockFirebase.emitPayload(payload);
        await pumpEventQueue();
        expect(received, equals([payload]));

        // Duplicate over WebRTC is dropped by dedup cache
        mockWebRtc.emitPayload(payload);
        await pumpEventQueue();
        expect(received, equals([payload]));

        await sub.cancel();
      });

      test('Fix 6.5: relay heartbeat writes every 15s only while writing', () {
        fakeAsync((async) {
          final wifi = MockTransportAdapter()..initializeShouldThrow = true;
          final rtc = MockTransportAdapter();
          final relay = MockTransportAdapter();
          final clockStart = DateTime(2026, 12, 3, 12, 0, 0);
          int clockMs() =>
              clockStart.millisecondsSinceEpoch + async.elapsed.inMilliseconds;

          final r = CascadingTransportRouter(
            localWifiAdapter: wifi,
            webRtcAdapter: rtc,
            firebaseFallbackAdapter: relay,
            timings: TransportTimings.production,
            nowMs: clockMs,
          );
          r.initializeRoom('ROOM-F65', 'node-a');
          async.flushMicrotasks();

          // 60s with relay writing off -> 0 heartbeats
          async.elapse(const Duration(seconds: 60));
          expect(relay.broadcastedPayloads, isEmpty);

          // Turn relay writing on via unreachable peer kept heard by relay heartbeats
          rtc.hearPeer('node-c', clockMs());
          r.checkHeartbeats();
          async.elapse(const Duration(seconds: 20));
          expect(r.currentState, equals(TransportState.fallbackRelay));
          relay.broadcastedPayloads.clear();

          // Keep node-c heard during 60s window so relay writing stays on continuously
          for (var sec = 1; sec <= 60; sec++) {
            if (sec % 20 == 0) {
              rtc.hearPeer('node-c', clockMs());
            }
            async.elapse(const Duration(seconds: 1));
          }
          final hbWrites = relay.broadcastedPayloads
              .where((p) => (jsonDecode(p) as Map)['_protocol'] == 'relay_heartbeat')
              .length;
          expect(hbWrites, equals(4));
        });
      });

      test('Fix 6.6: known peer without channel is retried with backoff only by lower node id', () {
        fakeAsync((async) {
          final wifiA = MockTransportAdapter()..initializeShouldThrow = true;
          final rtcA = MockTransportAdapter();
          final relayA = MockTransportAdapter();
          final wifiB = MockTransportAdapter()..initializeShouldThrow = true;
          final rtcB = MockTransportAdapter();
          final relayB = MockTransportAdapter();
          final clockStart = DateTime(2026, 12, 3, 12, 0, 0);
          int clockMs() =>
              clockStart.millisecondsSinceEpoch + async.elapsed.inMilliseconds;

          final routerA = CascadingTransportRouter(
            localWifiAdapter: wifiA,
            webRtcAdapter: rtcA,
            firebaseFallbackAdapter: relayA,
            timings: TransportTimings.production,
            nowMs: clockMs,
          );
          final routerB = CascadingTransportRouter(
            localWifiAdapter: wifiB,
            webRtcAdapter: rtcB,
            firebaseFallbackAdapter: relayB,
            timings: TransportTimings.production,
            nowMs: clockMs,
          );

          routerA.initializeRoom('ROOM-F66', 'node-a');
          routerB.initializeRoom('ROOM-F66', 'node-b');
          async.flushMicrotasks();

          // Both hear each other at t = 0
          rtcA.hearPeer('node-b', clockMs());
          rtcB.hearPeer('node-a', clockMs());
          routerA.checkHeartbeats();
          routerB.checkHeartbeats();

          final attemptSecondsA = <int>[];
          var prevCountA = 0;

          for (var sec = 1; sec <= 130; sec++) {
            // Keep peers known so we can observe the full 2, 6, 14, 30, 62, 122s schedule
            if (sec % 30 == 0) {
              rtcA.hearPeer('node-b', clockMs());
              rtcB.hearPeer('node-a', clockMs());
            }
            async.elapse(const Duration(seconds: 1));
            if (rtcA.connectRequests.length > prevCountA) {
              attemptSecondsA.add(sec);
              prevCountA = rtcA.connectRequests.length;
            }
          }

          expect(attemptSecondsA, equals([2, 6, 14, 30, 62, 122]));
          expect(
            rtcB.connectRequests,
            isEmpty,
            reason: 'Higher node id (node-b) must never request reconnect to node-a',
          );

          // Stop hearing node-b -> after 45s it is forgotten and no more reconnects fire
          final countBeforeForget = rtcA.connectRequests.length;
          async.elapse(const Duration(seconds: 120));
          // At most 1 retry could fire before forgetting; once forgotten (<=45s), none after
          final countAtForget = rtcA.connectRequests.length;
          async.elapse(const Duration(seconds: 120));
          expect(rtcA.connectRequests.length, equals(countAtForget));
          expect(countAtForget, greaterThanOrEqualTo(countBeforeForget));
        });
      });
    });
  });
}
