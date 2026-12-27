import 'dart:async';
import 'dart:convert';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/firebase_fallback_adapter.dart';

class RelayWriteRecord {
  final String nodeId;
  final String path;
  final String payload;
  final bool isHeartbeat;

  const RelayWriteRecord({
    required this.nodeId,
    required this.path,
    required this.payload,
    required this.isHeartbeat,
  });
}

/// In-memory relay hub wiring real [FirebaseFallbackAdapter] instances together
/// via their `onWriteMessage` write hook and `emitIncomingPayload` without
/// requiring a live Firestore backend.
class InMemoryRelayHub {
  final Map<String, FirebaseFallbackAdapter> _adaptersByNode = {};
  final List<RelayWriteRecord> writes = [];

  FirebaseFallbackAdapter createAdapter(String nodeId) {
    late final FirebaseFallbackAdapter adapter;
    adapter = FirebaseFallbackAdapter(
      nowMs: () => DateTime.now().millisecondsSinceEpoch,
      onWriteMessage: (path, data) async {
        final payload = data['payload'] as String? ?? '';
        final senderId = data['senderId']?.toString() ?? nodeId;
        final messageId = data['id']?.toString();
        var isHeartbeat = false;
        try {
          final decoded = jsonDecode(payload);
          if (decoded is Map && decoded['_protocol'] == 'relay_heartbeat') {
            isHeartbeat = true;
          }
        } catch (_) {}
        writes.add(RelayWriteRecord(
          nodeId: senderId,
          path: path,
          payload: payload,
          isHeartbeat: isHeartbeat,
        ));
        for (final entry in List<MapEntry<String, FirebaseFallbackAdapter>>.from(
            _adaptersByNode.entries)) {
          if (entry.key == senderId) continue;
          Timer.run(() {
            entry.value.emitIncomingPayload(
              payload,
              messageId: messageId,
              senderId: senderId,
            );
          });
        }
      },
    );
    _adaptersByNode[nodeId] = adapter;
    return adapter;
  }

  void unregister(String nodeId) {
    _adaptersByNode.remove(nodeId);
  }

  int totalWrites({String? byNodeId}) => writes
      .where((w) => byNodeId == null || w.nodeId == byNodeId)
      .length;

  int payloadWrites({String? byNodeId}) => writes
      .where((w) =>
          !w.isHeartbeat && (byNodeId == null || w.nodeId == byNodeId))
      .length;

  int heartbeatWrites({String? byNodeId}) => writes
      .where(
          (w) => w.isHeartbeat && (byNodeId == null || w.nodeId == byNodeId))
      .length;
}
