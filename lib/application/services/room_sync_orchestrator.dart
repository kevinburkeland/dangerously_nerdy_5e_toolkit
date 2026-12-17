import 'dart:async';
import 'dart:collection';
import 'package:meta/meta.dart';
import 'package:mutex/mutex.dart';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:vtt_engine_core/ports/i_room_sync_payload_port.dart';
import 'cascading_transport_router.dart';
import 'clock_sync_service.dart';
import 'room_connection_telemetry.dart';
import 'room_state_reconciliation_service.dart';
import 'package:vtt_engine_core/models/party_purse.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/models/aggregate_hlc_extractor.dart';
import '../ports/remote_roll_ingestor.dart';
import '../rules/dice/dice_roll_limits.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import '../../infrastructure/services/logging_service.dart';
import 'party_event_filter.dart';

/// Application service orchestrating bidirectional synchronization between
/// the cascading P2P network transport mesh and local IndexedDB/Hive persistence.
///
/// Employs granular mutation tokens and an applied profile hash ring to eliminate echo loops
/// when network payloads are persisted, without holding blocking mutex locks over disk I/O.
class RoomSyncOrchestrator {
  final IP2pTransportPort transportPort;
  final ICampaignRepository campaignRepo;
  final RoomStateReconciliationService reconciliationService;
  final ClockSyncService clockSyncService;
  final IRemoteRollIngestor? diceRoomService;
  final IRoomSyncPayloadPort payloadMapper;
  bool _isHost = false;

  /// Whether the active synchronization session has host authority.
  /// Always `false` when no session is active.
  bool get isHost => _isHost;
  final ReplicaId replicaId;
  String get localNodeId => replicaId.value;

  /// Backwards-compatible alias for [localNodeId].
  @Deprecated('Use replicaId instead')
  String get hostNodeId => localNodeId;
  final Duration telemetryInterval;
  final Duration milestoneInterval;
  final Duration heartbeatTtl;
  final Duration antiEntropyInterval;

  CascadingTransportRouter? get router =>
      transportPort is CascadingTransportRouter
          ? (transportPort as CascadingTransportRouter)
          : null;

  StreamSubscription<String>? _networkSub;
  StreamSubscription<CampaignProfile?>? _localDbSub;
  StreamSubscription<TransportState>? _transportStateSub;
  Timer? _milestoneTimer;
  Timer? _telemetryTimer;
  Timer? _antiEntropyTimer;
  TransportState? _lastTransportState;
  Set<String> _lastSeenPeers = <String>{};

  static const int maxProcessedPayloadHashes = 500;
  final LinkedHashMap<String, bool> _processedPayloadHashes =
      LinkedHashMap<String, bool>();
  final Map<String, int> _lastSeenSequenceByNode = <String, int>{};
  final Set<String> _loggedFutureSkewEventIds = <String>{};
  final int Function() _localTimeProvider;

  final Mutex _syncMutex = Mutex();
  final Set<int> _appliedProfileHashRing = <int>{};
  final List<CampaignProfile> _appliedProfiles = <CampaignProfile>[];
  static const int maxAppliedHashRingSize = 100;
  int _localSequenceNumber = 0;
  int _lastProfileSyncTimestamp = 0;
  CampaignProfile? _lastEmittedProfile;
  CrdtOrSet<String> _trackedRulesSet = const CrdtOrSet<String>.empty();
  StreamController<RoomConnectionTelemetry> _telemetryController =
      StreamController<RoomConnectionTelemetry>.broadcast(sync: false);
  final StreamController<SyncErrorEvent> _deadLetterController =
      StreamController<SyncErrorEvent>.broadcast(sync: true);

  final StatefulHlcClock _clock;

  /// Authoritative StatefulHlcClock instance.
  StatefulHlcClock get clock => _clock;

  /// Reactive stream broadcasting sync errors, dead letters, and schema mismatches.
  Stream<SyncErrorEvent> get deadLetterStream => _deadLetterController.stream;

  static bool _isTransportActive(TransportState state) =>
      state == TransportState.localWifi ||
      state == TransportState.webRtc ||
      state == TransportState.fallbackRelay;

