import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:meta/meta.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import '../ports/mesh_transport_port.dart';
import '../../infrastructure/services/logging_service.dart';
import '../../domain/utils/crypto_utils.dart';
import 'transport_timings.dart';

export 'package:vtt_engine_core/ports/transport_state.dart';
export '../ports/mesh_transport_port.dart';
export 'transport_timings.dart';

/// Application service orchestrating transport delivery across:
/// 1. Tier 1: Local Wi-Fi / LAN (Zero Cost)
/// 2. Tier 2 + 3: WebRTC P2P DataChannel mesh (always kept running while the
///    room is open) paired with the Firestore relay (always listening so rooms
///    never split, and writing only while a known peer has no open data channel
///    for at least [TransportTimings.unreachableGrace] or when WebRTC failed
///    to start).
/// 3. Tier 4: Offline (when neither adapter could start).
class CascadingTransportRouter implements IP2pTransportPort {
  final IP2pTransportPort localWifiAdapter;
  final MeshTransportPort webRtcAdapter;
  final IP2pTransportPort firebaseFallbackAdapter;
  final TransportTimings timings;
  final int Function() nowMs;
  final Duration stepUpProbeInterval;
  final Map<String, int> Function()? peerTimestampProvider;
  final void Function(String peerId)? onPeerPruned;
  final String Function(String payload) payloadHasher;

  static const int maxProcessedPayloadHashes = 500;
  final LinkedHashMap<String, bool> _processedPayloadHashes =
      LinkedHashMap<String, bool>();

  TransportState _currentState = TransportState.connecting;
  IP2pTransportPort? _activeAdapter;
  String? _roomCode;
  String? _localNodeId;

  bool _localWifiActive = false;
  bool _webRtcStarted = false;
  bool _relayStarted = false;
  bool _relayWritingOn = false;

  StreamController<String> _payloadController =
      StreamController<String>.broadcast(sync: false);
  StreamController<TransportState> _stateController =
      StreamController<TransportState>.broadcast(sync: false);

  StreamSubscription<String>? _localWifiSubscription;
  StreamSubscription<String>? _webRtcSubscription;
  StreamSubscription<String>? _relaySubscription;
  StreamSubscription<Set<String>>? _peersChangedSubscription;

  Timer? _evaluationTimer;
  Timer? _relayHeartbeatTimer;
  Timer? _stepUpProbeTimer;
  bool _isProbing = false;

  /// Peers heard within [TransportTimings.knownPeerWindow] (peerId -> lastHeardMs).
  final Map<String, int> _knownPeerLastHeard = {};

  /// Timestamp when a known peer entered the "no open data channel" state.
  final Map<String, int> _peerWithoutChannelSince = {};

  /// Reconnect backoff schedule index per peer without an open channel.
  final Map<String, int> _peerRetryIndex = {};

  /// Next scheduled reconnect attempt timestamp (epoch ms) per peer.
  final Map<String, int> _peerNextRetryAtMs = {};

  /// Currently reachable peers (open WebRTC channels + unreachable peers while
  /// relay writing is on). Read by RoomSyncOrchestrator Trigger C.
  final Map<String, int> _peerLastSeen = {};

  CascadingTransportRouter({
    required this.localWifiAdapter,
    required this.webRtcAdapter,
    required this.firebaseFallbackAdapter,
    required this.timings,
    required this.nowMs,
    this.stepUpProbeInterval = const Duration(seconds: 30),
    this.peerTimestampProvider,
    this.onPeerPruned,
    this.payloadHasher = CryptoUtils.sha256Hex,
  });

  @override
  Duration get heartbeatTtl => timings.relayHeartbeatInterval;

  @override
  TransportState get currentState => _currentState;

  Stream<TransportState> get onStateChanged => _stateController.stream;

  @override
  Map<String, int> get peerLastSeen => Map.unmodifiable(_peerLastSeen);

  IP2pTransportPort? get activeAdapter => _activeAdapter;
  String? get roomCode => _roomCode;
  String? get localNodeId => _localNodeId;

  @visibleForTesting
  bool get isRelayWritingOn => _relayWritingOn;

  /// Tracked payload hashes for deduplication (exposed for testing).
  @visibleForTesting
  Set<String> get processedPayloadHashes =>
      Set.unmodifiable(_processedPayloadHashes.keys);

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    final cleanCode = roomCode.trim().toUpperCase();
    if (_roomCode == cleanCode &&
        _currentState != TransportState.offline &&
        _currentState != TransportState.connecting) {
      return;
    }

    await _teardownActiveSession();

