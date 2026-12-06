import 'package:meta/meta.dart';

/// Maximum serialized character length accepted by the Firestore relay adapter.
const int maxRelayPayloadLength = 999999;

/// Named timing constants governing [CascadingTransportRouter] peer tracking,
/// relay fallback activation, relay heartbeats, and WebRTC reconnect backoff.
@immutable
class TransportTimings {
  /// Duration a peer remains known after the last heard signal, data-channel
  /// message, or relay message before being forgotten.
  final Duration knownPeerWindow;

  /// Grace period a known peer may lack an open data channel before being
  /// treated as unreachable and enabling relay writing.
  final Duration unreachableGrace;

  /// Interval between relay heartbeat pings while relay writing is active.
  final Duration relayHeartbeatInterval;

  /// Periodic evaluation tick interval for peer window, grace, and retries.
  final Duration evaluationInterval;

  /// Exponential backoff intervals for WebRTC reconnect attempts to a known
  /// peer without an open channel (2s, 4s, 8s, 16s, 32s in production).
  final List<Duration> reconnectBackoffSchedule;

  /// Steady-state retry interval after [reconnectBackoffSchedule] is exhausted.
  final Duration reconnectSteadyInterval;

  /// Timeout after which an unanswered local WebRTC offer is dropped so the
  /// next reconnect retry creates a fresh connection and sends a new offer.
  final Duration offerTimeout;

  const TransportTimings({
    required this.knownPeerWindow,
    required this.unreachableGrace,
    required this.relayHeartbeatInterval,
    required this.evaluationInterval,
    required this.reconnectBackoffSchedule,
    required this.reconnectSteadyInterval,
    required this.offerTimeout,
  });

  /// Default offer timeout shared by production timings and WebRtcMeshAdapter.
  static const Duration defaultOfferTimeout = Duration(seconds: 15);

  /// Canonical production timing values.
  static const TransportTimings production = TransportTimings(
    knownPeerWindow: Duration(seconds: 45),
    unreachableGrace: Duration(seconds: 20),
    relayHeartbeatInterval: Duration(seconds: 15),
    evaluationInterval: Duration(seconds: 1),
    reconnectBackoffSchedule: [
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 16),
      Duration(seconds: 32),
    ],
    reconnectSteadyInterval: Duration(seconds: 60),
    offerTimeout: Duration(seconds: 60),
  );
}