  RoomSyncOrchestrator({
    IP2pTransportPort? transportPort,
    CascadingTransportRouter? router,
    required this.campaignRepo,
    required this.reconciliationService,
    required this.clockSyncService,
    this.diceRoomService,
    required this.payloadMapper,
    int Function()? localTimeProvider,
    required this.replicaId,
    this.telemetryInterval = const Duration(seconds: 2),
    this.milestoneInterval = const Duration(minutes: 5),
    this.antiEntropyInterval = const Duration(seconds: 30),
    Duration? heartbeatTtl,
    required this._clock,
  })  : transportPort = transportPort ?? router!,
        _localTimeProvider =
            localTimeProvider ?? (() => clockSyncService.currentNetworkTimeMs),
        heartbeatTtl = heartbeatTtl ?? (transportPort ?? router)!.heartbeatTtl,
        assert(
          transportPort != null || router != null,
          'Must provide either transportPort or router',
        ) {
    if (_clock.replicaId != replicaId) {
      throw ArgumentError(
        'RoomSyncOrchestrator writer identity mismatch: '
        'replicaId ($replicaId) does not match clock.replicaId (${_clock.replicaId}).',
      );
    }
  }

  /// Tracked payload hashes for deduplication (exposed for testing).
  @visibleForTesting
  Set<String> get processedPayloadHashes =>
      Set.unmodifiable(_processedPayloadHashes.keys);

  bool _isDuplicatePayload(String payloadHash) {
    if (_processedPayloadHashes.containsKey(payloadHash)) {
      _processedPayloadHashes.remove(payloadHash);
      _processedPayloadHashes[payloadHash] = true;
      return true;
    }
    _processedPayloadHashes[payloadHash] = true;
    if (_processedPayloadHashes.length > maxProcessedPayloadHashes) {
      _processedPayloadHashes.remove(_processedPayloadHashes.keys.first);
    }
    return false;
  }

  /// Last processed timestamp for room_sync_full payloads.
  int get lastProfileSyncTimestamp => _lastProfileSyncTimestamp;

  /// Visible for testing and debugging sync lock state.
  bool get isProcessingNetworkPayload => _syncMutex.isLocked;

  /// Returns whether synchronization is actively listening to transport and DB streams.
  bool get isSynchronizing => _networkSub != null && _localDbSub != null;

  /// Current in-memory tracked CRDT set (exposed for inspection and testing).
  @visibleForTesting
  CrdtOrSet<String> get trackedRulesSet => _trackedRulesSet;

  @visibleForTesting
  set trackedRulesSet(CrdtOrSet<String> set) => _trackedRulesSet = set;

  /// Activates bidirectional synchronization and begins telemetry polling.
  void startSynchronization({required bool isHost}) {
    if (isSynchronizing) return;
    _isHost = isHost;
    if (_telemetryController.isClosed) {
      _telemetryController =
          StreamController<RoomConnectionTelemetry>.broadcast(sync: false);
    }
    _networkSub =
        transportPort.watchIncomingPayloads().listen(_handleIncomingPayload);
    _localDbSub =
        campaignRepo.watchActiveProfile().listen(_handleLocalProfileChange);
    if (transportPort is CascadingTransportRouter) {
      _transportStateSub = (transportPort as CascadingTransportRouter)
          .onStateChanged
          .listen((_) {
            _checkTransportAndPeerChanges();
            _emitTelemetry();
          });
    }

    _lastTransportState = transportPort.currentState;
    _lastSeenPeers = Set<String>.from(transportPort.peerLastSeen.keys);

    // Trigger A: Send on start
    if (_isTransportActive(transportPort.currentState) &&
        transportPort.peerLastSeen.isNotEmpty) {
      final activeProfile = campaignRepo.activeProfile;
      if (activeProfile != null) {
        unawaited(_sendFullProfile(activeProfile));
      }
      unawaited(_sendRollHistory());
    }

    _startTelemetryMonitor();
    _startAntiEntropyTimer();

    if (isHost) {
      _startMilestoneFlushTimer();
    }
  }

  void _startAntiEntropyTimer() {
    _antiEntropyTimer?.cancel();
    _antiEntropyTimer = Timer.periodic(antiEntropyInterval, (_) {
      _handlePeriodicAntiEntropy();
    });
  }

  void _handlePeriodicAntiEntropy() {
    if (!isSynchronizing) return;
    if (!_isTransportActive(transportPort.currentState)) return;
    if (transportPort.peerLastSeen.isEmpty) return;
    final profile = campaignRepo.activeProfile;
    if (profile != null) {
      unawaited(_sendFullProfile(profile));
    }
  }

