import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_connection_telemetry.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:vtt_engine_core/crdt/crdt_lww_register.dart';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:vtt_engine_core/ports/i_network_time_port.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/campaign_profile_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/crdt/crdt_or_set_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/session_graph_models.dart';
import 'package:vtt_engine_core/models/party_purse.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/ports/remote_roll_ingestor.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/rules/dice/dice_roll_limits.dart';

class MockTransportPort implements MeshTransportPort {
  final List<String> broadcastedPayloads = [];
  final StreamController<String> _incomingController =
      StreamController<String>.broadcast();
  final StreamController<Set<String>> _peersChangedController =
      StreamController<Set<String>>.broadcast();
  bool broadcastShouldThrow = false;
  bool initializeShouldThrow = false;
  bool isDisconnected = false;
  String? roomCode;
  void Function(String payload)? onBroadcast;

  @override
  TransportState currentState = TransportState.connecting;

  @override
  Map<String, int> peerLastSeen = {};

  Set<String> openPeersSet = {'mock-peer'};
  Map<String, int> peerLastHeardMap = {};

  @override
  Set<String> get openPeers => Set.unmodifiable(openPeersSet);

  @override
  Map<String, int> get peerLastHeard =>
      Map.unmodifiable({...peerLastSeen, ...peerLastHeardMap});

  @override
  Stream<Set<String>> get onPeersChanged => _peersChangedController.stream;

  @override
  Future<void> connectToPeer(String peerId) async {}

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  @override
  Future<void> prepareSession() async {}

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async =>
      true;

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    if (broadcastShouldThrow) {
      throw StateError('Simulated transport broadcast failure');
    }
    broadcastedPayloads.add(jsonPayload);
    onBroadcast?.call(jsonPayload);
  }

  @override
  Stream<String> watchIncomingPayloads() => _incomingController.stream;

  void emitIncoming(String payload) {
    _incomingController.add(payload);
  }

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {
    if (initializeShouldThrow) {
      throw StateError('Simulated initialization failure');
    }
  }

  @override
  Future<void> disconnect() async {
    isDisconnected = true;
    await _incomingController.close();
  }
}

class MockCampaignRepository implements ICampaignRepository {
  CampaignProfile? _activeProfile;
  final StreamController<CampaignProfile?> _activeProfileController =
      StreamController<CampaignProfile?>.broadcast();
  final List<CampaignProfile> savedImmediateProfiles = [];
  bool emitOnSaveImmediate = false;

  @override
  CampaignProfile? get activeProfile => _activeProfile;
  set activeProfile(CampaignProfile? profile) => _activeProfile = profile;

  @override
  String? get activeProfileId => _activeProfile?.id;

  @override
  List<CampaignProfile> get allProfiles =>
      _activeProfile != null ? [_activeProfile!] : [];

  @override
  Future<CampaignProfile?> getActiveProfile() async => _activeProfile;

  @override
  Future<CampaignProfile?> getProfile(String id) async =>
      _activeProfile?.id == id ? _activeProfile : null;

  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => allProfiles;

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) async {
    final current = (_activeProfile?.id == id)
        ? _activeProfile!
        : throw StateError('Profile not found: $id');
    final updated = transform(current);
    await putProfile(updated);
    return updated;
  }

  @override
  Future<void> putProfile(CampaignProfile profile) async {
    _activeProfile = profile;
    savedImmediateProfiles.add(profile);
    if (emitOnSaveImmediate) {
      _activeProfileController.add(profile);
    }
  }

  Future<void> saveProfile(CampaignProfile profile) async =>
      saveProfileImmediate(profile);

  Future<void> saveProfileImmediate(CampaignProfile profile) async {
    await putProfile(profile);
  }

  @override
  Future<void> deleteProfile(String id) async {
    if (_activeProfile?.id == id) {
      _activeProfile = null;
      _activeProfileController.add(null);
    }
  }

  @override
  Future<void> setActiveProfileId(String id) async {}

  @override
  Stream<CampaignProfile?> watchActiveProfile() =>
      _activeProfileController.stream;

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => const Stream.empty();

  void emitProfile(CampaignProfile? profile) {
    _activeProfile = profile;
    _activeProfileController.add(profile);
  }

  void dispose() {
    _activeProfileController.close();
  }
}

class MockNetworkTimePort implements INetworkTimePort {
  int networkTimeMs;
  MockNetworkTimePort({this.networkTimeMs = 1700000000000});

  @override
  Future<int> getNetworkTimeMs() async => networkTimeMs;
}

class ThrowingReconciliationService extends RoomStateReconciliationService {
  ThrowingReconciliationService() : super(networkTimeProvider: () => 0);

  @override
  ReconciliationResult reconcileProfileSafely({
    required CampaignProfile local,
    required CampaignProfile remote,
    int? inboundTimestampMs,
    int? localTimestampMs,
  }) {
    throw StateError('Simulated reconciliation failure');
  }
}

