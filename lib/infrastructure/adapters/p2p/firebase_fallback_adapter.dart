import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import '../../services/logging_service.dart';
import 'firestore_transport_limits.dart';
import '../../../domain/utils/crypto_utils.dart';
import '../../../domain/opaque_id.dart';

/// Maximum allowed character length for a relay payload document in Firestore.
/// Matches firestore.rules: request.resource.data.payload.size() < 1000000.
import '../../../application/services/transport_timings.dart'
    show maxRelayPayloadLength;
export '../../../application/services/transport_timings.dart'
    show maxRelayPayloadLength;

/// Exception thrown when an outbound relay payload exceeds [maxRelayPayloadLength].
class RelayPayloadTooLargeException implements Exception {
  final int size;
  final int limit;

  const RelayPayloadTooLargeException({
    required this.size,
    required this.limit,
  });

  @override
  String toString() =>
      'RelayPayloadTooLargeException: payload size $size exceeds relay limit of $limit characters';
}

/// Firebase Firestore-backed relay transport adapter implementing [IP2pTransportPort].
/// Serves as the robust, reliable 3rd-tier fallback when P2P WebRTC mesh traversal
/// (STUN/TURN) fails or peers are partitioned.
class FirebaseFallbackAdapter implements IP2pTransportPort {
  final FirebaseFirestore? _firestore;
  final Future<void> Function(String path, Map<String, dynamic> data)?
      _onWriteMessage;
  final int Function() _nowMs;

  String? _roomCode;
  String? _localNodeId;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  StreamController<String> _incomingPayloadsController =
      StreamController<String>.broadcast(sync: false);

  static const int maxProcessedPayloadHashes = 500;
  static const int maxProcessedMessageIds = maxProcessedPayloadHashes;
  final Set<String> _processedPayloadHashes = <String>{};
  final Map<String, Set<String>> _peerPayloadHashes = <String, Set<String>>{};
  int? _lastQueryThreshold;

  FirebaseFallbackAdapter({
    required this._nowMs,
    this._firestore,
    this._onWriteMessage,
  });

  bool get isFirebaseAvailable =>
      _firestore != null || Firebase.apps.isNotEmpty;

  FirebaseFirestore get _effectiveFirestore =>
      _firestore ?? FirebaseFirestore.instance;

  @override
  TransportState get currentState => _subscription != null
      ? TransportState.fallbackRelay
      : TransportState.offline;

  @override
  Map<String, int> get peerLastSeen => const {};

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  @override
  Future<void> prepareSession() async {}

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async {
    return isFirebaseAvailable;
  }

  /// Set of tracked payload hashes processed to prevent duplicate emission.
  Set<String> get processedPayloadHashes =>
      Set.unmodifiable(_processedPayloadHashes);

  /// Backwards-compatible alias for [processedPayloadHashes].
  @Deprecated('Use processedPayloadHashes instead')
  Set<String> get processedMessageIds => processedPayloadHashes;

  /// Map of payload hashes tracked per peer ID.
  Map<String, Set<String>> get peerPayloadHashes => Map.unmodifiable(
      _peerPayloadHashes.map((k, v) => MapEntry(k, Set.unmodifiable(v))));

  /// The timestamp threshold used in the Firestore query constraint.
  int? get lastQueryThreshold => _lastQueryThreshold;

  /// Prunes the specific [peerId] from tracked payload hashes without
  /// indiscriminately wiping the entire relay session, satisfying the N >= 3 topology mandate.
  void cleanUpPeerRelay(String peerId) {
    final peerHashes = _peerPayloadHashes.remove(peerId);
    if (peerHashes != null) {
      _processedPayloadHashes.removeAll(peerHashes);
    }
  }

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    await _subscription?.cancel();
    _subscription = null;

    _roomCode = roomCode.trim().toUpperCase();
    _localNodeId = localNodeId;

    if (_incomingPayloadsController.isClosed) {
      _incomingPayloadsController =
          StreamController<String>.broadcast(sync: false);
    }

    // 30-second skew tolerance buffer (now - 30000)
    final queryThreshold = _nowMs() - 30000;
    _lastQueryThreshold = queryThreshold;