  void _checkTransportAndPeerChanges() {
    if (!isSynchronizing) return;
    final currentState = transportPort.currentState;
    final isNowActive = _isTransportActive(currentState);
    final wasInactive = _lastTransportState == null ||
        _lastTransportState == TransportState.connecting ||
        _lastTransportState == TransportState.offline;

    bool shouldSend = false;

    // Trigger B: transport becomes active
    if (wasInactive && isNowActive) {
      shouldSend = true;
    }

    // Trigger C: new peer appears
    final currentPeers = transportPort.peerLastSeen.keys.toSet();
    final hasNewPeer =
        currentPeers.any((peer) => !_lastSeenPeers.contains(peer));
    if (hasNewPeer) {
      shouldSend = true;
    }

    _lastTransportState = currentState;
    _lastSeenPeers = currentPeers;

    if (shouldSend && isNowActive) {
      final activeProfile = campaignRepo.activeProfile;
      if (activeProfile != null) {
        unawaited(_sendFullProfile(activeProfile));
      }
      unawaited(_sendRollHistory());
    }
  }

  /// Sends recent local dice rolls for the active room as a single history
  /// message, trimming oldest rolls if needed to fit within [maxRelayPayloadLength].
  Future<void> _sendRollHistory() async {
    if (!isSynchronizing) return;
    if (!_isTransportActive(transportPort.currentState)) return;
    final ingestor = diceRoomService;
    if (ingestor == null) return;
    final roomCode = currentTransportRoomCode?.trim().toUpperCase();
    if (roomCode == null || roomCode.isEmpty) return;

    final recent = ingestor.recentRolls(roomCode);
    if (recent.isEmpty) return;

    final slice = recent.take(DiceRollLimits.maxRollsKept).toList();
    String? payloadToSend;
    var droppedCount = 0;

    await _syncMutex.protect(() async {
      final seq = ++_localSequenceNumber;
      final ts = _localTimeProvider();
      while (slice.isNotEmpty) {
        final candidate = payloadMapper.serializeDiceRollHistory(
          roomCode: roomCode,
          rolls: slice,
          originNodeId: localNodeId,
          originSeq: seq,
          timestamp: ts,
        );
        if (candidate.length <= maxRelayPayloadLength) {
          payloadToSend = candidate;
          break;
        }
        slice.removeLast();
        droppedCount++;
      }
    });

    if (droppedCount > 0) {
      LoggingService().logNonFatal(
        StateError(
          'Dropped $droppedCount oldest roll(s) from dice_roll_history for $roomCode to stay within $maxRelayPayloadLength chars',
        ),
        StackTrace.current,
        reason: 'Trimmed dice_roll_history to fit relay payload limit',
      );
    }

    if (payloadToSend != null) {
      try {
        await transportPort.broadcastPayload(payloadToSend!);
      } catch (e, st) {
        LoggingService().logNonFatal(
          e,
          st,
          reason: 'Failed to broadcast dice_roll_history via transportPort',
        );
      }
    }
  }

  /// Sends a full profile sync payload bypassing `_isAppliedProfile`.
  Future<void> _sendFullProfile(CampaignProfile profile) async {
    if (!isSynchronizing) return;
    if (!_isTransportActive(transportPort.currentState)) return;

    // Outbound isolation: do not broadcast a profile whose roomCode differs from the transport's room
    final activeRoomCode = currentTransportRoomCode;
    if (activeRoomCode != null && activeRoomCode.trim().isNotEmpty) {
      if (profile.roomState.roomCode.trim().toUpperCase() !=
          activeRoomCode.trim().toUpperCase()) {
        return;
      }
    }

    String? payloadToSend;
    await _syncMutex.protect(() async {
      _lastEmittedProfile = profile;
      payloadToSend = payloadMapper.serializeFullProfileSync(
        profile: profile,
        originNodeId: localNodeId,
        originSeq: ++_localSequenceNumber,
        timestamp: _localTimeProvider(),
        trackedRulesSet: _trackedRulesSet,
      );
    });

    if (payloadToSend != null) {
      try {
        await transportPort.broadcastPayload(payloadToSend!);
      } catch (e, st) {
        LoggingService().logNonFatal(
          e,
          st,
          reason: 'Failed to broadcast sync payload via transportPort',
        );
      }
    }
  }

  /// Returns the current telemetry snapshot synchronously.
  RoomConnectionTelemetry get currentTelemetry => RoomConnectionTelemetry(
        state: transportPort.currentState,
        peerCount: transportPort.peerLastSeen.length,
        isHost: isHost,
      );

