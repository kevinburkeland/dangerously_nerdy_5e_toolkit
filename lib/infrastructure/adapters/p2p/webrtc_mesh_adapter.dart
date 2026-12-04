import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import '../../../application/blob/blob_channel_port.dart';
import '../../../application/blob/blob_transfer_protocol.dart';
import '../../../application/ports/mesh_transport_port.dart';
import '../../services/logging_service.dart';
import 'firebase_signaling_adapter.dart';
import 'signaling_message.dart';

/// Pluggable peer connection factory interface allowing headless tests
/// to mock WebRTC native platform channels.
abstract class IRtcPeerConnectionFactory {
  Future<RTCPeerConnection> createConnection(
      Map<String, dynamic> configuration);
}

class DefaultRtcPeerConnectionFactory implements IRtcPeerConnectionFactory {
  const DefaultRtcPeerConnectionFactory();

  @override
  Future<RTCPeerConnection> createConnection(
      Map<String, dynamic> configuration) {
    return createPeerConnection(configuration);
  }
}

/// WebRTC P2P DataChannel Mesh adapter implementing [IP2pTransportPort] and [BlobChannelPort].
/// Maintains full mesh DataChannels between all peers in the room, handles
/// heartbeat ping/pong keepalives, and tracks peer activity timestamps.
class WebRtcMeshAdapter implements MeshTransportPort, BlobChannelPort {
  final FirebaseSignalingAdapter? _signalingAdapter;
  final IRtcPeerConnectionFactory _connectionFactory;
  final Map<String, dynamic> _rtcConfiguration;

  String? _roomCode;
  String? _localNodeId;
  bool _isDisposed = false;

  final Map<String, RTCPeerConnection> _peerConnections = {};
  final Map<String, RTCDataChannel> _dataChannels = {};
  final Map<String, RTCDataChannel> _blobDataChannels = {};
  final Map<String, int> _peerLastActiveTimestamps = {};
  final Map<String, Future<void>> _blobSendChains = {};

  StreamController<String> _incomingPayloadsController =
      StreamController<String>.broadcast(sync: false);
  StreamController<Set<String>> _peersChangedController =
      StreamController<Set<String>>.broadcast();
  final StreamController<BlobChannelMessage> _blobMessagesController =
      StreamController<BlobChannelMessage>.broadcast();
  final StreamController<Set<String>> _blobPeersChangedController =
      StreamController<Set<String>>.broadcast();
  StreamSubscription<SignalingMessage>? _signalingSubscription;
  Timer? _heartbeatTimer;

  WebRtcMeshAdapter({
    this._signalingAdapter,
    this._connectionFactory =
        const DefaultRtcPeerConnectionFactory(),
    Map<String, dynamic>? rtcConfiguration,
  })  : _rtcConfiguration = rtcConfiguration ??
            {
              'iceServers': [
                {'urls': 'stun:stun.l.google.com:19302'},
                {'urls': 'stun:stun1.l.google.com:19302'},
                {'urls': 'stun:stun2.l.google.com:19302'},
                {'urls': 'stun:stun.cloudflare.com:3478'},
              ],
              'sdpSemantics': 'unified-plan',
            };

  /// Ephemeral signaling adapter managing WebRTC handshakes.
  FirebaseSignalingAdapter? get signalingAdapter => _signalingAdapter;

  @override
  TransportState get currentState => _isDisposed
      ? TransportState.offline
      : (_dataChannels.isNotEmpty
          ? TransportState.webRtc
          : TransportState.connecting);

  @override
  Map<String, int> get peerLastSeen => peerLastActiveTimestamps;

  /// Map of connected peer node IDs to their last active timestamp (epoch ms).
  Map<String, int> get peerLastActiveTimestamps =>
      Map.unmodifiable(_peerLastActiveTimestamps);

  /// Currently connected peer node IDs.
  Set<String> get connectedPeers => Set.unmodifiable(_dataChannels.keys);

  @override
  Set<String> get openPeers => _dataChannels.entries
      .where((e) => e.value.state == RTCDataChannelState.RTCDataChannelOpen)
      .map((e) => e.key)
      .toSet();

  @override
  Map<String, int> get peerLastHeard => peerLastActiveTimestamps;

  /// Reactive stream emitting the active set of connected peers on connection changes.
  @override
  Stream<Set<String>> get onPeersChanged => _peersChangedController.stream;