    if (isFirebaseAvailable) {
      // Rehydrate room stub and reset the 30-day lease on Firestore (H7: preserve campaignName)
      try {
        final docRef = _effectiveFirestore.collection('rooms').doc(_roomCode);
        final snap = await docRef.get();
        final now = DateTime.now();
        final expiresAt = now.add(const Duration(days: 30));
        if (snap.exists && snap.data() != null) {
          await docRef.update({
            'isStateless': true,
            'lastUpdated': now.toIso8601String(),
            'expiresAt': expiresAt.toIso8601String(),
          });
        } else {
          LoggingService().logNonFatal(
            StateError('Room document rooms/$_roomCode does not exist; skipping fallback adapter room refresh'),
            StackTrace.current,
            reason: 'Room document rooms/$_roomCode does not exist; skipping fallback adapter room refresh',
          );
        }
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'Failed to ensure fallback room document');
      }

      final collection = _effectiveFirestore
          .collection('rooms')
          .doc(_roomCode)
          .collection('relay_messages');

      _subscription = buildRelayMessagesQuery(collection, queryThreshold)
          .snapshots()
          .listen((snapshot) {
        for (final change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data();
            if (data != null && data['senderId'] != _localNodeId) {
              final messageId = data['id']?.toString() ?? change.doc.id;
              final senderId = data['senderId']?.toString();
              final payload = data['payload'] as String?;
              if (payload != null && payload.isNotEmpty) {
                _handleRelayMessage(messageId, payload, senderId: senderId);
              }
            }
          }
        }
      });
    }
  }

  bool _handleRelayMessage(String messageId, String payload,
      {String? senderId}) {
    final payloadHash = CryptoUtils.sha256Hex(payload);
    if (_processedPayloadHashes.contains(payloadHash)) {
      return false;
    }
    _processedPayloadHashes.add(payloadHash);
    if (senderId != null && senderId.isNotEmpty) {
      _peerPayloadHashes
          .putIfAbsent(senderId, () => <String>{})
          .add(payloadHash);
    }
    if (_processedPayloadHashes.length > maxProcessedPayloadHashes) {
      final evicted = _processedPayloadHashes.first;
      _processedPayloadHashes.remove(evicted);
      for (final peerHashes in _peerPayloadHashes.values) {
        peerHashes.remove(evicted);
      }
    }
    if (!_incomingPayloadsController.isClosed) {
      _incomingPayloadsController.add(payload);
    }
    return true;
  }

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    if (jsonPayload.length > maxRelayPayloadLength) {
      throw RelayPayloadTooLargeException(
        size: jsonPayload.length,
        limit: maxRelayPayloadLength,
      );
    }

    if (_roomCode == null || _localNodeId == null) {
      throw StateError(
          'FirebaseFallbackAdapter must be initialized before broadcasting.');
    }

    final messageId = newOpaqueId();
    final nowMs = _nowMs();
    final messageData = {
      'id': messageId,
      'senderId': _localNodeId,
      'payload': jsonPayload,
      'timestamp': nowMs,
      'expireAt': Timestamp.fromDate(
        DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true)
            .add(kRelayExpireAtDuration),
      ),
    };

    final path = 'rooms/$_roomCode/relay_messages/$messageId';

    if (_onWriteMessage != null) {
      await _onWriteMessage(path, messageData);
    }

    if (isFirebaseAvailable) {
      await _effectiveFirestore
          .collection('rooms')
          .doc(_roomCode)
          .collection('relay_messages')
          .doc(messageId)
          .set(messageData);
    }
  }

  /// Injects an incoming payload (used in tests or local in-memory fallback).
  void emitIncomingPayload(String payload,
      {String? messageId, String? senderId}) {
    _handleRelayMessage(messageId ?? newOpaqueId(), payload,
        senderId: senderId);
  }

  @override
  Stream<String> watchIncomingPayloads() => _incomingPayloadsController.stream;

  @override
  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    _roomCode = null;
    _localNodeId = null;
    _processedPayloadHashes.clear();
    _peerPayloadHashes.clear();
    if (!_incomingPayloadsController.isClosed) {
      await _incomingPayloadsController.close();
    }
  }
}

/// Builds the bounded Firestore query for the relay_messages listener.
Query<T> buildRelayMessagesQuery<T>(
  CollectionReference<T> collection,
  int minTimestampMs,
) {
  return collection
      .where('timestamp', isGreaterThanOrEqualTo: minTimestampMs)
      .orderBy('timestamp')
      .limitToLast(kFirestoreListenerLimit);
}