  /// Reactive stream broadcasting connection telemetry snapshots.
  /// Immediately emits the latest [currentTelemetry] to each new subscriber upon listening.
  Stream<RoomConnectionTelemetry> watchTelemetry() {
    if (_telemetryController.isClosed) {
      _telemetryController =
          StreamController<RoomConnectionTelemetry>.broadcast(sync: false);
    }
    late StreamController<RoomConnectionTelemetry> subController;
    StreamSubscription<RoomConnectionTelemetry>? sub;

    subController = StreamController<RoomConnectionTelemetry>.broadcast(
      sync: false,
      onListen: () {
        subController.add(currentTelemetry);
        sub = _telemetryController.stream.listen(
          (t) {
            if (!subController.isClosed) subController.add(t);
          },
          onError: (Object err, StackTrace st) {
            if (!subController.isClosed) subController.addError(err, st);
          },
        );
      },
      onCancel: () {
        sub?.cancel();
        if (!subController.isClosed) {
          subController.close();
        }
      },
    );

    return subController.stream;
  }

  void _emitTelemetry() {
    if (_telemetryController.isClosed) return;
    _telemetryController.add(currentTelemetry);
  }

  void _startTelemetryMonitor() {
    _telemetryTimer?.cancel();
    _emitTelemetry();
    _telemetryTimer = Timer.periodic(telemetryInterval, (_) {
      _checkTransportAndPeerChanges();
      _emitTelemetry();
    });
  }

  void _recordAppliedProfile(CampaignProfile profile) {
    _appliedProfileHashRing.add(profile.hashCode);
    _appliedProfiles.add(profile);
    if (_appliedProfiles.length > maxAppliedHashRingSize) {
      final removed = _appliedProfiles.removeAt(0);
      if (!_appliedProfiles.any((p) => p.hashCode == removed.hashCode)) {
        _appliedProfileHashRing.remove(removed.hashCode);
      }
    }
  }

  void _unrecordAppliedProfile(CampaignProfile profile) {
    _appliedProfiles.remove(profile);
    if (!_appliedProfiles.any((p) => p.hashCode == profile.hashCode)) {
      _appliedProfileHashRing.remove(profile.hashCode);
    }
  }

  bool _isAppliedProfile(CampaignProfile profile) {
    if (_appliedProfileHashRing.contains(profile.hashCode)) {
      return _appliedProfiles.any((p) => p == profile);
    }
    return false;
  }

  /// Handles incoming JSON payloads from the P2P transport.
  @visibleForTesting
  Future<void> handleIncomingPayload(String jsonPayload) =>
      _handleIncomingPayload(jsonPayload);