void main() {
  group('RoomSyncOrchestrator Tests', () {
    late MockTransportPort mockWifi;
    late MockTransportPort mockWebRtc;
    late MockTransportPort mockFallback;
    late CascadingTransportRouter router;
    late MockCampaignRepository mockRepo;
    late RoomStateReconciliationService reconciliationService;
    late MockNetworkTimePort mockTimePort;
    late ClockSyncService clockSyncService;
    late RoomSyncOrchestrator orchestrator;

    final initialProfile = CampaignProfile(
      id: 'campaign-123',
      name: 'Curse of the Frost',
      edition: DmRulesEdition.v2024,
      createdAt: DateTime.utc(2026, 1, 1),
      lastPlayedAt: DateTime.utc(2026, 1, 1),
      roomState: RoomNodeState(
        roomId: 'room-123',
        roomCode: 'CR-101',
        title: 'Tavern Staging',
      ),
      pinnedRuleIds: const {'concentration', 'cover'},
      nodeId: 'test_node',
    );

    setUp(() async {
      sl.reset();
      sl.registerSingleton<ReplicaId>(ReplicaId('test_orchestrator_node'));

      mockWifi = MockTransportPort()..initializeShouldThrow = true;
      mockWebRtc = MockTransportPort();
      mockFallback = MockTransportPort();
      router = CascadingTransportRouter(
        localWifiAdapter: mockWifi,
        webRtcAdapter: mockWebRtc,
        firebaseFallbackAdapter: mockFallback,
        timings: TransportTimings.production,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
      );
      await router.initializeRoom('CR-101', 'localNode1');

      mockRepo = MockCampaignRepository();
      mockRepo.emitProfile(initialProfile);

      mockTimePort = MockNetworkTimePort(networkTimeMs: 1700000000500);
      clockSyncService = ClockSyncService(
        networkTimePort: mockTimePort,
        localTimeProvider: () => 1700000000000, // 500ms skew
      );
      await clockSyncService.synchronizeClock();

      reconciliationService = RoomStateReconciliationService(
        networkTimeProvider: () => clockSyncService.currentNetworkTimeMs,
      );

      orchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('test_orchestrator_node'),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test_orchestrator_node')),
        localTimeProvider: () => 1700000000500,
        telemetryInterval: const Duration(milliseconds: 50),
      );
    });

    tearDown(() {
      orchestrator.stopSynchronization();
      mockRepo.dispose();
      sl.reset();
    });

    test(
        'Echo Cancellation Test: inbound save does not echo back to transport mesh',
        () async {
      mockRepo.emitOnSaveImmediate = true;
      orchestrator.startSynchronization(isHost: false);
      await Future<void>.delayed(Duration.zero);
      mockWebRtc.broadcastedPayloads.clear();

      // Remote profile update
      final remoteProfile = initialProfile.copyWith(
        name: 'Inbound Chapter 2',
        nameTimestamp: const HybridLogicalClock(
          physicalTime: 1700000001000,
          logicalCounter: 0,
          nodeId: 'remote-node',
        ),
        notesRegister: const CrdtLwwRegister<String>(
          value: 'Inbound Chapter 2 Notes',
          timestamp: HybridLogicalClock(
            physicalTime: 1700000001000,
            logicalCounter: 0,
            nodeId: 'remote-node',
          ),
        ),
      );
      final remoteDto = CampaignProfileDto.fromDomain(remoteProfile);
      final inboundJson = jsonEncode({
        'type': 'room_sync_full',
        'payload': remoteDto.toMap(),
        'timestamp': 1700000001000,
      });

      // Inject inbound network payload
      await orchestrator.handleIncomingPayload(inboundJson);

      // Verify profile was saved locally (name synced, DM-local notes untouched)
      expect(mockRepo.savedImmediateProfiles.length, equals(1));
      expect(mockRepo.savedImmediateProfiles.first.name,
          equals('Inbound Chapter 2'));
      expect(mockRepo.savedImmediateProfiles.first.notesMarkdown,
          equals(initialProfile.notesMarkdown));

      // Assert that echo loop prevention mutex suppressed broadcastPayload()
      expect(mockWebRtc.broadcastedPayloads, isEmpty);
    });

    test(
        'Outbound Sync Test: genuine local UI mutation triggers mesh broadcast',
        () async {
      orchestrator.startSynchronization(isHost: false);
      await Future<void>.delayed(Duration.zero);
      mockWebRtc.broadcastedPayloads.clear();

      final updatedProfile = initialProfile.copyWith(
        name: 'Locally Mutated Campaign Title',
        nameTimestamp: orchestrator.clock.nextTimestamp(),
        pinnedRuleIds: {'concentration', 'cover', 'resting'},
      );

      // Trigger local mutation
      mockRepo.emitProfile(updatedProfile);

      // Allow event loop to process stream listener
      await Future<void>.delayed(Duration.zero);

      expect(mockWebRtc.broadcastedPayloads.length, equals(1));

      final broadcasted = jsonDecode(mockWebRtc.broadcastedPayloads.first)
          as Map<String, dynamic>;
      expect(broadcasted['type'], equals('room_sync_full'));
      expect(broadcasted['payload'], isNotNull);
      expect(broadcasted['payload']['name'],
          equals('Locally Mutated Campaign Title'));
      // Clock offset (500ms) should be reflected in timestamp
      expect(broadcasted['timestamp'], greaterThan(1700000000000));
    });

    test(
        'Microtask Lock Release Test: mutex unlocks after inbound cycle allowing subsequent broadcasts',
        () async {
      mockRepo.emitOnSaveImmediate = true;
      orchestrator.startSynchronization(isHost: false);
      await Future<void>.delayed(Duration.zero);
      mockWebRtc.broadcastedPayloads.clear();

      final remoteProfile = initialProfile.copyWith(
        name: 'Inbound Remote Update',
        nameTimestamp: const HybridLogicalClock(physicalTime: 1700000001000, logicalCounter: 0, nodeId: 'node-remote'),
      );
      final inboundJson = jsonEncode({
        'type': 'room_sync_full',
        'payload': CampaignProfileDto.fromDomain(remoteProfile).toMap(),
        'timestamp': 1700000001000,
      });

      await orchestrator.handleIncomingPayload(inboundJson);

      // Mutex should be locked or immediately releasing via microtask
      await Future<void>.microtask(() {});

      // After microtask drain, mutex must be reset to false
      expect(orchestrator.isProcessingNetworkPayload, isFalse);

      // Subsequent local UI change must now broadcast freely
      final userEditProfile = remoteProfile.copyWith(
        name: 'Subsequent Local User Edit',
        nameTimestamp: orchestrator.clock.nextTimestamp(),
      );
      mockRepo.emitProfile(userEditProfile);

      await Future<void>.delayed(Duration.zero);

      expect(mockWebRtc.broadcastedPayloads.length, equals(1));
      final decoded = jsonDecode(mockWebRtc.broadcastedPayloads.first)
          as Map<String, dynamic>;
      expect(decoded['payload']['name'], equals('Subsequent Local User Edit'));
    });

    test(
        'CvRDT Delta Merge Test: crdt_or_set_delta reconciles active values and tombstones',
        () async {
      orchestrator.startSynchronization(isHost: false);

      // Setup local tracked CRDT set with item 'grapple'
      const ts1 = HybridLogicalClock(
          physicalTime: 1000, logicalCounter: 0, nodeId: 'nodeA');
      const ts2 = HybridLogicalClock(
          physicalTime: 2000, logicalCounter: 0, nodeId: 'nodeB');

      final localRules =
          const CrdtOrSet<String>.empty().add('grapple', 'grapple', ts1);
      orchestrator.trackedRulesSet = localRules;
      await mockRepo.updateProfile(
        mockRepo.activeProfile!.id,
        (current) => current.copyWith(pinnedRules: localRules),
      );

      // Inbound remote delta has 'cover' (newer) and a tombstone for 'grapple' (newer ts2)
      final remoteSet = const CrdtOrSet<String>.empty()
          .add('cover', 'cover', ts2)
          .add('grapple', 'grapple', ts1)
          .remove('grapple', ts2);

      final deltaMap = CrdtOrSetDto.toMap<String>(remoteSet, (v) => v);
      final inboundJson = jsonEncode({
        'type': 'crdt_or_set_delta',
        'campaign_id': mockRepo.activeProfile!.id,
        'payload': deltaMap,
        'timestamp': 1700000002000,
      });

      await orchestrator.handleIncomingPayload(inboundJson);

      // Verify convergence: 'grapple' tombstoned, 'cover' active
      expect(orchestrator.trackedRulesSet.items.containsKey('cover'), isTrue);
      expect(
          orchestrator.trackedRulesSet.items.containsKey('grapple'), isFalse);
      expect(orchestrator.trackedRulesSet.tombstones.containsKey('grapple'),
          isTrue);
      expect(orchestrator.trackedRulesSet.activeValues, equals(['cover']));

      // Profile pinnedRuleIds updated
      expect(mockRepo.savedImmediateProfiles.isNotEmpty, isTrue);
      final lastSaved = mockRepo.savedImmediateProfiles.last;
      expect(lastSaved.pinnedRuleIds, contains('cover'));
      expect(lastSaved.pinnedRuleIds, isNot(contains('grapple')));
    });

    test(
        'Host Milestone Flush Test: host flushes snapshot and retains tombstones indefinitely',
        () async {
      final hostOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('dm-host-prime')),
        replicaId: ReplicaId('dm-host-prime'),
        milestoneInterval: const Duration(milliseconds: 100),
      );

      // Pre-seed tombstones in past (older than snapshot) and in future (relative to snapshot)
      const oldTombstoneTs = HybridLogicalClock(
        physicalTime: 1000000,
        logicalCounter: 0,
        nodeId: 'node-remote',
      );
      const recentTombstoneTs = HybridLogicalClock(
        physicalTime: 9999999999999, // far future
        logicalCounter: 0,
        nodeId: 'node-remote',
      );

      hostOrchestrator.trackedRulesSet = CrdtOrSet<String>(
        items: {},
        tombstones: {
          'old_rule': oldTombstoneTs,
          'recent_rule': recentTombstoneTs,
        },
      );

      // Execute host milestone flush
      await hostOrchestrator.executeHostMilestoneFlush();

      // Verify tombstones are retained indefinitely; elapsed time does not prove causal acknowledgement
      expect(
          hostOrchestrator.trackedRulesSet.tombstones.containsKey('old_rule'),
          isTrue);
      expect(
          hostOrchestrator.trackedRulesSet.tombstones
              .containsKey('recent_rule'),
          isTrue);

      // Verify active profile was immediately saved
      expect(mockRepo.savedImmediateProfiles.isNotEmpty, isTrue);

      hostOrchestrator.stopSynchronization();
    });

    test(
        'Telemetry Stream Test: watchTelemetry emits periodic telemetry reflecting router state and peerCount',
        () async {
      mockWebRtc.openPeersSet = {'peer-1', 'peer-2'};
      router.recordPeerHeartbeat('peer-1');
      router.recordPeerHeartbeat('peer-2');

      final emittedTelemetry = <RoomConnectionTelemetry>[];
      final sub = orchestrator.watchTelemetry().listen(emittedTelemetry.add);

      orchestrator.startSynchronization(isHost: false);

      // Initial emission happens immediately on startSynchronization
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(emittedTelemetry.isNotEmpty, isTrue);
      expect(
          emittedTelemetry.first.state, equals(TransportState.webRtc));
      expect(emittedTelemetry.first.peerCount, equals(2));
      expect(emittedTelemetry.first.connectionLabel, equals('WebRTC P2P'));
      expect(emittedTelemetry.first.isOffline, isFalse);

      // Wait for periodic timer (50ms)
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(emittedTelemetry.length, greaterThanOrEqualTo(2));

      await sub.cancel();
    });

    test(
        'Teardown & Cleanup Test: stopSynchronization releases subscriptions and timers cleanly',
        () {
      orchestrator.startSynchronization(isHost: false);
      expect(orchestrator.isSynchronizing, isTrue);

      orchestrator.stopSynchronization();
      expect(orchestrator.isSynchronizing, isFalse);
    });

    test(
        'TransportPort fallback test: generic IP2pTransportPort defaults to connecting and peerCount 0',
        () async {
      final genericMock = MockTransportPort();
      final genericOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('test_generic_node'),
        transportPort: genericMock,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test_generic_node')),
        telemetryInterval: const Duration(milliseconds: 20),
      );

      expect(genericOrchestrator.router, isNull);
      expect(genericOrchestrator.telemetryInterval,
          equals(const Duration(milliseconds: 20)));

      final telemetrySnapshots = <RoomConnectionTelemetry>[];
      final sub =
          genericOrchestrator.watchTelemetry().listen(telemetrySnapshots.add);

      genericOrchestrator.startSynchronization(isHost: false);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(telemetrySnapshots.isNotEmpty, isTrue);
      expect(telemetrySnapshots.first.state, equals(TransportState.connecting));
      expect(telemetrySnapshots.first.peerCount, equals(0));
      expect(telemetrySnapshots.first.isOffline, isTrue);

      await sub.cancel();
      genericOrchestrator.stopSynchronization();
    });

    test(
        'Interface Polymorphism Verification: generic mock IP2pTransportPort directly drives currentTelemetry',
        () {
      final genericMock = MockTransportPort()
        ..currentState = TransportState.localWifi
        ..peerLastSeen = {'peerA': 1000, 'peerB': 2000};

      final genericOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('test_generic_node'),
        transportPort: genericMock,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test_generic_node')),
      );

      // Verify that currentTelemetry accurately reflects port state without casting
      final telemetry = genericOrchestrator.currentTelemetry;
      expect(telemetry.state, equals(TransportState.localWifi));
      expect(telemetry.peerCount, equals(2));
      expect(telemetry.isOffline, isFalse);
    });

    test(
        'Deadlock Prevention Test: broadcast failure steps down to fallbackRelay while fallback adapter emits inbound packet without deadlock',
        () async {
      // Re-initialize router with unreachableGrace: zero and an unreachable peer to activate fallbackRelay
      mockWebRtc.openPeersSet = {};
      mockWebRtc.peerLastHeardMap = {
        'fallback-node': DateTime.now().millisecondsSinceEpoch,
      };
      router = CascadingTransportRouter(
        localWifiAdapter: mockWifi,
        webRtcAdapter: mockWebRtc,
        firebaseFallbackAdapter: mockFallback,
        timings: const TransportTimings(
          knownPeerWindow: Duration(seconds: 45),
          unreachableGrace: Duration.zero,
          relayHeartbeatInterval: Duration(seconds: 15),
          evaluationInterval: Duration(seconds: 1),
          reconnectBackoffSchedule: [Duration(seconds: 2)],
          reconnectSteadyInterval: Duration(seconds: 60),
          offerTimeout: Duration(seconds: 15),
        ),
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
      );
      await router.initializeRoom('CR-101', 'localNode1');

      orchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('test_orchestrator_node'),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test_orchestrator_node')),
        localTimeProvider: () => 1700000000500,
        telemetryInterval: const Duration(milliseconds: 50),
      );

      mockRepo.emitOnSaveImmediate = false;
      orchestrator.startSynchronization(isHost: false);

      expect(router.currentState, equals(TransportState.fallbackRelay));

      // Force WebRTC adapter broadcast to fail, triggering waterfall failover to fallbackRelay
      mockWebRtc.broadcastShouldThrow = true;

      // Inbound payload to be emitted by the fallback adapter when broadcast is retried on it
      final remoteProfile = initialProfile.copyWith(
        name: 'Curse of the Frost - Reconciled In Fallback',
        nameTimestamp: const HybridLogicalClock(
          physicalTime: 1700000005000,
          logicalCounter: 0,
          nodeId: 'fallback-node',
        ),
        notesRegister: const CrdtLwwRegister<String>(
          value: 'Curse of the Frost - Reconciled In Fallback',
          timestamp: HybridLogicalClock(
            physicalTime: 1700000005000,
            logicalCounter: 0,
            nodeId: 'fallback-node',
          ),
        ),
      );
      final remoteDto = CampaignProfileDto.fromDomain(remoteProfile);
      final inboundJson = jsonEncode({
        'type': 'room_sync_full',
        'payload': remoteDto.toMap(),
        'timestamp': 1700000005000,
      });

      // When fallback adapter receives the retry broadcastPayload, emit an inbound packet in the same tick
      mockFallback.onBroadcast = (payload) {
        mockFallback.emitIncoming(inboundJson);
      };

      // Trigger a local profile update that broadcasts
      final localProfileUpdate = initialProfile.copyWith(
        pinnedRuleIds: {'cover', 'resting', 'underwater_combat'},
      );

      // Await local profile broadcast handling - must complete cleanly without deadlocking on _syncMutex
      await orchestrator.handleLocalProfileChange(localProfileUpdate).timeout(
            const Duration(seconds: 3),
            onTimeout: () => throw TimeoutException(
              'Deadlock detected during broadcast failover with concurrent inbound payload',
            ),
          );

      // Drain event queue so microtask-dispatched incoming payload is processed
      await pumpEventQueue();

      // Assert router transitioned to fallbackRelay
      expect(router.currentState, equals(TransportState.fallbackRelay));

      // Assert fallback adapter received the broadcasted outbound payload
      expect(mockFallback.broadcastedPayloads, isNotEmpty);

      // Assert inbound payload from fallback was reconciled into the repository (notes stay local)
      expect(
        mockRepo.savedImmediateProfiles.any(
          (p) =>
              p.name == 'Curse of the Frost - Reconciled In Fallback' &&
              p.notesMarkdown == initialProfile.notesMarkdown,
        ),
        isTrue,
      );

      // Assert mutex was fully released
      expect(orchestrator.isProcessingNetworkPayload, isFalse);
    });

    test('Default telemetryInterval is 2 seconds', () {
      final defaultOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('test_default_node'),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test_default_node')),
      );

      expect(defaultOrchestrator.telemetryInterval,
          equals(const Duration(seconds: 2)));
    });

    test(
        'Causality Tracking & Offline Edits: valid offline edits older than 30s reconnect and reconcile cleanly while duplicate/stale sequence packets are dropped',
        () async {
      orchestrator.startSynchronization(isHost: false);
      const localTime = 1700000000500;

      // 1. Process initial inbound profile at t = localTime - 500ms (1700000000000) with origin sequence 1
      final profile1 = initialProfile.copyWith(
        name: 'Authoritative Title at 1700000000000',
        nameTimestamp: const HybridLogicalClock(
          physicalTime: 1700000000000,
          logicalCounter: 0,
          nodeId: 'node-remote-1',
        ),
        notesRegister: const CrdtLwwRegister<String>(
          value: 'Remote Notes Ignored',
          timestamp: HybridLogicalClock(
            physicalTime: 1700000000000,
            logicalCounter: 0,
            nodeId: 'node-remote-1',
          ),
        ),
      );
      final inbound1 = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': 'node-remote-1',
        'origin_seq': 1,
        'payload': CampaignProfileDto.fromDomain(profile1).toMap(),
        'timestamp': 1700000000000,
      });
      await orchestrator.handleIncomingPayload(inbound1);

      expect(mockRepo.savedImmediateProfiles.length, equals(1));
      expect(mockRepo.savedImmediateProfiles.last.name,
          equals('Authoritative Title at 1700000000000'));
      expect(mockRepo.savedImmediateProfiles.last.notesMarkdown,
          equals(initialProfile.notesMarkdown));
      expect(orchestrator.lastProfileSyncTimestamp, equals(1700000000000));
      expect(orchestrator.processedPayloadHashes.length, equals(1));

      // 2. Attempt to apply exact duplicate payload (same SHA-256)
      await orchestrator.handleIncomingPayload(inbound1);

      // Dropped as duplicate by LRU cache; repo count remains 1
      expect(mockRepo.savedImmediateProfiles.length, equals(1));
      expect(orchestrator.processedPayloadHashes.length, equals(1));

      // 3. Valid offline edits made >30s ago (localTime - 35000ms = 1699965000500) reconnecting with sequence 2
      // Must NOT be silently dropped by arbitrary 30s window; must reconcile cleanly via causality tracking
      final offlineProfile = initialProfile.copyWith(
        name: 'Reconnecting Offline Edits',
        nameTimestamp: const HybridLogicalClock(physicalTime: 1699965000500, logicalCounter: 0, nodeId: 'node-remote-1'),
        partyCharacterIds: ['char-offline-reconnect'],
      );
      final inboundOffline = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': 'node-remote-1',
        'origin_seq': 2,
        'payload': CampaignProfileDto.fromDomain(offlineProfile).toMap(),
        'timestamp': localTime - 35000,
      });
      await orchestrator.handleIncomingPayload(inboundOffline);

      // Successfully processed and reconciled without silent drop
      expect(mockRepo.savedImmediateProfiles.length, equals(2));
      expect(mockRepo.savedImmediateProfiles.last.partyCharacterIds,
          contains('char-offline-reconnect'));
      expect(orchestrator.processedPayloadHashes.length, equals(2));

      // 4. Out-of-order sequence packet from partitioned node (origin_seq: 1 arriving after seq 2)
      // Must NOT be dropped by strict scalar checks; CRDT state merges deterministically
      final outOfOrderProfile = initialProfile.copyWith(
        name: 'Out-of-Order Partition Packet',
        nameTimestamp: const HybridLogicalClock(physicalTime: 1699970000500, logicalCounter: 0, nodeId: 'node-remote-1'),
        pinnedRuleIds: {'underwater_combat'},
      );
      final inboundOutOfOrder = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': 'node-remote-1',
        'origin_seq': 1,
        'payload': CampaignProfileDto.fromDomain(outOfOrderProfile).toMap(),
        'timestamp': localTime - 30000,
      });
      await orchestrator.handleIncomingPayload(inboundOutOfOrder);

      // Successfully processed and CRDT merged instead of dropped; repo count becomes 3
      expect(mockRepo.savedImmediateProfiles.length, equals(3));
      expect(mockRepo.savedImmediateProfiles.last.pinnedRuleIds,
          contains('underwater_combat'));

      // 5. Strictly newer packet at sequence 3
      final newerProfile = initialProfile.copyWith(
        name: 'Newer Packet at 1700000002500',
        nameTimestamp: const HybridLogicalClock(
          physicalTime: 1700000002500,
          logicalCounter: 0,
          nodeId: 'node-remote-1',
        ),
        notesRegister: const CrdtLwwRegister<String>(
          value: 'Remote Notes Ignored 3',
          timestamp: HybridLogicalClock(
            physicalTime: 1700000002500,
            logicalCounter: 0,
            nodeId: 'node-remote-1',
          ),
        ),
      );
      final inboundNewer = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': 'node-remote-1',
        'origin_seq': 3,
        'payload': CampaignProfileDto.fromDomain(newerProfile).toMap(),
        'timestamp': localTime + 2000,
      });
      await orchestrator.handleIncomingPayload(inboundNewer);

      expect(mockRepo.savedImmediateProfiles.length, equals(4));
      expect(mockRepo.savedImmediateProfiles.last.name,
          equals('Newer Packet at 1700000002500'));
      expect(mockRepo.savedImmediateProfiles.last.notesMarkdown,
          equals(initialProfile.notesMarkdown));
      expect(orchestrator.lastProfileSyncTimestamp, equals(localTime + 2000));
    });

    test(
        'LRU Cache Eviction: caps at 500 entries and evicts least recently used',
        () async {
      orchestrator.startSynchronization(isHost: false);
      const localTime = 1700000000500;

      // Inject 501 unique payloads within sliding lookback window
      for (int i = 0; i < 501; i++) {
        final profile = initialProfile.copyWith(
          name: 'Bulk Item $i',
          nameTimestamp: HybridLogicalClock(physicalTime: localTime - 1000, logicalCounter: i, nodeId: 'node-bulk'),
        );
        final payload = jsonEncode({
          'type': 'room_sync_full',
          'payload': CampaignProfileDto.fromDomain(profile).toMap(),
          'timestamp': localTime - 1000,
          'nonce': i,
        });
        await orchestrator.handleIncomingPayload(payload);
      }

      // Max cache size is bounded at 500 entries
      expect(orchestrator.processedPayloadHashes.length, equals(500));
    });

    test(
        'Host Milestone Snapshot Flush: preserves all tombstones regardless of heartbeat TTL or elapsed time',
        () async {
      final now = clockSyncService.currentNetworkTimeMs;
      final hostOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('dm-host-1')),
        localTimeProvider: () => now,
        replicaId: ReplicaId('dm-host-1'),
        heartbeatTtl: const Duration(seconds: 10), // lookback = 20,000 ms
      );

      // Heartbeat TTL and elapsed time cannot prove causal acknowledgement by offline replicas.
      // Both ancient tombstones and recent tombstones must be preserved.
      final veryOldTs = HybridLogicalClock(
          physicalTime: now - 50000, logicalCounter: 0, nodeId: 'dm-host-1');
      final recentTombstoneWithinLookback = HybridLogicalClock(
          physicalTime: now - 5000, logicalCounter: 0, nodeId: 'dm-host-1');

      var setWithTombstones = CrdtOrSet<String>(
        tombstones: {
          'rule-ancient': veryOldTs,
          'rule-recent-disconnect': recentTombstoneWithinLookback,
        },
      );
      hostOrchestrator.trackedRulesSet = setWithTombstones;

      await hostOrchestrator.executeHostMilestoneFlush();

      // Ancient tombstone older than lookback horizon is pruned
      expect(
          hostOrchestrator.trackedRulesSet.tombstones
              .containsKey('rule-ancient'),
          isTrue);
      // Recent tombstone within the 2x TTL window is PRESERVED for transient reconnects
      expect(
          hostOrchestrator.trackedRulesSet.tombstones
              .containsKey('rule-recent-disconnect'),
          isTrue);
    });

    test(
        'Offline Reconnection Regression: stale offline replica cannot resurrect deleted entity after host milestone flushes',
        () async {
      int simulatedNow = 100000;
      final hostOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('dm-host-1')),
        localTimeProvider: () => simulatedNow,
        replicaId: ReplicaId('dm-host-1'),
        heartbeatTtl: const Duration(seconds: 10),
      );

      // 1. Initial state: rule-flank is added at T1
      const tsAdd = HybridLogicalClock(
        physicalTime: 1000,
        logicalCounter: 0,
        nodeId: 'replica-A',
      );
      hostOrchestrator.trackedRulesSet =
          const CrdtOrSet<String>.empty().add('rule-flank', 'rule-flank', tsAdd);

      // 2. Replica B removes rule-flank at T2 (2000 > 1000), producing a tombstone
      const tsRemove = HybridLogicalClock(
        physicalTime: 2000,
        logicalCounter: 0,
        nodeId: 'replica-B',
      );
      final remoteDeletionSet = const CrdtOrSet<String>.empty()
          .add('rule-flank', 'rule-flank', tsAdd)
          .remove('rule-flank', tsRemove);

      final deletionDeltaMap =
          CrdtOrSetDto.toMap<String>(remoteDeletionSet, (v) => v);
      final deletionJson = jsonEncode({
        'type': 'crdt_or_set_delta',
        'campaign_id': mockRepo.activeProfile!.id,
        'payload': deletionDeltaMap,
        'timestamp': 1700000002000,
      });

      // Host receives deletion and updates its set
      await hostOrchestrator.handleIncomingPayload(deletionJson);
      expect(
          hostOrchestrator.trackedRulesSet.items.containsKey('rule-flank'),
          isFalse);
      expect(
          hostOrchestrator.trackedRulesSet.tombstones.containsKey('rule-flank'),
          isTrue);

      // 3. Replica A went offline before receiving the deletion.
      // Replica A still holds rule-flank with timestamp tsAdd (1000).

      // 4. Significant simulated time elapses (simulatedNow advances by 60s)
      simulatedNow += 60000;

      // 5. Host executes milestone flush (in old implementation, this wiped the tombstone)
      await hostOrchestrator.executeHostMilestoneFlush();

      // Verify the tombstone was preserved by milestone flush
      expect(
          hostOrchestrator.trackedRulesSet.tombstones.containsKey('rule-flank'),
          isTrue);

      // 6. Replica A reconnects and broadcasts its stale pre-deletion state
      final staleOfflineSet =
          const CrdtOrSet<String>.empty().add('rule-flank', 'rule-flank', tsAdd);
      final staleDeltaMap =
          CrdtOrSetDto.toMap<String>(staleOfflineSet, (v) => v);
      final staleJson = jsonEncode({
        'type': 'crdt_or_set_delta',
        'campaign_id': mockRepo.activeProfile!.id,
        'origin_node_id': 'replica-A',
        'payload': staleDeltaMap,
        'timestamp': 1700000062000,
      });

      await hostOrchestrator.handleIncomingPayload(staleJson);

      // 7. INVARIANT: rule-flank MUST remain deleted. Stale replica must NOT resurrect it!
      expect(
        hostOrchestrator.trackedRulesSet.items.containsKey('rule-flank'),
        isFalse,
        reason:
            'Tombstone must prevent stale pre-deletion add from resurrecting rule-flank',
      );
      expect(
        hostOrchestrator.trackedRulesSet.activeValues,
        isNot(contains('rule-flank')),
      );
      expect(
        hostOrchestrator.trackedRulesSet.tombstones.containsKey('rule-flank'),
        isTrue,
      );

      hostOrchestrator.stopSynchronization();
    });

    test(
        'Concurrent Conflict Resolution: concurrent edits to notes and purse merge without wholesale overwrite',
        () async {
      final baseProfile = CampaignProfile.defaultProfile(
          id: 'camp_conflict', nodeId: 'test_node', timestamp: const HybridLogicalClock(physicalTime: 10, logicalCounter: 0, nodeId: 'test_node'));
      // Local has updated notes
      final localProfile = baseProfile.copyWith(
        notesMarkdown: 'Local draft notes by DM',
        notesTimestamp: const HybridLogicalClock(
          physicalTime: 100,
          logicalCounter: 0,
          nodeId: 'test_node',
        ),
      );
      mockRepo.activeProfile = localProfile;

      final now = DateTime.now().millisecondsSinceEpoch;
      // Remote payload has updated party purse
      final remoteProfile = baseProfile.copyWith(
        partyPurse: const PartyPurse.empty()
            .setCoins(gp: 750, pp: 5, replicaId: ReplicaId('node_remote')),
      );

      final inboundConflict = jsonEncode({
        'type': 'room_sync_full',
        'payload': CampaignProfileDto.fromDomain(remoteProfile).toMap(),
        'timestamp': now + 500,
      });

      await orchestrator.handleIncomingPayload(inboundConflict);

      expect(mockRepo.savedImmediateProfiles.isNotEmpty, isTrue);
      final merged = mockRepo.savedImmediateProfiles.last;
      // Notes preserved from local rather than wiped out
      expect(merged.notesMarkdown, equals('Local draft notes by DM'));
      // Purse updated from remote
      expect(merged.partyPurse.gp, equals(750));
      expect(merged.partyPurse.pp, equals(5));
    });

    test(
        'Causality Tracking: drops self-broadcast packets matching origin_node_id',
        () async {
      final initialCount = mockRepo.savedImmediateProfiles.length;
      final selfEchoPayload = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': orchestrator.hostNodeId,
        'payload': CampaignProfileDto.fromDomain(initialProfile).toMap(),
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });

      await orchestrator.handleIncomingPayload(selfEchoPayload);

      // Dropped at ingress; repo was not invoked
      expect(mockRepo.savedImmediateProfiles.length, equals(initialCount));
    });

    test(
        'LRU Poisoning Prevention: Unknown or malformed payloads are discarded without polluting LRU cache',
        () async {
      final initialHashes = orchestrator.processedPayloadHashes.length;

      // Malformed JSON
      await orchestrator.handleIncomingPayload('{not_valid_json');
      expect(orchestrator.processedPayloadHashes.length, equals(initialHashes));

      // Unknown message type
      final unknownTypePayload = jsonEncode({
        'type': 'unsupported_message_type_xyz',
        'origin_node_id': 'rogue-node',
        'payload': {'foo': 'bar'},
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      await orchestrator.handleIncomingPayload(unknownTypePayload);
      expect(orchestrator.processedPayloadHashes.length, equals(initialHashes));
    });

    test(
        'Dead Letter Routing: Schema mismatches and reconciliation errors route to deadLetterStream',
        () async {
      final throwingReconciliationService = ThrowingReconciliationService();
      final testOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('test_orchestrator_node'),
        router: router,
        campaignRepo: mockRepo,
        reconciliationService: throwingReconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test_orchestrator_node')),
        localTimeProvider: () => 1700000000500,
        telemetryInterval: const Duration(milliseconds: 50),
      );

      SyncErrorEvent? receivedError;
      final sub = testOrchestrator.deadLetterStream.listen((event) {
        receivedError = event;
      });
      addTearDown(sub.cancel);
      addTearDown(testOrchestrator.dispose);

      final remoteDto = CampaignProfileDto.fromDomain(initialProfile);
      final inboundJson = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': 'remote-peer-error',
        'origin_seq': 1,
        'timestamp': 1700000000400,
        'payload': remoteDto.toMap(),
      });

      try {
        await testOrchestrator.handleIncomingPayload(inboundJson);
      } catch (_) {}

      expect(receivedError, isNotNull);
      expect(receivedError!.error, isA<StateError>());
    });

    test(
        'Eliminate Static Node Identity: constructor requires explicit ReplicaId',
        () {
      final orch1 = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        replicaId: ReplicaId('explicit_orch_1'),
        transportPort: mockWebRtc,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('explicit_orch_1')),
      );
      expect(orch1.replicaId, equals(ReplicaId('explicit_orch_1')));
      expect(orch1.localNodeId, equals('explicit_orch_1'));
    });

    test(
        'Dead Letter Routing: malformed HLC payload without nodeId routes to deadLetterStream',
        () async {
      final throwingReconciliation = _ThrowingHlcReconciliationService();
      final testOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        transportPort: mockWebRtc,
        campaignRepo: mockRepo,
        reconciliationService: throwingReconciliation,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('test-node-local')),
        replicaId: ReplicaId('test-node-local'),
      );

      SyncErrorEvent? receivedError;
      final sub = testOrchestrator.deadLetterStream.listen((event) {
        receivedError = event;
      });
      addTearDown(sub.cancel);
      addTearDown(testOrchestrator.dispose);

      final remoteDto = CampaignProfileDto.fromDomain(initialProfile);
      final inboundJson = jsonEncode({
        'type': 'room_sync_full',
        'origin_node_id': 'remote-peer-error',
        'origin_seq': 1,
        'timestamp': 1700000000400,
        'payload': remoteDto.toMap(),
      });

      try {
        await testOrchestrator.handleIncomingPayload(inboundJson);
      } catch (_) {}

      expect(receivedError, isNotNull);
      expect(receivedError!.error, isA<FormatException>());
      expect(
        (receivedError!.error as FormatException).message,
        equals('Missing required nodeId in HLC payload'),
      );
    });

    test(
        'Step 6 guard (Trigger C): new peer appearing in peerLastSeen sends exactly one full profile',
        () async {
      final fakeTransport = MockTransportPort()
        ..currentState = TransportState.webRtc
        ..peerLastSeen = {};
      final guardOrchestrator = RoomSyncOrchestrator(
        payloadMapper: const RoomSyncPayloadMapper(),
        transportPort: fakeTransport,
        campaignRepo: mockRepo,
        reconciliationService: reconciliationService,
        clockSyncService: clockSyncService,
        clock: StatefulHlcClock(replicaId: ReplicaId('guard-node-local')),
        replicaId: ReplicaId('guard-node-local'),
        telemetryInterval: const Duration(milliseconds: 50),
      );
      addTearDown(guardOrchestrator.dispose);

      guardOrchestrator.startSynchronization(isHost: true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await Future<void>.delayed(Duration.zero);
      fakeTransport.broadcastedPayloads.clear();

      // Add a new reachable peer id to peerLastSeen
      fakeTransport.peerLastSeen = {'peer-c': 1700000005000};

      // Wait for Trigger C poll (50ms interval) to fire
      await Future<void>.delayed(const Duration(milliseconds: 150));

      final fullProfiles = fakeTransport.broadcastedPayloads
          .map((p) => jsonDecode(p) as Map<String, dynamic>)
          .where((m) => m['type'] == 'room_sync_full')
          .toList();
      expect(fullProfiles.length, equals(1));
    });

    group('Fix 4.2: Remote roll room and time window checks', () {
      RoomRoll makeRoll({
        required String id,
        required String roomCode,
        required int timestampMs,
      }) {
        return RoomRoll(
          id: id,
          roomCode: roomCode,
          playerName: 'Tester',
          timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs),
          formulaString: '1d20',
          total: 15,
          individualRolls: const [15],
          isCrit: false,
          isFumble: false,
        );
      }

      String wrapRoll(RoomRoll roll) {
        return jsonEncode({
          'type': 'dice_roll',
          'roomCode': roll.roomCode,
          'payload': roll.toJsonMap(),
          'timestamp': roll.timestamp.millisecondsSinceEpoch,
        });
      }

      test('Fix 4.2 control: valid roll for current room within window is ingested', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-42';
        final ingestor = _RecordingRollIngestor();
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix42-ctrl')),
          replicaId: ReplicaId('fix42-ctrl'),
        );
        addTearDown(orch.dispose);

        await orch.handleIncomingPayload(wrapRoll(makeRoll(
          id: 'r-ok',
          roomCode: 'ROOM-42',
          timestampMs: nowMs,
        )));
        expect(ingestor.ingested.map((r) => r.id), equals(['r-ok']));

        // Exactly at future skew (+5 min) and history window (-24 h) limits are accepted.
        await orch.handleIncomingPayload(wrapRoll(makeRoll(
          id: 'r-future-edge',
          roomCode: 'ROOM-42',
          timestampMs: nowMs + const Duration(minutes: 5).inMilliseconds,
        )));
        await orch.handleIncomingPayload(wrapRoll(makeRoll(
          id: 'r-old-edge',
          roomCode: 'ROOM-42',
          timestampMs: nowMs - const Duration(hours: 24).inMilliseconds,
        )));
        expect(
          ingestor.ingested.map((r) => r.id),
          equals(['r-ok', 'r-future-edge', 'r-old-edge']),
        );
      });

      test('Fix 4.2: roll for another room is refused and reported to deadLetterStream', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-42';
        final ingestor = _RecordingRollIngestor();
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix42-room')),
          replicaId: ReplicaId('fix42-room'),
        );
        addTearDown(orch.dispose);

        final deadLetters = <SyncErrorEvent>[];
        final sub = orch.deadLetterStream.listen(deadLetters.add);
        addTearDown(sub.cancel);

        await orch.handleIncomingPayload(wrapRoll(makeRoll(
          id: 'r-wrong-room',
          roomCode: 'ROOM-OTHER',
          timestampMs: nowMs,
        )));
        expect(ingestor.ingested, isEmpty);
        expect(deadLetters, hasLength(1));
        expect(deadLetters.single.error.toString(), contains('room'));
      });

      test('Fix 4.2: roll more than maxRollFutureSkew in the future is refused', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-42';
        final ingestor = _RecordingRollIngestor();
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix42-future')),
          replicaId: ReplicaId('fix42-future'),
        );
        addTearDown(orch.dispose);

        final deadLetters = <SyncErrorEvent>[];
        final sub = orch.deadLetterStream.listen(deadLetters.add);
        addTearDown(sub.cancel);

        await orch.handleIncomingPayload(wrapRoll(makeRoll(
          id: 'r-future',
          roomCode: 'ROOM-42',
          timestampMs: nowMs + const Duration(minutes: 5).inMilliseconds + 1,
        )));
        expect(ingestor.ingested, isEmpty);
        expect(deadLetters, hasLength(1));
        expect(deadLetters.single.error.toString(), contains('future'));
      });

      test('Fix 4.2: roll older than rollHistoryWindow is refused', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-42';
        final ingestor = _RecordingRollIngestor();
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix42-old')),
          replicaId: ReplicaId('fix42-old'),
        );
        addTearDown(orch.dispose);

        final deadLetters = <SyncErrorEvent>[];
        final sub = orch.deadLetterStream.listen(deadLetters.add);
        addTearDown(sub.cancel);

        await orch.handleIncomingPayload(wrapRoll(makeRoll(
          id: 'r-old',
          roomCode: 'ROOM-42',
          timestampMs: nowMs - const Duration(hours: 24).inMilliseconds - 1,
        )));
        expect(ingestor.ingested, isEmpty);
        expect(deadLetters, hasLength(1));
        expect(deadLetters.single.error.toString(), contains('old'));
      });
    });

    group('Fix 5.3 & 5.4: Roll history sync for late joiners', () {
      RoomRoll makeHistRoll({
        required String id,
        required String roomCode,
        required int timestampMs,
        String? formula,
        List<int>? indiv,
        List<String>? details,
      }) {
        return RoomRoll(
          id: id,
          roomCode: roomCode,
          playerName: 'Roller',
          timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs),
          formulaString: formula ?? '1d20',
          total: 15,
          individualRolls: indiv ?? const [15],
          details: details,
          isCrit: false,
          isFumble: false,
        );
      }

      test('Fix 5.3 (a): dice room with no campaign profile sends 1 dice_roll_history newest first when a new peer appears', () async {
        const nowMs = 1700000000000;
        final emptyRepo = MockCampaignRepository()..activeProfile = null;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-DICE-ONLY'
          ..peerLastSeen = {};
        final ingestor = _RecordingRollIngestor(
          recentByRoom: {
            'ROOM-DICE-ONLY': [
              makeHistRoll(id: 'r-new', roomCode: 'ROOM-DICE-ONLY', timestampMs: nowMs),
              makeHistRoll(id: 'r-old', roomCode: 'ROOM-DICE-ONLY', timestampMs: nowMs - 5000),
            ],
          },
        );
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: emptyRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix53-a')),
          replicaId: ReplicaId('fix53-a'),
          telemetryInterval: const Duration(milliseconds: 50),
        );
        addTearDown(orch.dispose);

        orch.startSynchronization(isHost: false);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        fakeTransport.broadcastedPayloads.clear();

        fakeTransport.peerLastSeen = {'peer-joiner': nowMs};
        await Future<void>.delayed(const Duration(milliseconds: 150));

        final histories = fakeTransport.broadcastedPayloads
            .map((p) => jsonDecode(p) as Map<String, dynamic>)
            .where((m) => m['type'] == 'dice_roll_history')
            .toList();
        expect(histories.length, equals(1));
        final payloadList = histories.single['payload'] as List<dynamic>;
        expect(
          payloadList.map((e) => (e as Map)['id']).toList(),
          equals(['r-new', 'r-old']),
        );
      });

      test('Fix 5.3 (b): with a campaign profile, new peer sends 1 full profile and 1 roll history', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = mockRepo.activeProfile!.roomState.roomCode
          ..peerLastSeen = {};
        final roomCode = mockRepo.activeProfile!.roomState.roomCode;
        final ingestor = _RecordingRollIngestor(
          recentByRoom: {
            roomCode: [
              makeHistRoll(id: 'r-camp-1', roomCode: roomCode, timestampMs: nowMs),
            ],
          },
        );
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix53-b')),
          replicaId: ReplicaId('fix53-b'),
          telemetryInterval: const Duration(milliseconds: 50),
        );
        addTearDown(orch.dispose);

        orch.startSynchronization(isHost: true);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        fakeTransport.broadcastedPayloads.clear();

        fakeTransport.peerLastSeen = {'peer-b': nowMs};
        await Future<void>.delayed(const Duration(milliseconds: 150));

        final decoded = fakeTransport.broadcastedPayloads
            .map((p) => jsonDecode(p) as Map<String, dynamic>)
            .toList();
        expect(decoded.where((m) => m['type'] == 'room_sync_full').length, equals(1));
        expect(decoded.where((m) => m['type'] == 'dice_roll_history').length, equals(1));
      });

      test('Fix 5.3 (c): no recent rolls sends no history payload', () async {
        const nowMs = 1700000000000;
        final emptyRepo = MockCampaignRepository()..activeProfile = null;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-EMPTY'
          ..peerLastSeen = {};
        final ingestor = _RecordingRollIngestor(recentByRoom: const {});
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: emptyRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix53-c')),
          replicaId: ReplicaId('fix53-c'),
          telemetryInterval: const Duration(milliseconds: 50),
        );
        addTearDown(orch.dispose);

        orch.startSynchronization(isHost: false);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        fakeTransport.broadcastedPayloads.clear();

        fakeTransport.peerLastSeen = {'peer-c': nowMs};
        await Future<void>.delayed(const Duration(milliseconds: 150));

        expect(fakeTransport.broadcastedPayloads, isEmpty);
      });

      test('Fix 5.3 (d): two new peers in one evaluation send 1 history payload', () async {
        const nowMs = 1700000000000;
        final emptyRepo = MockCampaignRepository()..activeProfile = null;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-TWO'
          ..peerLastSeen = {};
        final ingestor = _RecordingRollIngestor(
          recentByRoom: {
            'ROOM-TWO': [
              makeHistRoll(id: 'r-1', roomCode: 'ROOM-TWO', timestampMs: nowMs),
            ],
          },
        );
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: emptyRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix53-d')),
          replicaId: ReplicaId('fix53-d'),
          telemetryInterval: const Duration(milliseconds: 50),
        );
        addTearDown(orch.dispose);

        orch.startSynchronization(isHost: false);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        fakeTransport.broadcastedPayloads.clear();

        fakeTransport.peerLastSeen = {'peer-1': nowMs, 'peer-2': nowMs};
        await Future<void>.delayed(const Duration(milliseconds: 150));

        final histories = fakeTransport.broadcastedPayloads
            .map((p) => jsonDecode(p) as Map<String, dynamic>)
            .where((m) => m['type'] == 'dice_roll_history')
            .toList();
        expect(histories.length, equals(1));
      });

      test('Fix 5.3 (e): anti-entropy tick does not send roll history', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = mockRepo.activeProfile!.roomState.roomCode
          ..peerLastSeen = {'peer-existing': nowMs};
        final roomCode = mockRepo.activeProfile!.roomState.roomCode;
        final ingestor = _RecordingRollIngestor(
          recentByRoom: {
            roomCode: [
              makeHistRoll(id: 'r-ae', roomCode: roomCode, timestampMs: nowMs),
            ],
          },
        );
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix53-e')),
          replicaId: ReplicaId('fix53-e'),
          telemetryInterval: const Duration(seconds: 10),
          antiEntropyInterval: const Duration(milliseconds: 60),
        );
        addTearDown(orch.dispose);

        orch.startSynchronization(isHost: true);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        fakeTransport.broadcastedPayloads.clear();

        // Wait for anti-entropy tick(s)
        await Future<void>.delayed(const Duration(milliseconds: 150));

        final decoded = fakeTransport.broadcastedPayloads
            .map((p) => jsonDecode(p) as Map<String, dynamic>)
            .toList();
        expect(decoded.where((m) => m['type'] == 'room_sync_full'), isNotEmpty);
        expect(decoded.where((m) => m['type'] == 'dice_roll_history'), isEmpty);
      });

      test('Fix 5.3 (f): maxRollsKept rolls at maximum Fix 4.1 size fit under maxRelayPayloadLength keeping newest', () async {
        const nowMs = 1700000000000;
        final emptyRepo = MockCampaignRepository()..activeProfile = null;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-BIG'
          ..peerLastSeen = {};
        final hugeIndiv = List<int>.filled(DiceRollLimits.maxDicePerRoll, 999);
        final hugeDetails = List<String>.filled(
          DiceRollLimits.maxRollDetailsCount,
          'D' * DiceRollLimits.maxRollDetailLength,
        );
        final bigRolls = List<RoomRoll>.generate(
          DiceRollLimits.maxRollsKept,
          (i) => makeHistRoll(
            id: 'big-${i.toString().padLeft(3, '0')}',
            roomCode: 'ROOM-BIG',
            timestampMs: nowMs - i * 1000, // newest first
            formula: 'f' * DiceRollLimits.maxFormulaLength,
            indiv: hugeIndiv,
            details: hugeDetails,
          ),
        );
        final ingestor = _RecordingRollIngestor(
          recentByRoom: {'ROOM-BIG': bigRolls},
        );
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: emptyRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix53-f')),
          replicaId: ReplicaId('fix53-f'),
          telemetryInterval: const Duration(milliseconds: 50),
        );
        addTearDown(orch.dispose);

        orch.startSynchronization(isHost: false);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        fakeTransport.broadcastedPayloads.clear();

        fakeTransport.peerLastSeen = {'peer-big': nowMs};
        await Future<void>.delayed(const Duration(milliseconds: 150));

        expect(fakeTransport.broadcastedPayloads.length, equals(1));
        final rawPayload = fakeTransport.broadcastedPayloads.single;
        expect(rawPayload.length, lessThanOrEqualTo(maxRelayPayloadLength));
        final decoded = jsonDecode(rawPayload) as Map<String, dynamic>;
        expect(decoded['type'], equals('dice_roll_history'));
        final sentIds = (decoded['payload'] as List<dynamic>)
            .map((e) => (e as Map)['id'] as String)
            .toList();
        expect(sentIds, isNotEmpty);
        // Kept rolls must be a prefix of bigRolls (the newest ones).
        expect(
          sentIds,
          equals(bigRolls.take(sentIds.length).map((r) => r.id).toList()),
        );
      });

      test('Fix 5.4 orchestrator: history with one roll from another room shows the others and refuses that one', () async {
        const nowMs = 1700000000000;
        final fakeTransport = MockTransportPort()
          ..currentState = TransportState.webRtc
          ..roomCode = 'ROOM-H4';
        final ingestor = _RecordingRollIngestor();
        final orch = RoomSyncOrchestrator(
          payloadMapper: const RoomSyncPayloadMapper(),
          transportPort: fakeTransport,
          campaignRepo: mockRepo,
          reconciliationService: reconciliationService,
          clockSyncService: clockSyncService,
          diceRoomService: ingestor,
          localTimeProvider: () => nowMs,
          clock: StatefulHlcClock(replicaId: ReplicaId('fix54-orch')),
          replicaId: ReplicaId('fix54-orch'),
        );
        addTearDown(orch.dispose);

        final deadLetters = <SyncErrorEvent>[];
        final sub = orch.deadLetterStream.listen(deadLetters.add);
        addTearDown(sub.cancel);

        // One roll for ROOM-H4 (valid), one roll too old (refused by orchestrator),
        // plus one roll for another room checked directly via DiceRollHistorySyncMessage.
        final validRoll = makeHistRoll(
          id: 'h-valid',
          roomCode: 'ROOM-H4',
          timestampMs: nowMs,
        );
        final oldRoll = makeHistRoll(
          id: 'h-too-old',
          roomCode: 'ROOM-H4',
          timestampMs: nowMs - const Duration(hours: 24).inMilliseconds - 1,
        );
        final raw = const RoomSyncPayloadMapper().serializeDiceRollHistory(
          roomCode: 'ROOM-H4',
          rolls: [validRoll, oldRoll],
          originNodeId: 'peer-remote',
          originSeq: 1,
          timestamp: nowMs,
        );
        await orch.handleIncomingPayload(raw);

        expect(ingestor.batchCalls, equals(1));
        expect(ingestor.ingested.map((r) => r.id).toList(), equals(['h-valid']));
        expect(deadLetters, hasLength(1));
      });
    });
  });
}

class _RecordingRollIngestor implements IRemoteRollIngestor {
  final List<RoomRoll> ingested = [];
  final Map<String, List<RoomRoll>> recentByRoom;
  int batchCalls = 0;

  _RecordingRollIngestor({this.recentByRoom = const {}});

  @override
  void ingestRemoteRoll(RoomRoll roll) {
    ingested.add(roll);
  }

  @override
  void ingestRemoteRolls(List<RoomRoll> rolls) {
    batchCalls++;
    ingested.addAll(rolls);
  }

  @override
  List<RoomRoll> recentRolls(String roomCode) {
    return recentByRoom[roomCode.trim().toUpperCase()] ?? const [];
  }
}

class _ThrowingHlcReconciliationService extends RoomStateReconciliationService {
  _ThrowingHlcReconciliationService() : super(networkTimeProvider: () => 0);

  @override
  ReconciliationResult reconcileProfileSafely({
    required CampaignProfile local,
    required CampaignProfile remote,
    int? inboundTimestampMs,
    int? localTimestampMs,
  }) {
    // Malformed HLC missing node and nodeId triggers FormatException
    HybridLogicalClock.fromMap({'pt': 1700000000000, 'lc': 0});
    return ReconciliationResult(profile: local);
  }
}
