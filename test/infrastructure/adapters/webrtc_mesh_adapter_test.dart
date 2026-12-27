import 'dart:async';
import 'dart:typed_data';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_channel_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_transfer_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/firebase_signaling_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/signaling_message.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/transport_timings.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/webrtc_mesh_adapter.dart';
import '../../test_doubles/fake_blob_store.dart';

class FakeRTCDataChannel implements RTCDataChannel {
  @override
  String? label;

  @override
  void Function(RTCDataChannelMessage message)? onMessage;

  @override
  void Function(RTCDataChannelState state)? onDataChannelState;

  @override
  int? bufferedAmount;

  @override
  int? bufferedAmountLowThreshold;

  @override
  void Function(int currentAmount)? onBufferedAmountLow;

  final List<RTCDataChannelMessage> sentMessages = [];
  bool isClosed = false;
  bool throwOnSend = false;

  @override
  RTCDataChannelState? state = RTCDataChannelState.RTCDataChannelConnecting;

  bool delayCloseEvent = false;
  void Function(RTCDataChannelState state)? heldCloseHandler;

  FakeRTCDataChannel({
    this.label,
    this.bufferedAmount = 0,
    this.bufferedAmountLowThreshold = 0,
  });

  @override
  Future<void> send(RTCDataChannelMessage message) async {
    if (isClosed) throw StateError('Channel closed');
    if (throwOnSend) throw StateError('Simulated send failure');
    sentMessages.add(message);
  }

  @override
  Future<void> close() async {
    isClosed = true;
    state = RTCDataChannelState.RTCDataChannelClosed;
    if (delayCloseEvent) {
      heldCloseHandler = onDataChannelState;
    } else {
      onDataChannelState?.call(RTCDataChannelState.RTCDataChannelClosed);
    }
  }