  Future<void> _handleIncomingPayload(String jsonPayload) async {
    // 1. Prevent LRU Deduplication Poisoning: parse payload first and discard
    // unknown/malformed payloads prior to updating the LRU cache.
    final message = payloadMapper.parsePayload(jsonPayload);
    if (message is UnknownSyncMessage) return;

    final payloadHash = payloadMapper.computePayloadHash(jsonPayload);
    if (_isDuplicatePayload(payloadHash)) {
      return;
    }

    if (message.originNodeId.isNotEmpty &&
        message.originNodeId == localNodeId) {
      return;
    }

    bool shouldApply = false;
    String? targetProfileId;
    CampaignProfile Function(CampaignProfile current)? transform;
    void Function(CampaignProfile applied)? onApplied;
    CampaignProfile? pendingAppliedProfile;
    CampaignProfile? effectiveRemoteForReply;

    // 2. Narrow Critical Section: restrict mutex lock strictly to in-memory state
    // reconciliation, vector clock updates, and CRDT joins.
    await _syncMutex.protect(() async {
      try {
        // Per-node vector clock tracking: record maximum sequence observed per node
        // Out-of-order relays and offline burst mutations merge deterministically via CRDTs rather than being dropped
        if (message.originNodeId.isNotEmpty && message.originSeq > 0) {
          final currentSeq = _lastSeenSequenceByNode[message.originNodeId] ?? 0;
          if (message.originSeq > currentSeq) {
            _lastSeenSequenceByNode[message.originNodeId] = message.originSeq;
          }
        }

        switch (message) {
          case FullProfileSyncMessage msg:
            final remoteProfile = msg.profile;
            final localProfile = campaignRepo.activeProfile;

            if (remoteProfile.id.trim().isEmpty ||
                localProfile == null ||
                localProfile.id != remoteProfile.id) {
              final error = StateError(
                'Campaign ID mismatch: incoming full profile campaign ID "${remoteProfile.id}" does not match active profile ID "${localProfile?.id}".',
              );
              LoggingService().logNonFatal(
                error,
                StackTrace.current,
                reason: 'Rejected sync message due to campaign ID mismatch',
              );
              if (!_deadLetterController.isClosed) {
                _deadLetterController.add(SyncErrorEvent(
                  error: error,
                  stackTrace: StackTrace.current,
                  rawPayload: jsonPayload,
                  parsedMessage: message,
                ));
              }
              return;
            }

            // Reconcile party purse CRDT delta if present in envelope
            PartyPurse effectiveRemotePurse = remoteProfile.partyPurse;
            if (msg.purseDelta != null) {
              effectiveRemotePurse =
                  effectiveRemotePurse.merge(msg.purseDelta!);
            }
            var effectiveRemote =
                remoteProfile.copyWith(partyPurse: effectiveRemotePurse);
            if (msg.pinnedRulesDelta != null) {
              effectiveRemote = effectiveRemote.copyWith(
                pinnedRules:
                    effectiveRemote.pinnedRules.merge(msg.pinnedRulesDelta!),
              );
            }
            final eventCheckNowMs = _localTimeProvider();
            final filteredEvents = filterIncomingFutureEvents(
              effectiveRemote,
              nowMs: eventCheckNowMs,
            );
            for (final dropped in filteredEvents.dropped) {
              if (_loggedFutureSkewEventIds.add(dropped.id)) {
                final aheadMs =
                    dropped.timestamp.millisecondsSinceEpoch - eventCheckNowMs;
                LoggingService().logNonFatal(
                  StateError(
                    'Dropped future-dated remote PartyEvent ${dropped.id}',
                  ),
                  StackTrace.current,
                  reason:
                      'Dropped future-dated remote PartyEvent ${dropped.id}: ${aheadMs}ms ahead of local clock',
                );
              }
            }
            effectiveRemote = filteredEvents.profile;
            effectiveRemoteForReply = effectiveRemote;

            final candidateHlcs = <HybridLogicalClock>[
              ...extractCampaignProfileTimestamps(effectiveRemote),
            ];

            // Atomically validate all remote CRDT timestamps against future drift policy
            if (candidateHlcs.isNotEmpty) {
              try {
                _clock.validateAllRemote(candidateHlcs);
              } on HlcFutureDriftException catch (e, st) {
                LoggingService().logNonFatal(
                  e,
                  st,
                  reason:
                      'Rejected remote full profile due to clock future drift: ${e.toString()}',
                );
                if (!_deadLetterController.isClosed) {
                  _deadLetterController.add(SyncErrorEvent(
                    error: e,
                    stackTrace: st,
                    rawPayload: jsonPayload,
                    parsedMessage: message,
                  ));
                }
                // Entire aggregate rejected: do NOT observe, do NOT reconcile, do NOT save
                return;
              }
            }

            // All timestamps valid: observe into runtime clock atomically
            if (candidateHlcs.isNotEmpty) {
              _clock.observeAllRemote(candidateHlcs);
            }

            targetProfileId = remoteProfile.id;
            shouldApply = true;
            transform = (current) {

              // Reconcile sub-resources deterministically at field-level via CRDTs
              final reconciliationResult =
                  reconciliationService.reconcileProfileSafely(
                local: current,
                remote: effectiveRemote,
                inboundTimestampMs: msg.timestamp,
                localTimestampMs: _lastProfileSyncTimestamp,
              );
              if (reconciliationResult.hasFaults) {
                for (final fault in reconciliationResult.fieldFaults) {
                  LoggingService().logNonFatal(
                    fault.error,
                    fault.stackTrace ?? StackTrace.current,
                    reason:
                        'Reconciliation field fault in ${fault.field}: ${fault.error}',
                  );
                  if (!_deadLetterController.isClosed) {
                    _deadLetterController.add(SyncErrorEvent(
                      error: fault.error,
                      stackTrace: fault.stackTrace ?? StackTrace.current,
                      rawPayload: jsonPayload,
                      parsedMessage: message,
                    ));
                  }
                }
              }
              final reconciled = reconciliationResult.profile;
              pendingAppliedProfile = reconciled;
              _recordAppliedProfile(reconciled);
              return reconciled;
            };
            onApplied = (applied) {
              if (msg.timestamp > _lastProfileSyncTimestamp) {
                _lastProfileSyncTimestamp = msg.timestamp;
              }
              _trackedRulesSet = applied.pinnedRules;
            };

          case PurseDeltaSyncMessage msg:
            final localProfile = campaignRepo.activeProfile;
            if (msg.campaignId.trim().isEmpty ||
                localProfile == null ||
                localProfile.id != msg.campaignId) {
              final error = StateError(
                'Campaign ID mismatch: incoming purse delta campaign ID "${msg.campaignId}" does not match active profile ID "${localProfile?.id}".',
              );
              LoggingService().logNonFatal(
                error,
                StackTrace.current,
                reason: 'Rejected sync message due to campaign ID mismatch',
              );
              if (!_deadLetterController.isClosed) {
                _deadLetterController.add(SyncErrorEvent(
                  error: error,
                  stackTrace: StackTrace.current,
                  rawPayload: jsonPayload,
                  parsedMessage: message,
                ));
              }
              return;
            }

            targetProfileId = localProfile.id;
            shouldApply = true;
            transform = (current) {
              final updatedPurse = current.partyPurse.merge(msg.purse);
              if (updatedPurse == current.partyPurse) {
                return current;
              }
              final updated = current.copyWith(partyPurse: updatedPurse);
              pendingAppliedProfile = updated;
              _recordAppliedProfile(updated);
              return updated;
            };

          case OrSetDeltaSyncMessage msg:
            final localProfile = campaignRepo.activeProfile;
            if (msg.campaignId.trim().isEmpty ||
                localProfile == null ||
                localProfile.id != msg.campaignId) {
              final error = StateError(
                'Campaign ID mismatch: incoming OrSet delta campaign ID "${msg.campaignId}" does not match active profile ID "${localProfile?.id}".',
              );
              LoggingService().logNonFatal(
                error,
                StackTrace.current,
                reason: 'Rejected sync message due to campaign ID mismatch',
              );
              if (!_deadLetterController.isClosed) {
                _deadLetterController.add(SyncErrorEvent(
                  error: error,
                  stackTrace: StackTrace.current,
                  rawPayload: jsonPayload,
                  parsedMessage: message,
                ));
              }
              return;
            }

            final deltaHlcs = msg.rulesSet.extractTimestamps();
            if (deltaHlcs.isNotEmpty) {
              try {
                _clock.validateAllRemote(deltaHlcs);
              } on HlcFutureDriftException catch (e, st) {
                LoggingService().logNonFatal(
                  e,
                  st,
                  reason:
                      'Rejected OrSet delta due to clock future drift: ${e.toString()}',
                );
                if (!_deadLetterController.isClosed) {
                  _deadLetterController.add(SyncErrorEvent(
                    error: e,
                    stackTrace: st,
                    rawPayload: jsonPayload,
                    parsedMessage: message,
                  ));
                }
                return;
              }
              _clock.observeAllRemote(deltaHlcs);
            }

            targetProfileId = localProfile.id;
            shouldApply = true;
            transform = (current) {
              final mergedRules = current.pinnedRules.merge(msg.rulesSet);
              if (mergedRules == current.pinnedRules) {
                return current;
              }
              final updated = current.copyWith(pinnedRules: mergedRules);
              pendingAppliedProfile = updated;
              _recordAppliedProfile(updated);
              return updated;
            };
            onApplied = (applied) {
              _trackedRulesSet = applied.pinnedRules;
            };

          case DiceRollSyncMessage msg:
            final refusal = _checkRemoteRollContext(msg.roll);
            if (refusal != null) {
              LoggingService().logNonFatal(
                FormatException(refusal),
                StackTrace.current,
                reason: refusal,
              );
              if (!_deadLetterController.isClosed) {
                _deadLetterController.add(SyncErrorEvent(
                  error: FormatException(refusal),
                  stackTrace: StackTrace.current,
                  rawPayload: jsonPayload,
                  parsedMessage: message,
                ));
              }
            } else {
              diceRoomService?.ingestRemoteRoll(msg.roll);
            }

          case DiceRollHistorySyncMessage msg:
            final accepted = <RoomRoll>[];
            for (final roll in msg.rolls) {
              final refusal = _checkRemoteRollContext(roll);
              if (refusal != null) {
                LoggingService().logNonFatal(
                  FormatException(refusal),
                  StackTrace.current,
                  reason: refusal,
                );
                if (!_deadLetterController.isClosed) {
                  _deadLetterController.add(SyncErrorEvent(
                    error: FormatException(refusal),
                    stackTrace: StackTrace.current,
                    rawPayload: jsonPayload,
                    parsedMessage: message,
                  ));
                }
              } else {
                accepted.add(roll);
              }
            }
            if (accepted.isNotEmpty) {
              diceRoomService?.ingestRemoteRolls(accepted);
            }

          case UnknownSyncMessage():
            break;
        }
      } catch (error, stackTrace) {
        if (!_deadLetterController.isClosed) {
          _deadLetterController.add(SyncErrorEvent(
            error: error,
            stackTrace: stackTrace,
            rawPayload: jsonPayload,
            parsedMessage: message,
          ));
        }
        var isDebug = false;
        assert(() {
          isDebug = true;
          return true;
        }());
        if (isDebug) {
          rethrow;
        }
      }
    });

    // 3. Serialized update path: apply transform and persist through repository outside mutex
    if (shouldApply && targetProfileId != null && transform != null) {
      try {
        final applied =
            await campaignRepo.updateProfile(targetProfileId!, transform!);
        onApplied?.call(applied);
        _recordAppliedProfile(applied);
        pendingAppliedProfile = null;
        await _syncMutex.protect(() async {
          _lastEmittedProfile = applied;
        });

        // Trigger D: reply when the sender is behind (ignoring DM-local notes)
        if (effectiveRemoteForReply != null &&
            applied.copyWith(
                  notesRegister: effectiveRemoteForReply!.notesRegister,
                ) !=
                effectiveRemoteForReply) {
          unawaited(_sendFullProfile(applied));
        }
      } catch (error, stackTrace) {
        if (pendingAppliedProfile != null) {
          _unrecordAppliedProfile(pendingAppliedProfile!);
        }
        if (!_deadLetterController.isClosed) {
          _deadLetterController.add(SyncErrorEvent(
            error: error,
            stackTrace: stackTrace,
            rawPayload: jsonPayload,
            parsedMessage: message,
          ));
        }
        var isDebug = false;
        assert(() {
          isDebug = true;
          return true;
        }());
        if (isDebug) {
          rethrow;
        }
      }
    }
  }