  @override
  Set<String> get openBlobPeers => _blobDataChannels.entries
      .where((e) => e.value.state == RTCDataChannelState.RTCDataChannelOpen)
      .map((e) => e.key)
      .toSet();

  @override
  Stream<Set<String>> get onBlobPeersChanged =>
      _blobPeersChangedController.stream;

  @override
  Stream<BlobChannelMessage> get blobMessages =>
      _blobMessagesController.stream;

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  @override
  Future<void> prepareSession() async {
    await signalingAdapter?.cleanUpSignalingSession();
  }

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async {
    return _dataChannels.values.any(
      (ch) => ch.state == RTCDataChannelState.RTCDataChannelOpen,
    );
  }

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    _roomCode = roomCode.trim().toUpperCase();
    _localNodeId = localNodeId;
    _isDisposed = false;

    if (_incomingPayloadsController.isClosed) {
      _incomingPayloadsController =
          StreamController<String>.broadcast(sync: false);
    }
    if (_peersChangedController.isClosed) {
      _peersChangedController = StreamController<Set<String>>.broadcast();
    }

    final signaling = _signalingAdapter;
    if (signaling != null) {
      await signaling.initialize(
        roomCode: _roomCode!,
        localNodeId: _localNodeId!,
      );

      _signalingSubscription =
          signaling.watchIncomingSignals().listen(_handleIncomingSignal);

      // Broadcast join presence so existing peers can establish connections
      try {
        await signaling.broadcastJoin();
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC broadcastJoin presence failed');
      }
    }