    if (_payloadController.isClosed) {
      _payloadController = StreamController<String>.broadcast(sync: false);
    }
    if (_stateController.isClosed) {
      _stateController =
          StreamController<TransportState>.broadcast(sync: false);
    }

    _roomCode = cleanCode;
    _localNodeId = localNodeId;
    _knownPeerLastHeard.clear();
    _peerWithoutChannelSince.clear();
    _peerRetryIndex.clear();
    _peerNextRetryAtMs.clear();
    _peerLastSeen.clear();
    _processedPayloadHashes.clear();
    _localWifiActive = false;
    _webRtcStarted = false;
    _relayStarted = false;
    _relayWritingOn = false;
    _changeState(TransportState.connecting);

    // Tier 1: Local Wi-Fi (Zero Cost)
    try {
      await localWifiAdapter.prepareSession();
      await localWifiAdapter.initializeRoom(cleanCode, localNodeId);
      _localWifiActive = true;
      _activeAdapter = localWifiAdapter;
      _localWifiSubscription =
          localWifiAdapter.watchIncomingPayloads().listen(_handleIncomingPayload);
      _changeState(TransportState.localWifi);
      _startEvaluationTimer();
      return;
    } catch (e, st) {
      LoggingService().logNonFatal(e, st,
          reason: 'Tier 1 Local Wi-Fi activation failed');
    }

    // Tier 2 + 3: Start BOTH WebRTC mesh and Firestore relay.
    // WebRTC stays running while the room is open; relay always listens.
    try {
      await webRtcAdapter.prepareSession();
      await webRtcAdapter.initializeRoom(cleanCode, localNodeId);
      _webRtcStarted = true;
      _webRtcSubscription =
          webRtcAdapter.watchIncomingPayloads().listen(_handleIncomingPayload);
      _peersChangedSubscription = webRtcAdapter.onPeersChanged.listen((_) {
        _evaluateState();
      });
    } catch (e, st) {
      LoggingService().logNonFatal(e, st,
          reason: 'Tier 2 WebRTC Mesh activation failed');
    }

    try {
      await firebaseFallbackAdapter.prepareSession();
      await firebaseFallbackAdapter.initializeRoom(cleanCode, localNodeId);
      _relayStarted = true;
      _relaySubscription = firebaseFallbackAdapter
          .watchIncomingPayloads()
          .listen(_handleIncomingPayload);
    } catch (e, st) {
      LoggingService().logNonFatal(e, st,
          reason: 'Tier 3 Firebase Cloud Relay activation failed');
    }

    if (!_webRtcStarted && !_relayStarted) {
      _activeAdapter = null;
      _changeState(TransportState.offline);
      return;
    }

    if (_webRtcStarted) {
      _activeAdapter = webRtcAdapter;
      _changeState(TransportState.webRtc);
    } else {
      _activeAdapter = firebaseFallbackAdapter;
      _setRelayWriting(true);
      _changeState(TransportState.fallbackRelay);
    }