  /// Checks whether an incoming validated [RoomRoll] belongs to the active
  /// transport room and falls within the accepted time window.
  /// Returns `null` if accepted, or a human-readable refusal reason.
  String? _checkRemoteRollContext(RoomRoll roll) {
    final activeRoom = currentTransportRoomCode?.trim().toUpperCase();
    final rollRoom = roll.roomCode.trim().toUpperCase();
    if (activeRoom == null || activeRoom.isEmpty || rollRoom != activeRoom) {
      return 'Refused remote roll ${roll.id}: roomCode $rollRoom does not match active room ${activeRoom ?? "<none>"}';
    }
    final nowMs = _localTimeProvider();
    final rollMs = roll.timestamp.millisecondsSinceEpoch;
    if (rollMs > nowMs + DiceRollLimits.maxRollFutureSkew.inMilliseconds) {
      return 'Refused remote roll ${roll.id}: timestamp is too far in the future (${rollMs - nowMs}ms)';
    }
    if (rollMs < nowMs - DiceRollLimits.rollHistoryWindow.inMilliseconds) {
      return 'Refused remote roll ${roll.id}: timestamp is too old (${nowMs - rollMs}ms)';
    }
    return null;
  }

  /// Retrieves the active room code associated with the underlying transport port, if any.
  String? get currentTransportRoomCode {
    if (transportPort is CascadingTransportRouter) {
      return (transportPort as CascadingTransportRouter).roomCode;
    }
    try {
      final dynamic port = transportPort;
      final code = port.roomCode;
      if (code is String) return code;
    } catch (e, st) {
      LoggingService().logNonFatal(
        e,
        st,
        reason: 'Failed to access roomCode on transportPort',
      );
    }
    return null;
  }