  void deliverHeldCloseEvent() {
    heldCloseHandler?.call(RTCDataChannelState.RTCDataChannelClosed);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class ChannelCreationRecord {
  final String label;
  final RTCDataChannelInit init;
  final FakeRTCDataChannel channel;

  const ChannelCreationRecord(this.label, this.init, this.channel);
}

class FakeRTCPeerConnection implements RTCPeerConnection {
  FakeRTCDataChannel dataChannel;
  final List<ChannelCreationRecord> createdChannels = [];
  final Map<String, FakeRTCDataChannel> channelsByLabel = {};
  final List<String> operationOrder = [];
  final List<RTCIceCandidate> addedCandidates = [];
  Future<void>? setRemoteDescriptionGate;
  bool isClosed = false;
  bool throwOnCreateOffer = false;
  RTCSessionDescription? localDescription;
  RTCSessionDescription? remoteDescription;

  FakeRTCPeerConnection({FakeRTCDataChannel? channel})
      : dataChannel = channel ?? FakeRTCDataChannel(label: 'dn5e_mesh');

  @override
  void Function(RTCIceCandidate candidate)? onIceCandidate;

  @override
  void Function(RTCIceConnectionState state)? onIceConnectionState;

  void Function(RTCIceConnectionState state)? heldIceHandler;
  RTCIceConnectionState? heldIceState;

  void holdIceState(RTCIceConnectionState state) {
    heldIceHandler = onIceConnectionState;
    heldIceState = state;
  }

  void deliverHeldIceEvent() {
    if (heldIceState != null) {
      heldIceHandler?.call(heldIceState!);
    }
  }

  @override
  void Function(RTCDataChannel channel)? onDataChannel;

  @override
  Future<RTCDataChannel> createDataChannel(
      String label, RTCDataChannelInit dataChannelDict) async {
    operationOrder.add('createDataChannel:$label');
    final ch = FakeRTCDataChannel(label: label);
    createdChannels.add(ChannelCreationRecord(label, dataChannelDict, ch));
    channelsByLabel[label] = ch;
    if (label == 'dn5e_mesh') {
      dataChannel = ch;
    }
    return ch;
  }

  @override
  Future<RTCSessionDescription> createOffer(
      [Map<String, dynamic>? constraints]) async {
    operationOrder.add('createOffer');
    if (throwOnCreateOffer) {
      throw StateError('Simulated createOffer failure');
    }
    return RTCSessionDescription('v=0\r\no=fake-offer-sdp', 'offer');
  }

  @override
  Future<RTCSessionDescription> createAnswer(
      [Map<String, dynamic>? constraints]) async {
    operationOrder.add('createAnswer');
    return RTCSessionDescription('v=0\r\no=fake-answer-sdp', 'answer');
  }

  bool rollbackCalled = false;
  bool throwOnRollback = false;

  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {
    operationOrder.add('setLocalDescription:${description.type}');
    localDescription = description;
    if (description.type == 'rollback') {
      rollbackCalled = true;
      if (throwOnRollback) {
        throw StateError('Platform channel rollback failed');
      }
    }
  }

  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async {
    operationOrder.add('setRemoteDescription:${description.type}:start');
    if (setRemoteDescriptionGate != null) {
      await setRemoteDescriptionGate;
    }
    operationOrder.add('setRemoteDescription:${description.type}');
    remoteDescription = description;
  }

  @override
  Future<void> addCandidate(RTCIceCandidate candidate) async {
    operationOrder.add('addCandidate:${candidate.candidate}');
    addedCandidates.add(candidate);
  }

  @override
  Future<void> close() async {
    operationOrder.add('close');
    isClosed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeRtcPeerConnectionFactory implements IRtcPeerConnectionFactory {
  FakeRTCPeerConnection? nextConnection;

  @override
  Future<RTCPeerConnection> createConnection(
      Map<String, dynamic> configuration) async {
    return nextConnection ?? FakeRTCPeerConnection();
  }
}

void main() {
  group('WebRtcMeshAdapter Unit Tests', () {
    late FirebaseSignalingAdapter signalingAdapter;
    late WebRtcMeshAdapter adapter;
    late List<String> deletedSignalingDocs;

    setUp(() {
      deletedSignalingDocs = [];
      signalingAdapter = FirebaseSignalingAdapter(
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        onDeleteDocument: (path) async {
          deletedSignalingDocs.add(path);
        },
      );
      adapter = WebRtcMeshAdapter(offerTimeout: TransportTimings.defaultOfferTimeout, signalingAdapter: signalingAdapter, nowMs: () => DateTime.now().millisecondsSinceEpoch);
    });

    tearDown(() async {
      await adapter.disconnect();
    });

    test('Initializes room and manages data channels for peers', () async {
      await adapter.initializeRoom('ROOM-MESH', 'local-node');

      final fakeChannel = FakeRTCDataChannel();
      adapter.registerMockDataChannel('peer-1', fakeChannel);

      expect(adapter.connectedPeers, contains('peer-1'));
      expect(adapter.peerLastActiveTimestamps.containsKey('peer-1'), isTrue);
    });

    test('Broadcasts payload across all connected data channels', () async {
      await adapter.initializeRoom('ROOM-MESH', 'local-node');

      final channel1 = FakeRTCDataChannel()
        ..state = RTCDataChannelState.RTCDataChannelOpen;
      final channel2 = FakeRTCDataChannel()
        ..state = RTCDataChannelState.RTCDataChannelOpen;
      adapter.registerMockDataChannel('peer-1', channel1);
      adapter.registerMockDataChannel('peer-2', channel2);

      const payload = '{"crdt":"delta","v":1}';
      await adapter.broadcastPayload(payload);

      expect(channel1.sentMessages.length, 1);
      expect(channel1.sentMessages.first.text, payload);
      expect(channel2.sentMessages.length, 1);
      expect(channel2.sentMessages.first.text, payload);
    });

    test('Handles incoming payloads and filters heartbeat protocol messages',
        () async {
      await adapter.initializeRoom('ROOM-MESH', 'local-node');

      final fakeChannel = FakeRTCDataChannel();
      adapter.registerMockDataChannel('peer-1', fakeChannel);

      final receivedPayloads = <String>[];
      final sub = adapter.watchIncomingPayloads().listen(receivedPayloads.add);

      // Heartbeat ping should be consumed, respond with pong, and NOT emitted to payload stream
      fakeChannel.onMessage?.call(RTCDataChannelMessage(
        '{"_protocol":"heartbeat_ping","from":"peer-1","timestamp":100}',
      ));

      expect(
          fakeChannel.sentMessages
              .any((m) => m.text.contains('heartbeat_pong')),
          isTrue);
      expect(receivedPayloads, isEmpty);

      // Real CRDT payload should be emitted to incoming stream
      const appData = '{"crdt":"character_sync","name":"Thorek"}';
      fakeChannel.onMessage?.call(RTCDataChannelMessage(appData));

      await Future<void>.delayed(Duration.zero);
      expect(receivedPayloads, [appData]);

      await sub.cancel();
    });

    test('Prunes peer when data channel is closed', () async {
      await adapter.initializeRoom('ROOM-MESH', 'local-node');

      final fakeChannel = FakeRTCDataChannel();
      adapter.registerMockDataChannel('peer-to-close', fakeChannel);
      expect(adapter.connectedPeers, contains('peer-to-close'));

      await fakeChannel.close();

      expect(adapter.connectedPeers.contains('peer-to-close'), isFalse);
      expect(adapter.peerLastHeard.containsKey('peer-to-close'), isTrue);
    });

    test(
        'Emits onPeersChanged stream when data channels are registered and closed',
        () async {
      await adapter.initializeRoom('ROOM-MESH', 'local-node');

      final peerEvents = <Set<String>>[];
      final sub = adapter.onPeersChanged.listen(peerEvents.add);

      final fakeChannel = FakeRTCDataChannel();
      adapter.registerMockDataChannel('peer-live', fakeChannel);

      // Trigger data channel open state
      fakeChannel.onDataChannelState
          ?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(peerEvents, isNotEmpty);
      expect(peerEvents.last, contains('peer-live'));

      // Close data channel
      adapter.prunePeer('peer-live');
      await Future<void>.delayed(Duration.zero);

      expect(peerEvents.last, isEmpty);

      await sub.cancel();
    });

    test(
        'Late-Joiner Re-Signaling Test: peerJoin triggers fresh targeted SDP offer and deletes join signal',
        () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final adapterWithFactory = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await adapterWithFactory.initializeRoom('ROOM-REJOIN', 'node-A');

      // Inject peerJoin signal from late-joining node B
      final joinMessage = SignalingMessage(
        id: 'join-signal-node-b',
        roomCode: 'ROOM-REJOIN',
        fromNodeId: 'node-B',
        toNodeId: '*',
        type: SignalingType.peerJoin,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );

      signalingAdapter.emitIncomingSignal(joinMessage);
      await Future<void>.delayed(Duration.zero);

      // Verify targeted offer was sent to node-B
      expect(
          signalingAdapter.trackedDocPaths
              .any((p) => p.contains('rooms/ROOM-REJOIN/nodes/')),
          isTrue);
      // Verify join signal was deleted
      expect(deletedSignalingDocs,
          contains('rooms/ROOM-REJOIN/nodes/*/signals/join-signal-node-b'));

      await adapterWithFactory.disconnect();
    });

    test(
        'Transient ICE disconnection does not prune peer; only failed state prunes peer',
        () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-ICE', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      expect(testAdapter.connectedPeers, contains('node-remote'));

      // Transient disconnected event (packet loss / mobile radio power save)
      fakePc.onIceConnectionState
          ?.call(RTCIceConnectionState.RTCIceConnectionStateDisconnected);
      await Future<void>.delayed(Duration.zero);

      // Peer must NOT be pruned on transient disconnection
      expect(testAdapter.connectedPeers, contains('node-remote'));

      // Permanent failure event
      fakePc.onIceConnectionState
          ?.call(RTCIceConnectionState.RTCIceConnectionStateFailed);
      await Future<void>.delayed(Duration.zero);

      // Peer must be pruned on failed state
      expect(testAdapter.connectedPeers.contains('node-remote'), isFalse);

      await testAdapter.disconnect();
    });

    test(
        'WebRTC Glare Resolution: Higher node ID retains outbound offer and drops colliding offer',
        () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final adapterNodeZ = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      // Node Z > Node A
      await adapterNodeZ.initializeRoom('ROOM-GLARE', 'node-Z');
      await adapterNodeZ.connectToPeer('node-A');

      // Colliding offer arrives from node-A
      final collidingOffer = SignalingMessage(
        id: 'offer-signal-from-a',
        roomCode: 'ROOM-GLARE',
        fromNodeId: 'node-A',
        toNodeId: 'node-Z',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-from-a',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );

      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      // Node Z is higher rank -> drops colliding offer and consumes/deletes signal
      expect(
          deletedSignalingDocs,
          contains(
              'rooms/ROOM-GLARE/nodes/node-Z/signals/offer-signal-from-a'));
      // In-flight connection to node-A was NOT closed
      expect(fakePc.isClosed, isFalse);

      await adapterNodeZ.disconnect();
    });

    test(
        'WebRTC Glare Resolution: Lower node ID yields in-flight connection and accepts colliding offer',
        () async {
      final inFlightPc = FakeRTCPeerConnection();
      final replacementPc = FakeRTCPeerConnection();

      var connectionCount = 0;
      final multiFactory = _DynamicFactory((_) {
        connectionCount++;
        return connectionCount == 1 ? inFlightPc : replacementPc;
      });

      final adapterNodeA = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: multiFactory,
      );

      // Node A < Node Z
      await adapterNodeA.initializeRoom('ROOM-GLARE-2', 'node-A');
      await adapterNodeA.connectToPeer('node-Z');

      // Node A has in-flight connection
      expect(inFlightPc.isClosed, isFalse);

      // Colliding offer arrives from higher-ranked node-Z
      final collidingOffer = SignalingMessage(
        id: 'offer-signal-from-z',
        roomCode: 'ROOM-GLARE-2',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-from-z',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );

      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      // Polite Node A executed rollback on its in-flight connection rather than deadlocking
      expect(inFlightPc.rollbackCalled, isTrue);
      // Existing PC accepted remote offer and created answer cleanly
      expect(inFlightPc.remoteDescription?.sdp, 'v=0\r\no=sdp-from-z');
      expect(inFlightPc.localDescription?.type, 'answer');

      await adapterNodeA.disconnect();
    });

    test(
        'WebRTC Glare Resolution: Rollback failure triggers peer pruning and clean connection re-initialization',
        () async {
      final inFlightPc = FakeRTCPeerConnection()..throwOnRollback = true;
      final cleanPc = FakeRTCPeerConnection();
      var connectionCount = 0;
      final dynamicFactory = _DynamicFactory((_) {
        connectionCount++;
        return connectionCount == 1 ? inFlightPc : cleanPc;
      });

      final adapterNodeA = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: dynamicFactory,
      );

      await adapterNodeA.initializeRoom('ROOM-GLARE-THROW', 'node-A');
      await adapterNodeA.connectToPeer('node-Z');

      expect(inFlightPc.isClosed, isFalse);

      final collidingOffer = SignalingMessage(
        id: 'offer-signal-from-z',
        roomCode: 'ROOM-GLARE-THROW',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-from-z',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );

      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      // Rollback was attempted and threw
      expect(inFlightPc.rollbackCalled, isTrue);
      // In-flight PC was pruned and closed
      expect(inFlightPc.isClosed, isTrue);
      // Clean PC was created and accepted the remote offer
      expect(cleanPc.remoteDescription?.sdp, 'v=0\r\no=sdp-from-z');
      expect(cleanPc.localDescription?.type, 'answer');

      await adapterNodeA.disconnect();
    });

    test(
        '3-node mesh room preserves Node C signaling documents when Node B establishes connection',
        () async {
      final fakePcB = FakeRTCPeerConnection();
      final fakePcC = FakeRTCPeerConnection();

      var connectionCount = 0;
      final multiFactory = _DynamicFactory((_) {
        connectionCount++;
        return connectionCount == 1 ? fakePcB : fakePcC;
      });

      final multiMeshAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: multiFactory,
      );

      await multiMeshAdapter.initializeRoom('ROOM-MULTI-3', 'node-A');

      // Initiate connection to Node B and Node C
      await multiMeshAdapter.connectToPeer('node-B');
      await multiMeshAdapter.connectToPeer('node-C');

      // Check that both peer-B and peer-C have tracked documents in signaling
      expect(
          signalingAdapter.peerTrackedDocPaths.containsKey('node-B'), isTrue);
      expect(
          signalingAdapter.peerTrackedDocPaths.containsKey('node-C'), isTrue);
      final docCountB = signalingAdapter.peerTrackedDocPaths['node-B']!.length;
      final docCountC = signalingAdapter.peerTrackedDocPaths['node-C']!.length;
      expect(docCountB, greaterThan(0));
      expect(docCountC, greaterThan(0));

      // Node B establishes ICE connection & DataChannel opens
      fakePcB.onIceConnectionState
          ?.call(RTCIceConnectionState.RTCIceConnectionStateConnected);
      fakePcB.dataChannel.onDataChannelState
          ?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      // Node B's signaling documents are purged
      expect(
          signalingAdapter.peerTrackedDocPaths.containsKey('node-B'), isFalse);
      for (final path in deletedSignalingDocs) {
        expect(path, isNot(contains('node-C')));
      }

      // Node C's signaling documents are PRESERVED!
      expect(
          signalingAdapter.peerTrackedDocPaths.containsKey('node-C'), isTrue);
      expect(signalingAdapter.peerTrackedDocPaths['node-C']!.length,
          equals(docCountC));

      await multiMeshAdapter.disconnect();
    });

    test('R1: connectToPeer: connection gets exactly two channels: dn5e_mesh and dn5e_blob', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-R1', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      expect(fakePc.createdChannels, hasLength(2));
      final meshRecord = fakePc.createdChannels.firstWhere((r) => r.label == 'dn5e_mesh');
      expect(meshRecord.init.ordered, isTrue);
      expect(meshRecord.init.maxRetransmits, equals(30));

      final blobRecord = fakePc.createdChannels.firstWhere((r) => r.label == 'dn5e_blob');
      expect(blobRecord.init.negotiated, isTrue);
      expect(blobRecord.init.id, equals(7));
      expect(blobRecord.init.ordered, isTrue);
      expect(blobRecord.init.maxRetransmits, equals(-1));
      expect(blobRecord.init.maxRetransmitTime, equals(-1));

      await testAdapter.disconnect();
    });

    test('R2: exactly one dn5e_blob per connection on each path', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();

      // Path 1: answering a fresh offer (created before setRemoteDescription)
      final freshPc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = freshPc;

      final adapterPath1 = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );
      await adapterPath1.initializeRoom('ROOM-R2', 'node-local');

      final freshOffer = SignalingMessage(
        id: 'offer-fresh',
        roomCode: 'ROOM-R2',
        fromNodeId: 'node-remote-1',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-fresh',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      signalingAdapter.emitIncomingSignal(freshOffer);
      await Future<void>.delayed(Duration.zero);

      expect(freshPc.createdChannels.where((c) => c.label == 'dn5e_blob'), hasLength(1));
      final blobCreateIdx = freshPc.operationOrder.indexOf('createDataChannel:dn5e_blob');
      final remoteDescIdx = freshPc.operationOrder.indexOf('setRemoteDescription:offer');
      expect(blobCreateIdx, greaterThanOrEqualTo(0));
      expect(remoteDescIdx, greaterThan(blobCreateIdx)); // created BEFORE setRemoteDescription
      await adapterPath1.disconnect();

      // Path 2: rollback-failure path's new connection
      final inFlightPc = FakeRTCPeerConnection()..throwOnRollback = true;
      final replacementPc = FakeRTCPeerConnection();
      var pcCount = 0;
      final dynamicFactory = _DynamicFactory((_) {
        pcCount++;
        return pcCount == 1 ? inFlightPc : replacementPc;
      });

      final adapterPath2 = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: dynamicFactory,
      );
      await adapterPath2.initializeRoom('ROOM-R2-RB', 'node-A'); // Node A < Node Z -> polite
      await adapterPath2.connectToPeer('node-Z'); // inFlightPc created

      final collidingOffer = SignalingMessage(
        id: 'offer-colliding',
        roomCode: 'ROOM-R2-RB',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-colliding',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      expect(inFlightPc.createdChannels.where((c) => c.label == 'dn5e_blob'), hasLength(1));
      expect(replacementPc.createdChannels.where((c) => c.label == 'dn5e_blob'), hasLength(1));
      await adapterPath2.disconnect();

      // Path 3: polite-glare path that reuses an existing connection
      final politeExistingPc = FakeRTCPeerConnection()..throwOnRollback = false;
      connectionFactory.nextConnection = politeExistingPc;

      final adapterPath3 = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );
      await adapterPath3.initializeRoom('ROOM-R2-POLITE', 'node-A');
      await adapterPath3.connectToPeer('node-Z'); // politeExistingPc created with 1 blob channel

      final collidingOffer2 = SignalingMessage(
        id: 'offer-colliding-2',
        roomCode: 'ROOM-R2-POLITE',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-colliding-2',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      signalingAdapter.emitIncomingSignal(collidingOffer2);
      await Future<void>.delayed(Duration.zero);

      // Reused existing connection without creating another blob channel
      expect(politeExistingPc.createdChannels.where((c) => c.label == 'dn5e_blob'), hasLength(1));
      await adapterPath3.disconnect();
    });

    test('R3: onDataChannel with label dn5e_blob and other: not registered, closed, connectedPeers unchanged', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-R3', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      // The mesh channel opened
      fakePc.dataChannel.state = RTCDataChannelState.RTCDataChannelOpen;
      fakePc.dataChannel.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);

      final peersBefore = Set<String>.from(testAdapter.connectedPeers);

      // Unsolicited in-band dn5e_blob from broken peer
      final brokenBlobChannel = FakeRTCDataChannel(label: 'dn5e_blob');
      fakePc.onDataChannel?.call(brokenBlobChannel);
      expect(brokenBlobChannel.isClosed, isTrue);
      expect(testAdapter.connectedPeers, equals(peersBefore));

      // Unsolicited other label
      final otherChannel = FakeRTCDataChannel(label: 'other');
      fakePc.onDataChannel?.call(otherChannel);
      expect(otherChannel.isClosed, isTrue);
      expect(testAdapter.connectedPeers, equals(peersBefore));

      await testAdapter.disconnect();
    });

    test('R4: binary and text on blob channel arrive on blobMessages and never on watchIncomingPayloads; mesh messages never on blobMessages; text > 8192 dropped', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-R4', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      final meshDc = fakePc.dataChannel;
      final blobDc = fakePc.channelsByLabel['dn5e_blob']!;

      final receivedBlobMessages = <BlobChannelMessage>[];
      final blobSub = testAdapter.blobMessages.listen(receivedBlobMessages.add);

      final receivedMeshPayloads = <String>[];
      final meshSub = testAdapter.watchIncomingPayloads().listen(receivedMeshPayloads.add);

      // 1. Binary on blob channel arrives on blobMessages with peer id, never on watchIncomingPayloads
      final binaryPayload = Uint8List.fromList([1, 2, 3, 4]);
      blobDc.onMessage?.call(RTCDataChannelMessage.fromBinary(binaryPayload));
      await Future<void>.delayed(Duration.zero);

      expect(receivedBlobMessages, hasLength(1));
      expect(receivedBlobMessages.first.isBinary, isTrue);
      expect(receivedBlobMessages.first.bytes, equals(binaryPayload));
      expect(receivedBlobMessages.first.peerId, equals('node-remote'));
      expect(receivedMeshPayloads, isEmpty);

      // 2. Text on blob channel (<= 8192 chars) arrives on blobMessages, never on watchIncomingPayloads
      const shortText = '{"t":"none","h":"abc"}';
      blobDc.onMessage?.call(RTCDataChannelMessage(shortText));
      await Future<void>.delayed(Duration.zero);

      expect(receivedBlobMessages, hasLength(2));
      expect(receivedBlobMessages.last.isText, isTrue);
      expect(receivedBlobMessages.last.text, equals(shortText));
      expect(receivedMeshPayloads, isEmpty);

      // 3. Text over 8,192 chars on blob channel is dropped
      final longText = 'a' * 8193;
      blobDc.onMessage?.call(RTCDataChannelMessage(longText));
      await Future<void>.delayed(Duration.zero);

      expect(receivedBlobMessages, hasLength(2)); // Still 2, long text was dropped

      // 4. Text on mesh channel arrives on watchIncomingPayloads and never on blobMessages
      const meshMsg = '{"type":"game_state"}';
      meshDc.onMessage?.call(RTCDataChannelMessage(meshMsg));
      await Future<void>.delayed(Duration.zero);

      expect(receivedMeshPayloads, contains(meshMsg));
      expect(receivedBlobMessages, hasLength(2)); // Blob channel still 2

      await blobSub.cancel();
      await meshSub.cancel();
      await testAdapter.disconnect();
    });

    test('R5: with bufferedAmount at 2 MiB, sendBlobFrame waits until onBufferedAmountLow fires, sets threshold 262,144; two calls send in order', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-R5', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      final blobDc = fakePc.channelsByLabel['dn5e_blob']!;
      blobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);

      blobDc.bufferedAmount = 2 * 1024 * 1024; // 2 MiB > kBlobHighWaterBytes (1 MiB)

      final frame1 = Uint8List.fromList([1, 1, 1]);
      final frame2 = Uint8List.fromList([2, 2, 2]);

      var send1Completed = false;
      var send2Completed = false;

      final f1 = testAdapter.sendBlobFrame('node-remote', frame1).then((_) => send1Completed = true);
      final f2 = testAdapter.sendBlobFrame('node-remote', frame2).then((_) => send2Completed = true);

      await Future<void>.delayed(Duration.zero);

      // Threshold was set to 262,144 (kBlobLowWaterBytes)
      expect(blobDc.bufferedAmountLowThreshold, equals(262144));
      // Frame 1 and 2 not sent yet
      expect(send1Completed, isFalse);
      expect(send2Completed, isFalse);
      expect(blobDc.sentMessages, isEmpty);

      // Fire onBufferedAmountLow for frame1
      blobDc.bufferedAmount = 0;
      blobDc.onBufferedAmountLow?.call(0);
      await Future<void>.delayed(Duration.zero);

      // Frame 1 sent, Frame 2 can send immediately since bufferedAmount is now 0
      await f1;
      await f2;
      expect(send1Completed, isTrue);
      expect(send2Completed, isTrue);
      expect(blobDc.sentMessages, hasLength(2));
      expect(blobDc.sentMessages[0].binary, equals(frame1));
      expect(blobDc.sentMessages[1].binary, equals(frame2));

      await testAdapter.disconnect();
    });

    test('R6: sendBlobFrame throws StateError when peer blob channel is not open or closes during wait; frame > 36 + 65,536 throws ArgumentError', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-R6', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      final blobDc = fakePc.channelsByLabel['dn5e_blob']!;
      // Not open yet (connecting)
      final validFrame = Uint8List.fromList([1, 2, 3]);
      expect(
        () => testAdapter.sendBlobFrame('node-remote', validFrame),
        throwsA(isA<StateError>()),
      );

      // Open channel
      blobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);

      // Frame longer than 36 + 65,536 bytes throws ArgumentError
      final oversizedFrame = Uint8List(36 + 65536 + 1);
      expect(
        () => testAdapter.sendBlobFrame('node-remote', oversizedFrame),
        throwsA(isA<ArgumentError>()),
      );
      expect(blobDc.sentMessages, isEmpty);

      // Channel closes while waiting on bufferedAmount
      blobDc.bufferedAmount = 2 * 1024 * 1024;
      final waitFuture = testAdapter.sendBlobFrame('node-remote', validFrame);
      await Future<void>.delayed(Duration.zero);

      blobDc.close();
      await expectLater(waitFuture, throwsA(isA<StateError>()));

      await testAdapter.disconnect();
    });

    test('R7: prunePeer and disconnect close the blob channel, and openBlobPeers updates and emits', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final fakePc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc;

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-R7', 'node-local');
      await testAdapter.connectToPeer('node-remote');

      final blobDc = fakePc.channelsByLabel['dn5e_blob']!;

      final emittedOpenPeers = <Set<String>>[];
      final peerSub = testAdapter.onBlobPeersChanged.listen(emittedOpenPeers.add);

      // Open blob channel
      blobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.openBlobPeers, contains('node-remote'));
      expect(emittedOpenPeers.last, contains('node-remote'));

      // prunePeer closes blob channel and updates openBlobPeers
      testAdapter.prunePeer('node-remote');
      await Future<void>.delayed(Duration.zero);

      expect(blobDc.isClosed, isTrue);
      expect(testAdapter.openBlobPeers.contains('node-remote'), isFalse);
      expect(emittedOpenPeers.last.contains('node-remote'), isFalse);

      // Test disconnect on new peer
      final fakePc2 = FakeRTCPeerConnection();
      connectionFactory.nextConnection = fakePc2;
      await testAdapter.connectToPeer('node-remote-2');
      final blobDc2 = fakePc2.channelsByLabel['dn5e_blob']!;
      blobDc2.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc2.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);
      expect(testAdapter.openBlobPeers, contains('node-remote-2'));

      await testAdapter.disconnect();
      expect(blobDc2.isClosed, isTrue);
      expect(testAdapter.openBlobPeers, isEmpty);

      await peerSub.cancel();
    });

    test('D1a: blob stream controllers stay open across 3 disconnect/initialize cycles', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      bool blobMessagesDone = false;
      final receivedBlobMessages = <BlobChannelMessage>[];
      final blobSub = testAdapter.blobMessages.listen(
        receivedBlobMessages.add,
        onDone: () => blobMessagesDone = true,
      );

      bool blobPeersDone = false;
      final receivedPeerEvents = <Set<String>>[];
      final peersSub = testAdapter.onBlobPeersChanged.listen(
        receivedPeerEvents.add,
        onDone: () => blobPeersDone = true,
      );

      // Cycle 1
      await testAdapter.initializeRoom('ROOM-D1', 'node-local');
      final pc1 = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc1;
      await testAdapter.connectToPeer('peer-rejoin');
      final blobDc1 = pc1.channelsByLabel['dn5e_blob']!;
      blobDc1.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc1.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      blobDc1.onMessage?.call(RTCDataChannelMessage.fromBinary(Uint8List.fromList([1, 2, 3])));
      blobDc1.onMessage?.call(RTCDataChannelMessage('text-1'));
      await Future<void>.delayed(Duration.zero);
      await testAdapter.disconnect();

      // Cycle 2 (same peer id rejoining)
      await testAdapter.initializeRoom('ROOM-D1', 'node-local');
      final pc2 = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc2;
      await testAdapter.connectToPeer('peer-rejoin');
      final blobDc2 = pc2.channelsByLabel['dn5e_blob']!;
      blobDc2.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc2.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      blobDc2.onMessage?.call(RTCDataChannelMessage.fromBinary(Uint8List.fromList([4, 5, 6])));
      blobDc2.onMessage?.call(RTCDataChannelMessage('text-2'));
      await Future<void>.delayed(Duration.zero);
      await testAdapter.disconnect();

      // Cycle 3 (same peer id + second new peer id)
      await testAdapter.initializeRoom('ROOM-D1', 'node-local');
      final pc3A = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc3A;
      await testAdapter.connectToPeer('peer-rejoin');
      final blobDc3A = pc3A.channelsByLabel['dn5e_blob']!;
      blobDc3A.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc3A.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      blobDc3A.onMessage?.call(RTCDataChannelMessage.fromBinary(Uint8List.fromList([7, 8, 9])));
      blobDc3A.onMessage?.call(RTCDataChannelMessage('text-3A'));

      final pc3B = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc3B;
      await testAdapter.connectToPeer('peer-new');
      final blobDc3B = pc3B.channelsByLabel['dn5e_blob']!;
      blobDc3B.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc3B.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      blobDc3B.onMessage?.call(RTCDataChannelMessage.fromBinary(Uint8List.fromList([10, 11, 12])));
      blobDc3B.onMessage?.call(RTCDataChannelMessage('text-3B'));
      await Future<void>.delayed(Duration.zero);
      await testAdapter.disconnect();

      expect(blobMessagesDone, isFalse);
      expect(blobPeersDone, isFalse);

      final texts = receivedBlobMessages.where((m) => m.isText).map((m) => m.text).toList();
      expect(texts, equals(['text-1', 'text-2', 'text-3A', 'text-3B']));

      final binaryBytes = receivedBlobMessages.where((m) => m.isBinary).map((m) => m.bytes!).toList();
      expect(binaryBytes.length, equals(4));
      expect(binaryBytes[0], equals(Uint8List.fromList([1, 2, 3])));
      expect(binaryBytes[1], equals(Uint8List.fromList([4, 5, 6])));
      expect(binaryBytes[2], equals(Uint8List.fromList([7, 8, 9])));
      expect(binaryBytes[3], equals(Uint8List.fromList([10, 11, 12])));

      final hasOpenRejoin = receivedPeerEvents.any((s) => s.contains('peer-rejoin'));
      final hasOpenNew = receivedPeerEvents.any((s) => s.contains('peer-new'));
      expect(hasOpenRejoin, isTrue);
      expect(hasOpenNew, isTrue);

      await blobSub.cancel();
      await peersSub.cancel();
    });

    test('D1b: control: mesh text message on newest connection arrives on watchIncomingPayloads after cycles', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      // 2 prior disconnect/initialize cycles
      for (var i = 0; i < 2; i++) {
        await testAdapter.initializeRoom('ROOM-D1B', 'node-local');
        final pc = FakeRTCPeerConnection();
        connectionFactory.nextConnection = pc;
        await testAdapter.connectToPeer('peer-old');
        await testAdapter.disconnect();
      }

      // 3rd cycle
      await testAdapter.initializeRoom('ROOM-D1B', 'node-local');
      final pcNew = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pcNew;
      await testAdapter.connectToPeer('peer-new');

      final meshMsgs = <String>[];
      final meshSub = testAdapter.watchIncomingPayloads().listen(meshMsgs.add);

      final meshDc = pcNew.channelsByLabel['dn5e_mesh']!;
      meshDc.onMessage?.call(RTCDataChannelMessage('hello-mesh-after-cycles'));
      await Future<void>.delayed(Duration.zero);

      expect(meshMsgs, contains('hello-mesh-after-cycles'));
      await meshSub.cancel();
      await testAdapter.disconnect();
    });

    test('D1c: BlobTransferService started once before disconnect/initialize sends want on new connection', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );
      final fakeStore = FakeBlobStore();
      final service = BlobTransferService(
        channel: testAdapter,
        store: fakeStore,
        servableRefs: () => [],
      );
      service.start();

      await testAdapter.initializeRoom('ROOM-D1C', 'node-local');
      await testAdapter.disconnect();

      await testAdapter.initializeRoom('ROOM-D1C', 'node-local');
      final pc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc;
      await testAdapter.connectToPeer('node-peer-d1c');

      final blobDc = pc.channelsByLabel['dn5e_blob']!;
      blobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      final ref = BlobRef(
        sha256Hex: 'aa' * 32,
        byteSize: 100,
        width: 100,
        height: 100,
        format: BlobFormat.webp,
      );

      service.fetch(ref, campaignId: 'c1');
      await Future<void>.delayed(Duration.zero);

      final sentWants = blobDc.sentMessages.where((m) => m.text.contains('"want"') == true).toList();
      expect(sentWants, hasLength(1));

      service.dispose();
      await testAdapter.disconnect();
    });

    test('D1d: fetch in progress when disconnect() called returns BlobFetchIncomplete before stallTimeout', () {
      fakeAsync((async) {
        final connectionFactory = FakeRtcPeerConnectionFactory();
        final testAdapter = WebRtcMeshAdapter(
          offerTimeout: TransportTimings.defaultOfferTimeout,
          nowMs: () => DateTime.now().millisecondsSinceEpoch,
          signalingAdapter: signalingAdapter,
          connectionFactory: connectionFactory,
        );
        final fakeStore = FakeBlobStore();
        final service = BlobTransferService(
          channel: testAdapter,
          store: fakeStore,
          servableRefs: () => [],
          stallTimeout: const Duration(seconds: 10),
        );
        service.start();

        testAdapter.initializeRoom('ROOM-D1D', 'node-local');
        async.flushMicrotasks();

        final pc = FakeRTCPeerConnection();
        connectionFactory.nextConnection = pc;
        testAdapter.connectToPeer('peer-d1d');
        async.flushMicrotasks();

        final blobDc = pc.channelsByLabel['dn5e_blob']!;
        blobDc.state = RTCDataChannelState.RTCDataChannelOpen;
        blobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
        async.flushMicrotasks();

        final ref = BlobRef(
          sha256Hex: 'bb' * 32,
          byteSize: 100,
          width: 100,
          height: 100,
          format: BlobFormat.webp,
        );

        BlobFetchResult? fetchResult;
        service.fetch(ref, campaignId: 'c1').then((res) => fetchResult = res);
        async.flushMicrotasks();

        // disconnect during fetch
        testAdapter.disconnect();
        async.elapse(const Duration(milliseconds: 50));

        expect(fetchResult, isA<BlobFetchIncomplete>());
        expect(fakeStore.hasSync(ref.sha256Hex), isFalse);

        service.dispose();
      });
    });

    test('O1a: late close of replaced blob channel does not prune or close replacement', () async {
      final inFlightPc = FakeRTCPeerConnection()..throwOnRollback = true;
      final replacementPc = FakeRTCPeerConnection();
      var pcCount = 0;
      final dynamicFactory = _DynamicFactory((_) {
        pcCount++;
        return pcCount == 1 ? inFlightPc : replacementPc;
      });

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: dynamicFactory,
      );

      await testAdapter.initializeRoom('ROOM-O1A', 'node-A'); // Node A < Node Z -> polite
      await testAdapter.connectToPeer('node-Z'); // inFlightPc created
      final oldBlobDc = inFlightPc.channelsByLabel['dn5e_blob']!;
      oldBlobDc.delayCloseEvent = true;
      oldBlobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      oldBlobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);

      final emittedPeers = <Set<String>>[];
      final sub = testAdapter.onBlobPeersChanged.listen(emittedPeers.add);

      // Colliding offer triggers rollback failure and replacement connection
      final collidingOffer = SignalingMessage(
        id: 'offer-colliding',
        roomCode: 'ROOM-O1A',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-colliding',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      final newBlobDc = replacementPc.channelsByLabel['dn5e_blob']!;
      newBlobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      newBlobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.openBlobPeers, contains('node-Z'));

      emittedPeers.clear();
      // Deliver old blob channel close event
      oldBlobDc.deliverHeldCloseEvent();
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.openBlobPeers, contains('node-Z'));
      expect(emittedPeers.any((s) => !s.contains('node-Z')), isFalse);
      expect(newBlobDc.isClosed, isFalse);

      final frame = Uint8List(37);
      await testAdapter.sendBlobFrame('node-Z', frame);
      expect(newBlobDc.sentMessages, hasLength(1));

      await sub.cancel();
      await testAdapter.disconnect();
    });

    test('O1b: late close of replaced mesh channel does not prune replacement connection or channels', () async {
      final inFlightPc = FakeRTCPeerConnection()..throwOnRollback = true;
      final replacementPc = FakeRTCPeerConnection();
      var pcCount = 0;
      final dynamicFactory = _DynamicFactory((_) {
        pcCount++;
        return pcCount == 1 ? inFlightPc : replacementPc;
      });

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: dynamicFactory,
      );

      await testAdapter.initializeRoom('ROOM-O1B', 'node-A');
      await testAdapter.connectToPeer('node-Z');
      final oldMeshDc = inFlightPc.dataChannel;
      oldMeshDc.delayCloseEvent = true;

      final collidingOffer = SignalingMessage(
        id: 'offer-colliding',
        roomCode: 'ROOM-O1B',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-colliding',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      final newMeshDc = replacementPc.dataChannel;
      replacementPc.onDataChannel?.call(newMeshDc);
      newMeshDc.state = RTCDataChannelState.RTCDataChannelOpen;
      newMeshDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      final newBlobDc = replacementPc.channelsByLabel['dn5e_blob']!;
      newBlobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      newBlobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('node-Z'));

      oldMeshDc.deliverHeldCloseEvent();
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('node-Z'));
      expect(replacementPc.isClosed, isFalse);
      expect(newMeshDc.isClosed, isFalse);
      expect(newBlobDc.isClosed, isFalse);

      await testAdapter.disconnect();
    });

    test('O1c: late ICE failed from old peer connection does not prune replacement', () async {
      final inFlightPc = FakeRTCPeerConnection()..throwOnRollback = true;
      final replacementPc = FakeRTCPeerConnection();
      var pcCount = 0;
      final dynamicFactory = _DynamicFactory((_) {
        pcCount++;
        return pcCount == 1 ? inFlightPc : replacementPc;
      });

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: dynamicFactory,
      );

      await testAdapter.initializeRoom('ROOM-O1C', 'node-A');
      await testAdapter.connectToPeer('node-Z');

      inFlightPc.holdIceState(RTCIceConnectionState.RTCIceConnectionStateFailed);

      final collidingOffer = SignalingMessage(
        id: 'offer-colliding',
        roomCode: 'ROOM-O1C',
        fromNodeId: 'node-Z',
        toNodeId: 'node-A',
        type: SignalingType.offer,
        sdp: 'v=0\r\no=sdp-colliding',
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      signalingAdapter.emitIncomingSignal(collidingOffer);
      await Future<void>.delayed(Duration.zero);

      final newMeshDc = replacementPc.dataChannel;
      replacementPc.onDataChannel?.call(newMeshDc);
      newMeshDc.state = RTCDataChannelState.RTCDataChannelOpen;
      newMeshDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('node-Z'));

      inFlightPc.deliverHeldIceEvent();
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('node-Z'));
      expect(replacementPc.isClosed, isFalse);

      await testAdapter.disconnect();
    });

    test('O1d: rejoin case: held close events from prior cycle do not prune reconnected peer', () async {
      final pc1 = FakeRTCPeerConnection();
      final pc2 = FakeRTCPeerConnection();
      var pcCount = 0;
      final dynamicFactory = _DynamicFactory((_) {
        pcCount++;
        return pcCount == 1 ? pc1 : pc2;
      });

      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: dynamicFactory,
      );

      await testAdapter.initializeRoom('ROOM-O1D', 'node-local');
      await testAdapter.connectToPeer('peer-P');
      final meshDc1 = pc1.dataChannel..delayCloseEvent = true;
      pc1.onDataChannel?.call(meshDc1);
      meshDc1.state = RTCDataChannelState.RTCDataChannelOpen;
      meshDc1.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      final blobDc1 = pc1.channelsByLabel['dn5e_blob']!..delayCloseEvent = true;
      blobDc1.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc1.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      await testAdapter.disconnect();

      await testAdapter.initializeRoom('ROOM-O1D', 'node-local');
      await testAdapter.connectToPeer('peer-P');
      final meshDc2 = pc2.dataChannel;
      pc2.onDataChannel?.call(meshDc2);
      meshDc2.state = RTCDataChannelState.RTCDataChannelOpen;
      meshDc2.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      final blobDc2 = pc2.channelsByLabel['dn5e_blob']!;
      blobDc2.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc2.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('peer-P'));
      expect(testAdapter.openBlobPeers, contains('peer-P'));

      // Deliver held close events from cycle 1
      meshDc1.deliverHeldCloseEvent();
      blobDc1.deliverHeldCloseEvent();
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('peer-P'));
      expect(testAdapter.openBlobPeers, contains('peer-P'));

      await testAdapter.disconnect();
    });

    test('O1e: controls: close of current objects still prunes/removes', () async {
      final connectionFactory = FakeRtcPeerConnectionFactory();
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: connectionFactory,
      );

      await testAdapter.initializeRoom('ROOM-O1E', 'node-local');
      final pc = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc;
      await testAdapter.connectToPeer('peer-ctl');

      final meshDc = pc.dataChannel..delayCloseEvent = true;
      pc.onDataChannel?.call(meshDc);
      meshDc.state = RTCDataChannelState.RTCDataChannelOpen;
      meshDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      final blobDc = pc.channelsByLabel['dn5e_blob']!..delayCloseEvent = true;
      blobDc.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);

      expect(testAdapter.connectedPeers, contains('peer-ctl'));
      expect(testAdapter.openBlobPeers, contains('peer-ctl'));

      // 1. Current blob channel close removes from openBlobPeers
      await blobDc.close();
      blobDc.deliverHeldCloseEvent();
      await Future<void>.delayed(Duration.zero);
      expect(testAdapter.openBlobPeers.contains('peer-ctl'), isFalse);
      expect(testAdapter.connectedPeers, contains('peer-ctl')); // mesh still open

      // Re-register blob channel for next check
      final blobDc2 = FakeRTCDataChannel(label: 'dn5e_blob');
      testAdapter.registerMockBlobDataChannel('peer-ctl', blobDc2);
      blobDc2.state = RTCDataChannelState.RTCDataChannelOpen;
      blobDc2.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      expect(testAdapter.openBlobPeers, contains('peer-ctl'));

      // 2. Current mesh channel close prunes peer
      await meshDc.close();
      meshDc.deliverHeldCloseEvent();
      await Future<void>.delayed(Duration.zero);
      expect(testAdapter.connectedPeers.contains('peer-ctl'), isFalse);
      expect(testAdapter.openBlobPeers.contains('peer-ctl'), isFalse);

      // Re-connect peer for ICE check
      final pc2 = FakeRTCPeerConnection();
      connectionFactory.nextConnection = pc2;
      await testAdapter.connectToPeer('peer-ice');
      final meshDcIce = pc2.dataChannel;
      pc2.onDataChannel?.call(meshDcIce);
      meshDcIce.state = RTCDataChannelState.RTCDataChannelOpen;
      meshDcIce.onDataChannelState?.call(RTCDataChannelState.RTCDataChannelOpen);
      await Future<void>.delayed(Duration.zero);
      expect(testAdapter.connectedPeers, contains('peer-ice'));

      // 3. Current ICE failed prunes peer
      pc2.holdIceState(RTCIceConnectionState.RTCIceConnectionStateFailed);
      pc2.deliverHeldIceEvent();
      await Future<void>.delayed(Duration.zero);
      expect(testAdapter.connectedPeers.contains('peer-ice'), isFalse);

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.1: handshake messages for one peer run in order while different peers run concurrently',
        () async {
      final gateA = Completer<void>();
      final pcA = FakeRTCPeerConnection()
        ..setRemoteDescriptionGate = gateA.future;
      final pcB = FakeRTCPeerConnection();
      var count = 0;
      final factory = _DynamicFactory((_) {
        count++;
        return count == 1 ? pcA : pcB;
      });
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: factory,
      );
      await testAdapter.initializeRoom('ROOM-71', 'node-local');

      final now = DateTime.now().millisecondsSinceEpoch;
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'offer-a',
        roomCode: 'ROOM-71',
        fromNodeId: 'peer-A',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-a',
        timestamp: now,
      ));
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'cand-a',
        roomCode: 'ROOM-71',
        fromNodeId: 'peer-A',
        toNodeId: 'node-local',
        type: SignalingType.candidate,
        candidate: const {
          'candidate': 'cand-for-a',
          'sdpMid': '0',
          'sdpMLineIndex': 0,
        },
        timestamp: now,
      ));
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'offer-b',
        roomCode: 'ROOM-71',
        fromNodeId: 'peer-B',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-b',
        timestamp: now,
      ));

      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Peer B finished concurrently while Peer A is still gated in setRemoteDescription.
      expect(pcB.remoteDescription?.sdp, 'sdp-b');
      expect(pcB.localDescription?.type, 'answer');
      // Peer A's candidate must NOT have been applied before setRemoteDescription finished.
      expect(pcA.addedCandidates, isEmpty);

      gateA.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(pcA.remoteDescription?.sdp, 'sdp-a');
      expect(pcA.addedCandidates.map((c) => c.candidate), ['cand-for-a']);
      final setIdx = pcA.operationOrder.indexOf('setRemoteDescription:offer');
      final candIdx = pcA.operationOrder.indexOf('addCandidate:cand-for-a');
      expect(setIdx, greaterThanOrEqualTo(0));
      expect(candIdx, greaterThan(setIdx));

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.2: early ICE candidate before offer is queued and applied after offer',
        () async {
      final pc = FakeRTCPeerConnection();
      final factory = FakeRtcPeerConnectionFactory()..nextConnection = pc;
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: factory,
      );
      await testAdapter.initializeRoom('ROOM-72-OFFER', 'node-local');

      final now = DateTime.now().millisecondsSinceEpoch;
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'early-cand-1',
        roomCode: 'ROOM-72-OFFER',
        fromNodeId: 'peer-1',
        toNodeId: 'node-local',
        type: SignalingType.candidate,
        candidate: const {
          'candidate': 'candidate:early-1',
          'sdpMid': '0',
          'sdpMLineIndex': 0,
        },
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(pc.addedCandidates, isEmpty);

      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'offer-1',
        roomCode: 'ROOM-72-OFFER',
        fromNodeId: 'peer-1',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-offer-1',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(pc.addedCandidates.map((c) => c.candidate), ['candidate:early-1']);
      final setIdx = pc.operationOrder.indexOf('setRemoteDescription:offer');
      final candIdx = pc.operationOrder.indexOf('addCandidate:candidate:early-1');
      expect(setIdx, greaterThanOrEqualTo(0));
      expect(candIdx, greaterThan(setIdx));
      expect(
        deletedSignalingDocs,
        contains('rooms/ROOM-72-OFFER/nodes/node-local/signals/early-cand-1'),
      );

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.2: early ICE candidate before answer is queued and applied after answer',
        () async {
      final pc = FakeRTCPeerConnection();
      final factory = FakeRtcPeerConnectionFactory()..nextConnection = pc;
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: factory,
      );
      await testAdapter.initializeRoom('ROOM-72-ANS', 'node-local');
      await testAdapter.connectToPeer('peer-1');

      final now = DateTime.now().millisecondsSinceEpoch;
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'early-cand-ans',
        roomCode: 'ROOM-72-ANS',
        fromNodeId: 'peer-1',
        toNodeId: 'node-local',
        type: SignalingType.candidate,
        candidate: const {
          'candidate': 'candidate:before-answer',
          'sdpMid': '0',
          'sdpMLineIndex': 0,
        },
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // PC exists, but remote description is not set yet -> must be queued, not added.
      expect(pc.addedCandidates, isEmpty);

      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'ans-1',
        roomCode: 'ROOM-72-ANS',
        fromNodeId: 'peer-1',
        toNodeId: 'node-local',
        type: SignalingType.answer,
        sdp: 'sdp-answer-1',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        pc.addedCandidates.map((c) => c.candidate),
        ['candidate:before-answer'],
      );
      final setIdx = pc.operationOrder.indexOf('setRemoteDescription:answer');
      final candIdx =
          pc.operationOrder.indexOf('addCandidate:candidate:before-answer');
      expect(setIdx, greaterThanOrEqualTo(0));
      expect(candIdx, greaterThan(setIdx));

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.2: early ICE candidate queue is capped at 50 and 51st is dropped',
        () async {
      final pc = FakeRTCPeerConnection();
      final factory = FakeRtcPeerConnectionFactory()..nextConnection = pc;
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: factory,
      );
      await testAdapter.initializeRoom('ROOM-72-CAP', 'node-local');

      final now = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < 51; i++) {
        signalingAdapter.emitIncomingSignal(SignalingMessage(
          id: 'cand-$i',
          roomCode: 'ROOM-72-CAP',
          fromNodeId: 'peer-cap',
          toNodeId: 'node-local',
          type: SignalingType.candidate,
          candidate: {
            'candidate': 'candidate:$i',
            'sdpMid': '0',
            'sdpMLineIndex': 0,
          },
          timestamp: now,
        ));
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // 51st candidate doc was dropped and deleted immediately.
      expect(
        deletedSignalingDocs,
        contains('rooms/ROOM-72-CAP/nodes/node-local/signals/cand-50'),
      );

      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'offer-cap',
        roomCode: 'ROOM-72-CAP',
        fromNodeId: 'peer-cap',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-cap',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(pc.addedCandidates, hasLength(50));
      expect(pc.addedCandidates.first.candidate, 'candidate:0');
      expect(pc.addedCandidates.last.candidate, 'candidate:49');

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.2: prunePeer clears queued early ICE candidates and deletes their signal docs',
        () async {
      final pc = FakeRTCPeerConnection();
      final factory = FakeRtcPeerConnectionFactory()..nextConnection = pc;
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: factory,
      );
      await testAdapter.initializeRoom('ROOM-72-PRUNE', 'node-local');

      final now = DateTime.now().millisecondsSinceEpoch;
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'stale-early-cand',
        roomCode: 'ROOM-72-PRUNE',
        fromNodeId: 'peer-p',
        toNodeId: 'node-local',
        type: SignalingType.candidate,
        candidate: const {
          'candidate': 'candidate:stale',
          'sdpMid': '0',
          'sdpMLineIndex': 0,
        },
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      testAdapter.prunePeer('peer-p');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(
        deletedSignalingDocs,
        contains('rooms/ROOM-72-PRUNE/nodes/node-local/signals/stale-early-cand'),
      );

      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'fresh-offer',
        roomCode: 'ROOM-72-PRUNE',
        fromNodeId: 'peer-p',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-fresh',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(pc.addedCandidates, isEmpty);

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.3: two initializeRoom calls leave one listener and send one join per start',
        () async {
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final factory = FakeRtcPeerConnectionFactory();
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
      );

      await testAdapter.initializeRoom('ROOM-73', 'node-local');
      expect(recordingSignaling.broadcastJoinCalls, 1);

      await testAdapter.initializeRoom('ROOM-73', 'node-local');
      expect(recordingSignaling.broadcastJoinCalls, 2);

      final now = DateTime.now().millisecondsSinceEpoch;
      recordingSignaling.emitIncomingSignal(SignalingMessage(
        id: 'offer-once',
        roomCode: 'ROOM-73',
        fromNodeId: 'peer-x',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-once',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(recordingSignaling.sendAnswerCalls, 1);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 7.3: initializeRoom subscribes to incoming signals before broadcasting join',
        () async {
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: recordingSignaling,
        connectionFactory: FakeRtcPeerConnectionFactory(),
      );

      await testAdapter.initializeRoom('ROOM-73-ORD', 'node-local');

      final listenIdx = recordingSignaling.events.indexOf('watchIncomingSignals');
      final joinIdx = recordingSignaling.events.indexOf('broadcastJoin');
      expect(listenIdx, greaterThanOrEqualTo(0));
      expect(joinIdx, greaterThan(listenIdx));
      expect(recordingSignaling.hadListenerOnJoin, isTrue);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 7.4: broadcastPayload sends only on open channels, does not throw when none open, and prunes on send error',
        () async {
      await adapter.initializeRoom('ROOM-74', 'node-local');

      // No channels: does not throw.
      await adapter.broadcastPayload('{"msg":"alone"}');

      final openCh = FakeRTCDataChannel(label: 'dn5e_mesh')
        ..state = RTCDataChannelState.RTCDataChannelOpen;
      final connectingCh = FakeRTCDataChannel(label: 'dn5e_mesh')
        ..state = RTCDataChannelState.RTCDataChannelConnecting;
      adapter.registerMockDataChannel('peer-open', openCh);
      adapter.registerMockDataChannel('peer-conn', connectingCh);

      await adapter.broadcastPayload('{"msg":"hello"}');
      expect(openCh.sentMessages.map((m) => m.text), ['{"msg":"hello"}']);
      expect(connectingCh.sentMessages, isEmpty);
      expect(adapter.openPeers, {'peer-open'});

      // Send error logs and prunes peer without throwing.
      openCh.throwOnSend = true;
      await adapter.broadcastPayload('{"msg":"boom"}');
      expect(adapter.openPeers, isEmpty);
      expect(adapter.connectedPeers.contains('peer-open'), isFalse);
    });

    test(
        'Fix 7.4: offer-only peerLastHeard is recorded and kept after prunePeer',
        () async {
      final pc = FakeRTCPeerConnection();
      final factory = FakeRtcPeerConnectionFactory()..nextConnection = pc;
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: signalingAdapter,
        connectionFactory: factory,
      );
      await testAdapter.initializeRoom('ROOM-74-HEARD', 'node-local');

      final now = DateTime.now().millisecondsSinceEpoch;
      signalingAdapter.emitIncomingSignal(SignalingMessage(
        id: 'offer-heard',
        roomCode: 'ROOM-74-HEARD',
        fromNodeId: 'peer-heard',
        toNodeId: 'node-local',
        type: SignalingType.offer,
        sdp: 'sdp-heard',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(testAdapter.peerLastHeard.containsKey('peer-heard'), isTrue);
      final heardBeforePrune = testAdapter.peerLastHeard['peer-heard'];

      testAdapter.prunePeer('peer-heard');
      expect(testAdapter.connectedPeers.contains('peer-heard'), isFalse);
      expect(testAdapter.peerLastHeard['peer-heard'], heardBeforePrune);

      await testAdapter.disconnect();
    });

    test(
        'Fix 7.4: connectToPeer is idempotent while a connection is already being set up',
        () async {
      final gate = Completer<void>();
      var createCalls = 0;
      final slowFactory = _AsyncFactory((_) async {
        createCalls++;
        await gate.future;
        return FakeRTCPeerConnection();
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        signalingAdapter: recordingSignaling,
        connectionFactory: slowFactory,
      );
      await testAdapter.initializeRoom('ROOM-74-IDEM', 'node-local');

      final f1 = testAdapter.connectToPeer('peer-dup');
      final f2 = testAdapter.connectToPeer('peer-dup');
      gate.complete();
      await Future.wait([f1, f2]);

      expect(createCalls, 1);
      expect(recordingSignaling.sendOfferCalls, 1);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 3.1: unanswered offer is dropped after offerTimeout so next connectToPeer sends a new offer',
        () async {
      var now = DateTime.now().millisecondsSinceEpoch;
      final createdConnections = <FakeRTCPeerConnection>[];
      final factory = _AsyncFactory((_) async {
        final pc = FakeRTCPeerConnection();
        createdConnections.add(pc);
        return pc;
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
        nowMs: () => now,
      );
      await testAdapter.initializeRoom('ROOM-31-RETRY', 'node-dm');

      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 1);
      expect(createdConnections.length, 1);

      // Six more calls spread over less than 15s (offerTimeout): still 1 offer.
      for (var i = 1; i <= 6; i++) {
        now += 2000; // up to +12s < 15s
        await testAdapter.connectToPeer('node-pl');
      }
      expect(recordingSignaling.sendOfferCalls, 1);
      expect(createdConnections.first.isClosed, isFalse);

      // Advance past offerTimeout (15s) and retry: first connection closed, offer 2 sent.
      now += 4000; // total +16s >= 15s
      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 2);
      expect(createdConnections.length, 2);
      expect(createdConnections.first.isClosed, isTrue);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 3.1 control: connection with an answer set before offerTimeout is not dropped on later connectToPeer',
        () async {
      var now = DateTime.now().millisecondsSinceEpoch;
      final createdConnections = <FakeRTCPeerConnection>[];
      final factory = _AsyncFactory((_) async {
        final pc = FakeRTCPeerConnection();
        createdConnections.add(pc);
        return pc;
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
        nowMs: () => now,
      );
      await testAdapter.initializeRoom('ROOM-31-CTRL', 'node-dm');

      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 1);

      // Answer arrives before offerTimeout.
      now += 2000;
      recordingSignaling.emitIncomingSignal(SignalingMessage(
        id: 'ans-1',
        roomCode: 'ROOM-31-CTRL',
        fromNodeId: 'node-pl',
        toNodeId: 'node-dm',
        type: SignalingType.answer,
        sdp: 'fake-answer-sdp',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Advance well past offerTimeout and retry: no new offer, nothing closed.
      now += 30000;
      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 1);
      expect(createdConnections.first.isClosed, isFalse);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 3.1: connection this device is answering is not dropped after offerTimeout',
        () async {
      var now = DateTime.now().millisecondsSinceEpoch;
      final createdConnections = <FakeRTCPeerConnection>[];
      final factory = _AsyncFactory((_) async {
        final pc = FakeRTCPeerConnection();
        createdConnections.add(pc);
        return pc;
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
        nowMs: () => now,
      );
      await testAdapter.initializeRoom('ROOM-31-ANS', 'node-pl');

      // Receive an offer from DM (this device is answering).
      recordingSignaling.emitIncomingSignal(SignalingMessage(
        id: 'offer-from-dm',
        roomCode: 'ROOM-31-ANS',
        fromNodeId: 'node-dm',
        toNodeId: 'node-pl',
        type: SignalingType.offer,
        sdp: 'fake-offer-sdp',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(recordingSignaling.sendAnswerCalls, 1);
      expect(createdConnections.length, 1);

      // Advance past offerTimeout and call connectToPeer: must NOT drop the answered connection.
      now += 30000;
      await testAdapter.connectToPeer('node-dm');
      expect(recordingSignaling.sendOfferCalls, 0);
      expect(createdConnections.first.isClosed, isFalse);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 3.1: after replacement offer is answered, channel opens and peer appears in openPeers',
        () async {
      var now = DateTime.now().millisecondsSinceEpoch;
      final createdConnections = <FakeRTCPeerConnection>[];
      final factory = _AsyncFactory((_) async {
        final pc = FakeRTCPeerConnection();
        createdConnections.add(pc);
        return pc;
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
        nowMs: () => now,
      );
      await testAdapter.initializeRoom('ROOM-31-OPEN', 'node-dm');

      await testAdapter.connectToPeer('node-pl');
      now += 16000;
      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 2);
      expect(createdConnections.length, 2);

      // Answer the second offer and transition its FakeRTCDataChannel to Open.
      recordingSignaling.emitIncomingSignal(SignalingMessage(
        id: 'ans-2',
        roomCode: 'ROOM-31-OPEN',
        fromNodeId: 'node-pl',
        toNodeId: 'node-dm',
        type: SignalingType.answer,
        sdp: 'fake-answer-sdp-2',
        timestamp: now,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final secondPc = createdConnections[1];
      final meshChannel = secondPc.channelsByLabel['dn5e_mesh']!;
      meshChannel.state = RTCDataChannelState.RTCDataChannelOpen;
      meshChannel.onDataChannelState
          ?.call(RTCDataChannelState.RTCDataChannelOpen);

      expect(testAdapter.openPeers, contains('node-pl'));

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 2.1: failed first sendOffer still times out after offerTimeout so later connectToPeer sends a second offer',
        () async {
      var now = 1000000;
      final createdConnections = <FakeRTCPeerConnection>[];
      final factory = _AsyncFactory((_) async {
        final pc = FakeRTCPeerConnection();
        createdConnections.add(pc);
        return pc;
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      )..failSendOfferRemaining = 1;
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
        nowMs: () => now,
      );
      await testAdapter.initializeRoom('ROOM-21-SEND', 'node-dm');

      // First sendOffer throws; connectToPeer surfaces the error.
      await expectLater(
        testAdapter.connectToPeer('node-pl'),
        throwsStateError,
      );
      expect(recordingSignaling.sendOfferCalls, 1);
      expect(createdConnections.length, 1);

      // Six more calls spread over less than offerTimeout (15s): no new offer attempt.
      for (var i = 0; i < 6; i++) {
        now += 2000;
        await testAdapter.connectToPeer('node-pl');
      }
      expect(recordingSignaling.sendOfferCalls, 1);
      expect(createdConnections.length, 1);
      expect(createdConnections.first.isClosed, isFalse);

      // Advance past offerTimeout and retry: first connection closed, second offer sent.
      now += 4000;
      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 2);
      expect(createdConnections.length, 2);
      expect(createdConnections.first.isClosed, isTrue);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });

    test(
        'Fix 2.1: failed first createOffer still times out after offerTimeout so later connectToPeer sends a new offer',
        () async {
      var now = 1000000;
      final createdConnections = <FakeRTCPeerConnection>[];
      final factory = _AsyncFactory((_) async {
        final pc = FakeRTCPeerConnection()
          ..throwOnCreateOffer = createdConnections.isEmpty;
        createdConnections.add(pc);
        return pc;
      });
      final recordingSignaling = _RecordingSignalingAdapter(
        onDeleteDocument: (path) async => deletedSignalingDocs.add(path),
      );
      final testAdapter = WebRtcMeshAdapter(
        offerTimeout: TransportTimings.defaultOfferTimeout,
        signalingAdapter: recordingSignaling,
        connectionFactory: factory,
        nowMs: () => now,
      );
      await testAdapter.initializeRoom('ROOM-21-CREATE', 'node-dm');

      // First createOffer throws; connectToPeer surfaces the error.
      await expectLater(
        testAdapter.connectToPeer('node-pl'),
        throwsStateError,
      );
      expect(recordingSignaling.sendOfferCalls, 0);
      expect(createdConnections.length, 1);

      // Six more calls spread over less than offerTimeout (15s): no new offer attempt.
      for (var i = 0; i < 6; i++) {
        now += 2000;
        await testAdapter.connectToPeer('node-pl');
      }
      expect(recordingSignaling.sendOfferCalls, 0);
      expect(createdConnections.length, 1);
      expect(createdConnections.first.isClosed, isFalse);

      // Advance past offerTimeout and retry: first connection closed, new offer sent.
      now += 4000;
      await testAdapter.connectToPeer('node-pl');
      expect(recordingSignaling.sendOfferCalls, 1);
      expect(createdConnections.length, 2);
      expect(createdConnections.first.isClosed, isTrue);

      await testAdapter.disconnect();
      await recordingSignaling.dispose();
    });
  });
}

class _AsyncFactory implements IRtcPeerConnectionFactory {
  final Future<RTCPeerConnection> Function(Map<String, dynamic> config) _builder;
  _AsyncFactory(this._builder);

  @override
  Future<RTCPeerConnection> createConnection(
      Map<String, dynamic> configuration) {
    return _builder(configuration);
  }
}

class _RecordingSignalingAdapter extends FirebaseSignalingAdapter {
  int broadcastJoinCalls = 0;
  int sendOfferCalls = 0;
  int sendAnswerCalls = 0;
  int failSendOfferRemaining = 0;
  bool hadListenerOnJoin = false;
  int _activeListeners = 0;
  final List<String> events = [];

  _RecordingSignalingAdapter({super.onDeleteDocument})
      : super(nowMs: () => DateTime.now().millisecondsSinceEpoch);

  @override
  Stream<SignalingMessage> watchIncomingSignals() {
    events.add('watchIncomingSignals');
    final base = super.watchIncomingSignals();
    return Stream<SignalingMessage>.multi((controller) {
      _activeListeners++;
      final sub = base.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = () {
        _activeListeners--;
        return sub.cancel();
      };
    });
  }

  @override
  Future<String> broadcastJoin() {
    events.add('broadcastJoin');
    broadcastJoinCalls++;
    hadListenerOnJoin = _activeListeners > 0;
    return super.broadcastJoin();
  }

  @override
  Future<String> sendOffer({required String toNodeId, required String sdp}) {
    events.add('sendOffer:$toNodeId');
    sendOfferCalls++;
    if (failSendOfferRemaining > 0) {
      failSendOfferRemaining--;
      return Future<String>.error(StateError('Simulated sendOffer failure'));
    }
    return super.sendOffer(toNodeId: toNodeId, sdp: sdp);
  }

  @override
  Future<String> sendAnswer({required String toNodeId, required String sdp}) {
    events.add('sendAnswer:$toNodeId');
    sendAnswerCalls++;
    return super.sendAnswer(toNodeId: toNodeId, sdp: sdp);
  }
}

class _DynamicFactory implements IRtcPeerConnectionFactory {
  final RTCPeerConnection Function(Map<String, dynamic> config) _builder;
  _DynamicFactory(this._builder);

  @override
  Future<RTCPeerConnection> createConnection(
      Map<String, dynamic> configuration) async {
    return _builder(configuration);
  }
}