    _evaluateState();
    _startEvaluationTimer();
    _startLocalWifiStepUpMonitor();
  }

  Future<void> _teardownActiveSession() async {
    _evaluationTimer?.cancel();
    _evaluationTimer = null;
    _relayHeartbeatTimer?.cancel();
    _relayHeartbeatTimer = null;
    _stepUpProbeTimer?.cancel();
    _stepUpProbeTimer = null;

    await _localWifiSubscription?.cancel();
    _localWifiSubscription = null;
    await _webRtcSubscription?.cancel();
    _webRtcSubscription = null;
    await _relaySubscription?.cancel();
    _relaySubscription = null;
    await _peersChangedSubscription?.cancel();
    _peersChangedSubscription = null;

    if (_localWifiActive) {
      await localWifiAdapter.disconnect();
    }
    if (_webRtcStarted) {
      await webRtcAdapter.disconnect();
    }
    if (_relayStarted) {
      await firebaseFallbackAdapter.disconnect();
    }

    _activeAdapter = null;
    _localWifiActive = false;
    _webRtcStarted = false;
    _relayStarted = false;
    _relayWritingOn = false;
  }

  void _handleIncomingPayload(String payload) {
    final payloadHash = payloadHasher(payload);
    if (_processedPayloadHashes.containsKey(payloadHash)) {
      _processedPayloadHashes.remove(payloadHash);
      _processedPayloadHashes[payloadHash] = true;
      return;
    }
    _processedPayloadHashes[payloadHash] = true;
    if (_processedPayloadHashes.length > maxProcessedPayloadHashes) {
      _processedPayloadHashes.remove(_processedPayloadHashes.keys.first);
    }

    final now = nowMs();
    try {
      if (payload.startsWith('{')) {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          final sender = decoded['from'] ?? decoded['senderId'];
          if (sender is String && sender.isNotEmpty && sender != _localNodeId) {
            _recordHeard(sender, now);
          }
          if (decoded['_protocol'] == 'relay_heartbeat' ||
              decoded['_protocol'] == 'heartbeat_ping' ||
              decoded['_protocol'] == 'heartbeat_pong') {
            _evaluateState(now);
            return;
          }
        }
      }
    } catch (e, st) {
      LoggingService().logNonFatal(e, st,
          reason: 'Failed to inspect incoming transport payload protocol');
    }

    if (!_localWifiActive && (_webRtcStarted || _relayStarted)) {
      _evaluateState(now);
    }

    if (!_payloadController.isClosed) {
      _payloadController.add(payload);
    }
  }

  void _recordHeard(String peerId, int timestampMs) {
    if (peerId == _localNodeId) return;
    final existing = _knownPeerLastHeard[peerId] ?? 0;
    if (timestampMs > existing) {
      _knownPeerLastHeard[peerId] = timestampMs;
    }
    if (_localWifiActive) {
      final existingSeen = _peerLastSeen[peerId] ?? 0;
      if (timestampMs > existingSeen) {
        _peerLastSeen[peerId] = timestampMs;
      }
    }
  }

  /// Manually records a heartbeat from a peer node (or updates timestamp).
  void recordPeerHeartbeat(String peerId, {int? timestamp}) {
    final ts = timestamp ?? nowMs();
    _recordHeard(peerId, ts);
    if (!_localWifiActive && (_webRtcStarted || _relayStarted)) {
      _evaluateState(ts);
    }
  }

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    if (_currentState == TransportState.offline ||
        _currentState == TransportState.connecting) {
      return;
    }

    if (_localWifiActive) {
      try {
        await localWifiAdapter.broadcastPayload(jsonPayload);
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'Local Wi-Fi broadcast failed');
      }
      return;
    }

    if (_webRtcStarted && webRtcAdapter.openPeers.isNotEmpty) {
      try {
        await webRtcAdapter.broadcastPayload(jsonPayload);
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'WebRTC broadcast failed on open channel');
      }
    }

    if (_relayWritingOn && _relayStarted) {
      try {
        await firebaseFallbackAdapter.broadcastPayload(jsonPayload);
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'Firebase relay broadcast failed');
      }
    }
  }

  void _startEvaluationTimer() {
    _evaluationTimer?.cancel();
    _evaluationTimer = Timer.periodic(timings.evaluationInterval, (_) {
      _evaluateState();
    });
  }

  /// Evaluates peer liveness, unreachable grace, relay writing state, and
  /// reconnect backoff schedule at [currentTime] (or `nowMs()`).
  Future<void> checkHeartbeats([DateTime? currentTime]) async {
    final now = currentTime?.millisecondsSinceEpoch ?? nowMs();
    _evaluateState(now);
  }

  void _evaluateState([int? explicitNowMs]) {
    if (_currentState == TransportState.offline ||
        _currentState == TransportState.connecting) {
      return;
    }

    final now = explicitNowMs ?? nowMs();
    final windowMs = timings.knownPeerWindow.inMilliseconds;
    final graceMs = timings.unreachableGrace.inMilliseconds;

    if (peerTimestampProvider != null) {
      final externalTimestamps = peerTimestampProvider!();
      for (final entry in externalTimestamps.entries) {
        _recordHeard(entry.key, entry.value);
      }
    }

    if (_localWifiActive) {
      for (final entry in localWifiAdapter.peerLastSeen.entries) {
        _recordHeard(entry.key, entry.value);
      }
      final expired = <String>[];
      for (final entry in _peerLastSeen.entries) {
        if (now - entry.value >= windowMs) {
          expired.add(entry.key);
        }
      }
      for (final id in expired) {
        _peerLastSeen.remove(id);
        _knownPeerLastHeard.remove(id);
        onPeerPruned?.call(id);
      }
      return;
    }

    final openPeers = _webRtcStarted ? webRtcAdapter.openPeers : const <String>{};

    if (_webRtcStarted) {
      for (final entry in webRtcAdapter.peerLastHeard.entries) {
        _recordHeard(entry.key, entry.value);
      }
      for (final peerId in openPeers) {
        _recordHeard(peerId, now);
      }
    }

    // Forget peers not heard within knownPeerWindow and without an open channel
    final forgotten = <String>[];
    for (final entry in _knownPeerLastHeard.entries) {
      if (!openPeers.contains(entry.key) && now - entry.value >= windowMs) {
        forgotten.add(entry.key);
      }
    }
    for (final peerId in forgotten) {
      _knownPeerLastHeard.remove(peerId);
      _peerWithoutChannelSince.remove(peerId);
      _peerRetryIndex.remove(peerId);
      _peerNextRetryAtMs.remove(peerId);
      _peerLastSeen.remove(peerId);
      onPeerPruned?.call(peerId);
    }

    // Classify known peers into open vs without-channel / unreachable
    final unreachablePeers = <String>{};
    for (final peerId in _knownPeerLastHeard.keys) {
      if (openPeers.contains(peerId)) {
        _peerWithoutChannelSince.remove(peerId);
        _peerRetryIndex.remove(peerId);
        _peerNextRetryAtMs.remove(peerId);
      } else {
        final withoutSince =
            _peerWithoutChannelSince.putIfAbsent(peerId, () => now);
        if (now - withoutSince >= graceMs) {
          unreachablePeers.add(peerId);
        }
      }
    }

    // Relay writing is on iff WebRTC couldn't start OR at least one known peer is unreachable
    final shouldWriteRelay = !_webRtcStarted || unreachablePeers.isNotEmpty;
    _setRelayWriting(shouldWriteRelay);

    // State reflects relay writing vs WebRTC
    if (shouldWriteRelay && _relayStarted) {
      _activeAdapter = _webRtcStarted ? webRtcAdapter : firebaseFallbackAdapter;
      _changeState(TransportState.fallbackRelay);
    } else if (_webRtcStarted) {
      _activeAdapter = webRtcAdapter;
      _changeState(TransportState.webRtc);
    } else if (_relayStarted) {
      _activeAdapter = firebaseFallbackAdapter;
      _changeState(TransportState.fallbackRelay);
    }

    // peerLastSeen = peers reachable now (open channels + unreachable while relay writing is on)
    final reachableNow = <String>{
      ...openPeers,
      if (_relayWritingOn && _relayStarted) ...unreachablePeers,
    };
    _peerLastSeen.removeWhere((peerId, _) => !reachableNow.contains(peerId));
    for (final peerId in reachableNow) {
      _peerLastSeen[peerId] = _knownPeerLastHeard[peerId] ?? now;
    }

    // Backoff reconnects for known peers without an open channel (lower node id only)
    if (_webRtcStarted && _localNodeId != null) {
      final localId = _localNodeId!;
      for (final peerId in _knownPeerLastHeard.keys) {
        if (openPeers.contains(peerId)) continue;
        if (localId.compareTo(peerId) >= 0) continue;

        final schedule = timings.reconnectBackoffSchedule;
        final withoutSince = _peerWithoutChannelSince[peerId] ?? now;
        if (!_peerNextRetryAtMs.containsKey(peerId)) {
          _peerRetryIndex[peerId] = 0;
          final firstDelay = schedule.isNotEmpty
              ? schedule[0]
              : timings.reconnectSteadyInterval;
          _peerNextRetryAtMs[peerId] =
              withoutSince + firstDelay.inMilliseconds;
        }

        if (now >= _peerNextRetryAtMs[peerId]!) {
          unawaited(_triggerReconnect(peerId));
          final nextIndex = (_peerRetryIndex[peerId] ?? 0) + 1;
          final nextDelay = nextIndex < schedule.length
              ? schedule[nextIndex]
              : timings.reconnectSteadyInterval;
          _peerRetryIndex[peerId] = nextIndex;
          _peerNextRetryAtMs[peerId] = now + nextDelay.inMilliseconds;
        }
      }
    }
  }

  Future<void> _triggerReconnect(String peerId) async {
    try {
      await webRtcAdapter.connectToPeer(peerId);
    } catch (e, st) {
      LoggingService().logNonFatal(e, st,
          reason: 'WebRTC reconnect attempt to $peerId failed');
    }
  }

  void _setRelayWriting(bool on) {
    if (_relayWritingOn == on) return;
    _relayWritingOn = on;
    if (on && _webRtcStarted) {
      unawaited(webRtcAdapter.disconnect());
    }
    if (on && _relayStarted) {
      _startRelayHeartbeats();
    } else {
      _relayHeartbeatTimer?.cancel();
      _relayHeartbeatTimer = null;
    }
  }

  void _startRelayHeartbeats() {
    _relayHeartbeatTimer?.cancel();
    _relayHeartbeatTimer = Timer.periodic(timings.relayHeartbeatInterval, (_) {
      if (!_relayWritingOn || !_relayStarted || _localNodeId == null) {
        return;
      }
      try {
        final ping = jsonEncode({
          '_protocol': 'relay_heartbeat',
          'from': _localNodeId,
          'timestamp': nowMs(),
        });
        unawaited(firebaseFallbackAdapter.broadcastPayload(ping));
      } catch (e, st) {
        LoggingService().logNonFatal(e, st,
            reason: 'Failed to broadcast relay heartbeat ping');
      }
    });
  }

  void _startLocalWifiStepUpMonitor() {
    _stepUpProbeTimer?.cancel();
    if (_localWifiActive || _currentState == TransportState.offline) {
      _stepUpProbeTimer = null;
      return;
    }
    _stepUpProbeTimer = Timer.periodic(stepUpProbeInterval, (_) async {
      await _attemptLocalWifiStepUp();
    });
  }

  @override
  Future<void> prepareSession() async {
    await _activeAdapter?.prepareSession();
  }

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async {
    return _currentState != TransportState.offline &&
        _currentState != TransportState.connecting;
  }

  /// Triggers a non-disruptive probe of Tier 1 Local Wi-Fi.
  @visibleForTesting
  Future<void> probeHigherTiers({bool force = true}) =>
      _attemptLocalWifiStepUp();

  Future<void> _attemptLocalWifiStepUp() async {
    if (_isProbing || _roomCode == null || _localNodeId == null) return;
    if (_localWifiActive || _currentState == TransportState.offline) {
      return;
    }

    _isProbing = true;
    try {
      final wifiViable =
          await localWifiAdapter.probeViability(_roomCode!, _localNodeId!);
      if (wifiViable) {
        await localWifiAdapter.prepareSession();
        await localWifiAdapter.initializeRoom(_roomCode!, _localNodeId!);
        await _teardownTier2And3ForLocalWifi();
        _localWifiActive = true;
        _activeAdapter = localWifiAdapter;
        _localWifiSubscription = localWifiAdapter
            .watchIncomingPayloads()
            .listen(_handleIncomingPayload);
        _changeState(TransportState.localWifi);
      }
    } catch (e, st) {
      LoggingService().logNonFatal(e, st,
          reason: 'Tier 1 Local Wi-Fi step-up probe failed');
    } finally {
      _isProbing = false;
    }
  }

  Future<void> _teardownTier2And3ForLocalWifi() async {
    _relayHeartbeatTimer?.cancel();
    _relayHeartbeatTimer = null;
    _stepUpProbeTimer?.cancel();
    _stepUpProbeTimer = null;
    await _webRtcSubscription?.cancel();
    _webRtcSubscription = null;
    await _relaySubscription?.cancel();
    _relaySubscription = null;
    await _peersChangedSubscription?.cancel();
    _peersChangedSubscription = null;
    if (_webRtcStarted) {
      await webRtcAdapter.disconnect();
      _webRtcStarted = false;
    }
    if (_relayStarted) {
      await firebaseFallbackAdapter.disconnect();
      _relayStarted = false;
    }
    _relayWritingOn = false;
  }

  void _changeState(TransportState newState) {
    if (_currentState != newState) {
      _currentState = newState;
      if (!_stateController.isClosed) {
        _stateController.add(newState);
      }
    }
  }

  @override
  Stream<String> watchIncomingPayloads() => _payloadController.stream;

  @override
  Future<void> disconnect() async {
    _evaluationTimer?.cancel();
    _evaluationTimer = null;
    _relayHeartbeatTimer?.cancel();
    _relayHeartbeatTimer = null;
    _stepUpProbeTimer?.cancel();
    _stepUpProbeTimer = null;

    await _localWifiSubscription?.cancel();
    _localWifiSubscription = null;
    await _webRtcSubscription?.cancel();
    _webRtcSubscription = null;
    await _relaySubscription?.cancel();
    _relaySubscription = null;
    await _peersChangedSubscription?.cancel();
    _peersChangedSubscription = null;

    await localWifiAdapter.disconnect();
    await webRtcAdapter.disconnect();
    await firebaseFallbackAdapter.disconnect();

    _activeAdapter = null;
    _localWifiActive = false;
    _webRtcStarted = false;
    _relayStarted = false;
    _relayWritingOn = false;
    _knownPeerLastHeard.clear();
    _peerWithoutChannelSince.clear();
    _peerRetryIndex.clear();
    _peerNextRetryAtMs.clear();
    _peerLastSeen.clear();
    _processedPayloadHashes.clear();
    _changeState(TransportState.offline);

    if (!_payloadController.isClosed) {
      await _payloadController.close();
    }
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }
}