    // Start sending periodic heartbeat pings (every 2 seconds)
    _startHeartbeatPings();
  }

  /// Sends periodic heartbeat pings to all connected data channels.
  void _startHeartbeatPings() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_isDisposed) return;
      _sendHeartbeatPing();
    });
  }

  void _sendHeartbeatPing() {
    final pingPayload = jsonEncode({
      '_protocol': 'heartbeat_ping',
      'from': _localNodeId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });

    for (final entry in _dataChannels.entries) {
      try {
        entry.value.send(RTCDataChannelMessage(pingPayload));
      } catch (_) {
        // intentional: peer unreachable; handled during zombie pruning
      }
    }
  }

  /// Handles incoming ephemeral signaling message (offer, answer, candidate, peerJoin).
  Future<void> _handleIncomingSignal(SignalingMessage message) async {
    if (_isDisposed || message.fromNodeId == _localNodeId) return;

    final peerId = message.fromNodeId;

    switch (message.type) {
      case SignalingType.peerJoin:
        if (peerId != _localNodeId) {
          if (!_dataChannels.containsKey(peerId) &&
              !_peerConnections.containsKey(peerId)) {
            await connectToPeer(peerId);
          }
        }
        if (_signalingAdapter != null) {
          await _signalingAdapter.deleteSignal(message.id);
        }
      case SignalingType.peerLeave:
        prunePeer(peerId);
        if (_signalingAdapter != null) {
          await _signalingAdapter.deleteSignal(message.id);
        }
      case SignalingType.offer:
        await _handleOffer(peerId, message.sdp!, message.id);
      case SignalingType.answer:
        await _handleAnswer(peerId, message.sdp!, message.id);
      case SignalingType.candidate:
        if (message.candidate != null) {
          await _handleCandidate(peerId, message.candidate!, message.id);
        }
    }
  }

  /// Initiates connection to a new peer by creating an offer.
  @override
  Future<void> connectToPeer(String peerNodeId) async {
    if (_isDisposed || _peerConnections.containsKey(peerNodeId)) return;

    final pc = await _createPeerConnectionWithBlobChannel(peerNodeId);
    _peerConnections[peerNodeId] = pc;

    // Create outbound DataChannel
    final dcInit = RTCDataChannelInit()
      ..ordered = true
      ..maxRetransmits = 30;
    final dc = await pc.createDataChannel('dn5e_mesh', dcInit);
    _registerDataChannel(peerNodeId, dc);

    _setupPeerConnectionCallbacks(peerNodeId, pc);

    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);

    final signaling = _signalingAdapter;
    if (signaling != null && offer.sdp != null) {
      await signaling.sendOffer(
        toNodeId: peerNodeId,
        sdp: offer.sdp!,
      );
    }
  }

  Future<void> _handleOffer(String peerId, String sdp, String signalId) async {
    // If we already have an open DataChannel to this peer, ignore duplicate offers
    if (_dataChannels[peerId]?.state ==
        RTCDataChannelState.RTCDataChannelOpen) {
      final signaling = _signalingAdapter;
      if (signaling != null) {
        await signaling.deleteSignal(signalId);
      }
      return;
    }

    // Glare resolution: both nodes simultaneously initiated offers (W3C Polite Peer pattern)
    final existingPc = _peerConnections[peerId];
    if (existingPc != null) {
      final isPolite = (_localNodeId ?? '').compareTo(peerId) < 0;
      if (!isPolite) {
        // Impolite peer maintains its offer; drops colliding offer and lets remote polite peer rollback and answer
        final signaling = _signalingAdapter;
        if (signaling != null) {
          await signaling.deleteSignal(signalId);
        }
        return;
      } else {
        // Polite peer rolls back in-flight local offer to accept remote offer
        bool rollbackSucceeded = false;
        try {
          await existingPc
              .setLocalDescription(RTCSessionDescription('', 'rollback'));
          rollbackSucceeded = true;
        } catch (_) {
          rollbackSucceeded = false;
        }
        if (!rollbackSucceeded) {
          // If rollback fails or platform channels throw, prune and immediately initialize a clean RTCPeerConnection
          prunePeer(peerId);
          final cleanPc =
              await _createPeerConnectionWithBlobChannel(peerId);
          _peerConnections[peerId] = cleanPc;
        }
      }
    }

    final pc = _peerConnections[peerId] ??
        await _createPeerConnectionWithBlobChannel(peerId);
    _peerConnections[peerId] = pc;

    pc.onDataChannel = (channel) {
      if (channel.label == 'dn5e_mesh') {
        _registerDataChannel(peerId, channel);
      } else {
        channel.close();
      }
    };

    _setupPeerConnectionCallbacks(peerId, pc);

    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);

    final signaling = _signalingAdapter;
    if (signaling != null && answer.sdp != null) {
      await signaling.sendAnswer(
        toNodeId: peerId,
        sdp: answer.sdp!,
      );
      // Consume and delete the offer document
      await signaling.deleteSignal(signalId);
    }
  }

  Future<void> _handleAnswer(String peerId, String sdp, String signalId) async {
    final pc = _peerConnections[peerId];
    if (pc != null) {
      try {
        await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC setRemoteDescription failed');
      }
      final signaling = _signalingAdapter;
      if (signaling != null) {
        // Consume and delete the answer document
        await signaling.deleteSignal(signalId);
      }
    }
  }

  Future<void> _handleCandidate(
    String peerId,
    Map<String, dynamic> candidateMap,
    String signalId,
  ) async {
    final pc = _peerConnections[peerId];
    if (pc != null) {
      try {
        final candidate = RTCIceCandidate(
          candidateMap['candidate'] as String?,
          candidateMap['sdpMid'] as String?,
          candidateMap['sdpMLineIndex'] as int?,
        );
        await pc.addCandidate(candidate);
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC addCandidate failed');
      }
      final signaling = _signalingAdapter;
      if (signaling != null) {
        await signaling.deleteSignal(signalId);
      }
    }
  }

  void _setupPeerConnectionCallbacks(String peerId, RTCPeerConnection pc) {
    pc.onIceCandidate = (candidate) {
      final signaling = _signalingAdapter;
      if (signaling != null && candidate.candidate != null) {
        signaling.sendIceCandidate(
          toNodeId: peerId,
          candidate: candidate.toMap() as Map<String, Object?>,
        );
      }
    };

    pc.onIceConnectionState = (state) {
      if (!identical(_peerConnections[peerId], pc)) return;
      if (state == RTCIceConnectionState.RTCIceConnectionStateCompleted ||
          (state == RTCIceConnectionState.RTCIceConnectionStateConnected &&
              _dataChannels[peerId]?.state ==
                  RTCDataChannelState.RTCDataChannelOpen)) {
        // Clean up lingering signaling documents for this peer once P2P data transport is verified open
        _signalingAdapter?.cleanUpPeerSignaling(peerId);
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        prunePeer(peerId);
      }
    };
  }

  void _registerDataChannel(String peerId, RTCDataChannel dc) {
    _dataChannels[peerId] = dc;
    _peerLastActiveTimestamps[peerId] = DateTime.now().millisecondsSinceEpoch;

    dc.onMessage = (RTCDataChannelMessage message) {
      _peerLastActiveTimestamps[peerId] = DateTime.now().millisecondsSinceEpoch;

      if (message.isBinary) return;

      final text = message.text;
      if (text.startsWith('{"_protocol":"heartbeat_ping"')) {
        // Respond with heartbeat pong
        final pong = jsonEncode({
          '_protocol': 'heartbeat_pong',
          'from': _localNodeId,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        });
        try {
          dc.send(RTCDataChannelMessage(pong));
        } catch (e, st) {
          LoggingService().logNonFatal(e, st,
              reason: 'WebRTC send heartbeat pong failed');
        }
        return;
      } else if (text.startsWith('{"_protocol":"heartbeat_pong"')) {
        return;
      }

      // Application/CRDT payload dispatched via microtask to prevent re-entrant mutex deadlock
      scheduleMicrotask(() {
        if (!_incomingPayloadsController.isClosed) {
          _incomingPayloadsController.add(text);
        }
      });
    };

    dc.onDataChannelState = (state) {
      if (!identical(_dataChannels[peerId], dc)) return;
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        _peerLastActiveTimestamps[peerId] =
            DateTime.now().millisecondsSinceEpoch;
        if (!_peersChangedController.isClosed) {
          _peersChangedController.add(connectedPeers);
        }
        // P2P DataChannel is open! Ephemeral cleanup guarantee for this peer
        _signalingAdapter?.cleanUpPeerSignaling(peerId);
      } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
        prunePeer(peerId);
      }
    };
  }

  /// Injects or updates a peer's heartbeat (useful for simulation/testing).
  void recordPeerActivity(String peerId, {int? timestamp}) {
    _peerLastActiveTimestamps[peerId] =
        timestamp ?? DateTime.now().millisecondsSinceEpoch;
  }

  /// Manually registers an active channel (for mocking/testing).
  void registerMockDataChannel(String peerId, RTCDataChannel dc) {
    _registerDataChannel(peerId, dc);
  }

  /// Manually registers an active blob channel (for mocking/testing).
  void registerMockBlobDataChannel(String peerId, RTCDataChannel dc) {
    _registerBlobDataChannel(peerId, dc);
  }

  Future<RTCPeerConnection> _createPeerConnectionWithBlobChannel(
      String peerId) async {
    final pc = await _connectionFactory.createConnection(_rtcConfiguration);
    final blobInit = RTCDataChannelInit()
      ..ordered = true
      ..negotiated = true
      ..id = kBlobChannelId
      ..binaryType = 'binary';
    final blobDc = await pc.createDataChannel(kBlobChannelLabel, blobInit);
    _registerBlobDataChannel(peerId, blobDc);
    pc.onDataChannel = (channel) {
      if (channel.label == 'dn5e_mesh') {
        _registerDataChannel(peerId, channel);
      } else {
        channel.close();
      }
    };
    return pc;
  }

  void _registerBlobDataChannel(String peerId, RTCDataChannel dc) {
    _blobDataChannels[peerId] = dc;

    dc.onMessage = (RTCDataChannelMessage message) {
      if (message.isBinary) {
        if (!_blobMessagesController.isClosed) {
          _blobMessagesController.add(
            BlobChannelMessage.bytes(peerId, message.binary),
          );
        }
      } else {
        final text = message.text;
        if (text.length <= kBlobMaxControlChars) {
          if (!_blobMessagesController.isClosed) {
            _blobMessagesController.add(
              BlobChannelMessage.text(peerId, text),
            );
          }
        }
      }
    };

    dc.onDataChannelState = (state) {
      if (!identical(_blobDataChannels[peerId], dc)) return;
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        if (!_blobPeersChangedController.isClosed) {
          _blobPeersChangedController.add(openBlobPeers);
        }
      } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
        _blobDataChannels.remove(peerId);
        _blobSendChains.remove(peerId);
        if (!_blobPeersChangedController.isClosed) {
          _blobPeersChangedController.add(openBlobPeers);
        }
      }
    };
  }

  /// Prunes an inactive or closed peer connection from the mesh.
  void prunePeer(String peerId) {
    _dataChannels.remove(peerId)?.close();
    final blobDc = _blobDataChannels.remove(peerId);
    blobDc?.close();
    _peerConnections.remove(peerId)?.close();
    _peerLastActiveTimestamps.remove(peerId);
    _blobSendChains.remove(peerId);
    if (!_peersChangedController.isClosed) {
      _peersChangedController.add(connectedPeers);
    }
    if (blobDc != null && !_blobPeersChangedController.isClosed) {
      _blobPeersChangedController.add(openBlobPeers);
    }
  }

  @override
  Future<void> sendBlobText(String peerId, String text) async {
    final dc = _blobDataChannels[peerId];
    if (dc == null || dc.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('Blob channel for peer $peerId is not open');
    }
    await dc.send(RTCDataChannelMessage(text));
  }

  @override
  Future<void> sendBlobFrame(String peerId, Uint8List frame) {
    if (frame.length > kBlobFrameHeaderBytes + kBlobChunkBytes) {
      throw ArgumentError(
        'Frame length (${frame.length}) exceeds maximum chunk frame size (${kBlobFrameHeaderBytes + kBlobChunkBytes})',
      );
    }

    final dc = _blobDataChannels[peerId];
    if (dc == null || dc.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('Blob channel for peer $peerId is not open');
    }

    final prev = _blobSendChains[peerId] ?? Future.value();
    final current = prev.then((_) => _doSendBlobFrame(peerId, dc, frame));
    _blobSendChains[peerId] = current.catchError((_) {});
    return current;
  }

  Future<void> _doSendBlobFrame(
    String peerId,
    RTCDataChannel dc,
    Uint8List frame,
  ) async {
    if (dc.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('Blob channel for peer $peerId is not open');
    }

    while ((dc.bufferedAmount ?? 0) > kBlobHighWaterBytes) {
      dc.bufferedAmountLowThreshold = kBlobLowWaterBytes;
      final completer = Completer<void>();

      dc.onBufferedAmountLow = (_) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      };

      final oldStateCallback = dc.onDataChannelState;
      dc.onDataChannelState = (state) {
        oldStateCallback?.call(state);
        if (state == RTCDataChannelState.RTCDataChannelClosed) {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError('Channel closed while waiting on bufferedAmount'),
            );
          }
        }
      };

      try {
        await completer.future;
      } finally {
        dc.onBufferedAmountLow = null;
        dc.onDataChannelState = oldStateCallback;
      }

      if (dc.state != RTCDataChannelState.RTCDataChannelOpen) {
        throw StateError('Blob channel for peer $peerId closed while waiting');
      }
    }

    if (dc.state != RTCDataChannelState.RTCDataChannelOpen) {
      throw StateError('Blob channel for peer $peerId is not open');
    }

    await dc.send(RTCDataChannelMessage.fromBinary(frame));
  }

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    if (_dataChannels.isEmpty) {
      throw StateError('No active WebRTC data channels available.');
    }

    final errors = <dynamic>[];
    for (final dc in _dataChannels.values) {
      try {
        dc.send(RTCDataChannelMessage(jsonPayload));
      } catch (e) {
        errors.add(e);
      }
    }

    if (errors.length == _dataChannels.length) {
      throw StateError(
          'Failed to broadcast payload to any WebRTC peer: $errors');
    }
  }

  @override
  Stream<String> watchIncomingPayloads() => _incomingPayloadsController.stream;

  @override
  Future<void> disconnect() async {
    _isDisposed = true;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;

    final blobChannels = List<RTCDataChannel>.from(_blobDataChannels.values);
    _blobDataChannels.clear();
    _blobSendChains.clear();
    for (final dc in blobChannels) {
      try {
        dc.close();
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC blob data channel close failed');
      }
    }
    if (!_blobPeersChangedController.isClosed) {
      _blobPeersChangedController.add(openBlobPeers);
    }

    await _signalingSubscription?.cancel();
    _signalingSubscription = null;

    final channels = List<RTCDataChannel>.from(_dataChannels.values);
    _dataChannels.clear();
    for (final dc in channels) {
      try {
        dc.close();
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC data channel close failed');
      }
    }

    final pcs = List<RTCPeerConnection>.from(_peerConnections.values);
    _peerConnections.clear();
    for (final pc in pcs) {
      try {
        pc.close();
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC peer connection close failed');
      }
    }
    _peerLastActiveTimestamps.clear();

    await _signalingAdapter?.cleanUpSignalingSession();
    await _incomingPayloadsController.close();
    await _peersChangedController.close();
  }
}
