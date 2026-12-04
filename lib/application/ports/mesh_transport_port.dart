import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';

/// App-level P2P mesh transport port extending [IP2pTransportPort] with
/// peer channel visibility and targeted reconnect support.
abstract class MeshTransportPort implements IP2pTransportPort {
  /// Peer node IDs that currently have an open data channel.
  Set<String> get openPeers;

  /// Map of peer node ID to the last heard epoch timestamp in milliseconds,
  /// updated from both handshake signals and data-channel messages.
  Map<String, int> get peerLastHeard;

  /// Emits the current [openPeers] set whenever a peer channel opens or closes.
  Stream<Set<String>> get onPeersChanged;

  /// Initiates a peer connection attempt to [peerId] if one is not already
  /// open or being established.
  Future<void> connectToPeer(String peerId);
}