  /// Handles local profile changes emitted by the campaign repository.
  @visibleForTesting
  Future<void> handleLocalProfileChange(CampaignProfile? profile) =>
      _handleLocalProfileChange(profile);

  Future<void> _handleLocalProfileChange(CampaignProfile? profile) async {
    if (profile == null) return;
    if (_isAppliedProfile(profile)) {
      return;
    }

    // Outbound isolation: do not broadcast a profile whose roomCode differs from the transport's room
    final activeRoomCode = currentTransportRoomCode;
    if (activeRoomCode != null && activeRoomCode.trim().isNotEmpty) {
      if (profile.roomState.roomCode.trim().toUpperCase() !=
          activeRoomCode.trim().toUpperCase()) {
        return;
      }
    }

    String? payloadToSend;

    await _syncMutex.protect(() async {
      final last = _lastEmittedProfile;
      _lastEmittedProfile = profile;

      // Focused CRDT delta: if only partyPurse mutated, emit crdt_purse_delta
      if (last != null &&
          last.partyPurse != profile.partyPurse &&
          profile == last.copyWith(partyPurse: profile.partyPurse)) {
        payloadToSend = payloadMapper.serializePurseDelta(
          campaignId: profile.id,
          purse: profile.partyPurse,
          originNodeId: localNodeId,
          originSeq: ++_localSequenceNumber,
          timestamp: _localTimeProvider(),
        );
        return;
      }

      // Focused CRDT delta: if only pinnedRules mutated, emit crdt_or_set_delta
      if (last != null &&
          last.pinnedRules != profile.pinnedRules &&
          profile == last.copyWith(pinnedRules: profile.pinnedRules)) {
        _trackedRulesSet = _trackedRulesSet.merge(profile.pinnedRules);
        payloadToSend = payloadMapper.serializeOrSetDelta(
          campaignId: profile.id,
          rulesSet: _trackedRulesSet,
          originNodeId: localNodeId,
          originSeq: ++_localSequenceNumber,
          timestamp: _localTimeProvider(),
        );
        return;
      }

      payloadToSend = payloadMapper.serializeFullProfileSync(
        profile: profile,
        originNodeId: localNodeId,
        originSeq: ++_localSequenceNumber,
        timestamp: _localTimeProvider(),
        trackedRulesSet: _trackedRulesSet,
      );
    });

    if (payloadToSend != null) {
      try {
        await transportPort.broadcastPayload(payloadToSend!);
      } catch (e, st) {
        LoggingService().logNonFatal(
          e,
          st,
          reason: 'Failed to broadcast sync payload via transportPort',
        );
      }
    }
  }

  void _startMilestoneFlushTimer() {
    _milestoneTimer?.cancel();
    _milestoneTimer = Timer.periodic(milestoneInterval, (_) async {
      await executeHostMilestoneFlush();
    });
  }

  /// Host milestone flush execution: persists room state snapshot.
  ///
  /// Note: Automatic tombstone pruning is intentionally disabled during milestone flushes.
  /// Elapsed network time or heartbeat horizons cannot guarantee that offline replicas
  /// have observed deletions; pruning tombstones without causal stability leads to
  /// state resurrection when offline replicas reconnect. Tombstones are retained indefinitely.
  Future<void> executeHostMilestoneFlush() async {
    final targetId =
        campaignRepo.activeProfileId ?? campaignRepo.activeProfile?.id;
    if (targetId == null) return;

    // Retain tracked CRDT tombstones indefinitely; elapsed time does not prove causal acknowledgement.
    _trackedRulesSet =
        reconciliationService.retainTombstones<String>(_trackedRulesSet);

    // Persist immediately via serialized updatePath without clobbering concurrent edits
    CampaignProfile? pendingFlushProfile;
    try {
      final applied = await campaignRepo.updateProfile(targetId, (current) {
        pendingFlushProfile = current;
        _recordAppliedProfile(current);
        return current;
      });
      _lastEmittedProfile = applied;
    } catch (e, st) {
      if (pendingFlushProfile != null) {
        _unrecordAppliedProfile(pendingFlushProfile!);
      }
      LoggingService().logNonFatal(
        e,
        st,
        reason: 'Host milestone flush persistence failed for campaign $targetId',
      );
    }
  }

  /// Cancels all subscriptions, timers, and emits offline telemetry.
  void stopSynchronization() {
    _networkSub?.cancel();
    _networkSub = null;
    _localDbSub?.cancel();
    _localDbSub = null;
    _transportStateSub?.cancel();
    _transportStateSub = null;
    _milestoneTimer?.cancel();
    _milestoneTimer = null;
    _telemetryTimer?.cancel();
    _telemetryTimer = null;
    _antiEntropyTimer?.cancel();
    _antiEntropyTimer = null;
    _lastProfileSyncTimestamp = 0;
    _localSequenceNumber = 0;
    _lastEmittedProfile = null;
    _trackedRulesSet = const CrdtOrSet<String>.empty();
    _appliedProfileHashRing.clear();
    _appliedProfiles.clear();
    _processedPayloadHashes.clear();
    _lastSeenSequenceByNode.clear();
    _lastSeenPeers.clear();
    _lastTransportState = null;
    _isHost = false;
    _emitTelemetry();
  }

  /// Permanently tears down the orchestrator and closes the telemetry controller.
  void dispose() {
    stopSynchronization();
    if (!_telemetryController.isClosed) {
      _telemetryController.close();
    }
    if (!_deadLetterController.isClosed) {
      _deadLetterController.close();
    }
  }
}

/// Represents an unhandled error, dead-letter, or distributed CRDT schema mismatch.
@immutable
class SyncErrorEvent {
  final Object error;
  final StackTrace stackTrace;
  final String rawPayload;
  final IncomingRoomSyncMessage? parsedMessage;

  const SyncErrorEvent({
    required this.error,
    required this.stackTrace,
    required this.rawPayload,
    this.parsedMessage,
  });
}
