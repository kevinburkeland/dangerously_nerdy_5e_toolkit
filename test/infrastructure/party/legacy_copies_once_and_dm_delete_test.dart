import 'package:dangerously_nerdy_5e_toolkit/application/ports/legacy_copies_marker_store.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/ports/log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_room_lobby.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/crypto_utils.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

class _InMemoryMarkerStore implements ILegacyCopiesMarkerStore {
  final Set<String> doneRooms = {};
  final List<String> markDoneCalls = [];
  void Function(String roomCode)? onMarkDone;

  @override
  Future<bool> isDone(String roomCode) async =>
      doneRooms.contains(roomCode.trim().toUpperCase());

  @override
  Future<void> markDone(String roomCode) async {
    final clean = roomCode.trim().toUpperCase();
    doneRooms.add(clean);
    markDoneCalls.add(clean);
    onMarkDone?.call(clean);
  }
}

class _CapturingLogSink implements LogSink {
  final List<String> nonFatalReasons = [];

  @override
  void info(String sanitizedMessage) {}

  @override
  void warning(String sanitizedMessage, [Object? error]) {}

  @override
  void nonFatal(
    Object? exception,
    StackTrace? stackTrace, {
    required String sanitizedReason,
  }) {
    nonFatalReasons.add(sanitizedReason);
  }

  @override
  void fatal(
    Object? exception,
    StackTrace stackTrace, {
    required String sanitizedReason,
  }) {}
}

class _RecordingOrderCampaignRepo implements ICampaignRepository {
  final LocalCampaignRepository inner;
  final List<String> callOrder;
  int updateProfileCalls = 0;

  _RecordingOrderCampaignRepo(this.inner, this.callOrder);

  @override
  String? get activeProfileId => inner.activeProfileId;

  @override
  CampaignProfile? get activeProfile => inner.activeProfile;

  @override
  List<CampaignProfile> get allProfiles => inner.allProfiles;

  @override
  Future<List<CampaignProfile>> loadAllProfiles() => inner.loadAllProfiles();

  @override
  Future<CampaignProfile?> getProfile(String id) => inner.getProfile(id);

  @override
  Future<CampaignProfile?> getActiveProfile() => inner.getActiveProfile();

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) {
    updateProfileCalls++;
    callOrder.add('updateProfile');
    return inner.updateProfile(id, transform);
  }

  @override
  Future<void> putProfile(CampaignProfile profile) => inner.putProfile(profile);

  @override
  Future<void> deleteProfile(String id) => inner.deleteProfile(id);

  @override
  Future<void> setActiveProfileId(String id) => inner.setActiveProfileId(id);

  @override
  Stream<CampaignProfile?> watchActiveProfile() => inner.watchActiveProfile();

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => inner.watchAllProfiles();
}

class _CountingLegacyPort extends RecordingRoomDocumentPort {
  int legacyLootReadCalls = 0;
  int legacyEventReadCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> getLegacyLootDocuments({
    required String roomCode,
  }) {
    legacyLootReadCalls++;
    return super.getLegacyLootDocuments(roomCode: roomCode);
  }

  @override
  Future<List<Map<String, dynamic>>> getLegacyEventDocuments({
    required String roomCode,
    required int limit,
  }) {
    legacyEventReadCalls++;
    return super.getLegacyEventDocuments(roomCode: roomCode, limit: limit);
  }
}

List<Map<String, dynamic>> _twoOldLootDocs() => [
      {
        'id': 'old_loot_1',
        'name': 'Silver Ring',
        'category': 'gem',
        'count': 1,
        'gpValue': 25.0,
        'isIdentified': true,
        'requiresAttunement': false,
        'isAttuned': false,
        'isArchived': false,
        'createdAt': '2026-10-01T12:00:00.000Z',
        'expiresAt': '2027-10-01T12:00:00.000Z',
      },
      {
        'id': 'old_loot_2',
        'name': 'Azurite',
        'category': 'gem',
        'count': 2,
        'gpValue': 10.0,
        'isIdentified': true,
        'requiresAttunement': false,
        'isAttuned': false,
        'isArchived': false,
        'createdAt': '2026-10-02T12:00:00.000Z',
        'expiresAt': '2027-10-02T12:00:00.000Z',
      },
    ];

List<Map<String, dynamic>> _twoOldEventDocs(String roomCode) => [
      {
        'id': 'old_evt_1',
        'roomCode': roomCode,
        'type': 'lootAdded',
        'playerName': 'DM',
        'details': 'Added Silver Ring',
        'timestamp': '2026-10-01T12:01:00.000Z',
      },
      {
        'id': 'old_evt_2',
        'roomCode': roomCode,
        'type': 'lootAdded',
        'playerName': 'DM',
        'details': 'Added Azurite',
        'timestamp': '2026-10-02T12:01:00.000Z',
      },
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late LocalCampaignRepository localRepo;
  late _RecordingOrderCampaignRepo recordingRepo;
  late LocalCharacterRepository charRepo;
  late _CountingLegacyPort fakePort;
  late _InMemoryMarkerStore markerStore;
  late CampaignRegistryService registry;
  late _CapturingLogSink logSink;
  late ReplicaId replica;
  late StatefulHlcClock clock;
  late List<String> callOrder;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    callOrder = [];
    replica = ReplicaId('step5_once_replica');
    clock = StatefulHlcClock(replicaId: replica);
    charRepo = LocalCharacterRepository();
    localRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: charRepo,
    );
    recordingRepo = _RecordingOrderCampaignRepo(localRepo, callOrder);
    fakePort = _CountingLegacyPort();
    markerStore = _InMemoryMarkerStore();
    registry = CampaignRegistryService.newInstance();
    logSink = _CapturingLogSink();
    LoggingService.installSink(logSink);
    sl.registerSingleton<ICampaignRepository>(recordingRepo);
    sl.registerSingleton<ICharacterRepository<Character>>(charRepo);
    sl.registerSingleton<IRoomDocumentPort>(fakePort);
    sl.registerSingleton<ILegacyCopiesMarkerStore>(markerStore);
    configureTestServices(
      repository: recordingRepo,
      replicaId: replica,
      clock: clock,
    );
  });

  tearDown(() async {
    localRepo.dispose();
    PartyRoomService.resetCustomInstanceForTesting();
    resetTestServices();
    sl.reset();
    await harness.tearDown();
  });

  PartyRoomService makeService() => PartyRoomService.newInstance(
        replicaId: replica,
        clock: clock,
        nowMsProvider: () =>
            DateTime.utc(2026, 12, 10, 12, 0, 0).millisecondsSinceEpoch,
        roomDocumentPort: fakePort,
        legacyMarkerStore: markerStore,
        registry: registry,
        diceRoomService: createBoundTestDiceRoomService(),
      );

  Future<void> triggerStreamSession(
    PartyRoomService service,
    String roomCode,
  ) async {
    service.setFirebaseAvailableForTesting(true);
    try {
      service.streamSession(roomCode);
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }

  group('Fix 5.1: each device reads old copies at most once', () {
    test('new service instance over same marker store makes 0 legacy reads',
        () async {
      const roomCode = 'ROOM-ONCE1';
      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Once Campaign',
        playerName: 'Player One',
      );

      await triggerStreamSession(service1, roomCode);
      expect(fakePort.legacyLootReadCalls, 1);
      expect(await markerStore.isDone(roomCode), isTrue);

      final service2 = makeService();
      await triggerStreamSession(service2, roomCode);
      expect(fakePort.legacyLootReadCalls, 1);
      expect(fakePort.legacyEventReadCalls, 1);
    });

    test('read failure leaves no marker and new service instance reads again',
        () async {
      const roomCode = 'ROOM-ERR1';
      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Retry Campaign',
        playerName: 'Player Retry',
      );

      fakePort.shouldThrowOnLegacyRead = StateError('transient read failure');
      await triggerStreamSession(service1, roomCode);
      expect(fakePort.legacyLootReadCalls, 1);
      expect(await markerStore.isDone(roomCode), isFalse);

      // Next run succeeds
      fakePort.shouldThrowOnLegacyRead = null;
      final service2 = makeService();
      await triggerStreamSession(service2, roomCode);
      expect(fakePort.legacyLootReadCalls, 2);
      expect(await markerStore.isDone(roomCode), isTrue);
    });
  });

  group('Fix 5.2: DM device deletes old copies with host proof after import', () {
    test(
        '(a) DM device runs updateProfile, then one deleteLegacyRoomCopies, then marker; new instance makes 0 reads and 0 deletes',
        () async {
      const roomCode = 'ROOM-DM1';
      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      final session = await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'DM Campaign',
        playerName: 'DM Host',
      );
      final profile = (await localRepo.loadAllProfiles()).firstWhere(
        (p) => p.roomState.roomCode.toUpperCase() == session.roomCode,
      );

      fakePort.roomDataByCode[roomCode] = {
        'roomCode': roomCode,
        'campaignName': 'DM Campaign',
        'hostKeyHash': session.hostKeyHash,
      };
      fakePort.legacyLootDocs[roomCode] = _twoOldLootDocs();
      fakePort.legacyEventDocs[roomCode] = _twoOldEventDocs(roomCode);
      callOrder.clear();
      fakePort.onDeleteLegacyRoomCopies = (_, _) => callOrder.add('delete');
      markerStore.onMarkDone = (_) => callOrder.add('markDone');

      await triggerStreamSession(service1, roomCode);

      expect(fakePort.deleteLegacyRoomCopiesCalls, hasLength(1));
      expect(callOrder, equals(['updateProfile', 'delete', 'markDone']));
      final updated = (await localRepo.getProfile(profile.id))!;
      expect(updated.partyLootItemOf('old_loot_1'), isNotNull);
      expect(updated.partyLootItemOf('old_loot_2'), isNotNull);
      expect(
        updated.changeLog.map((e) => e.id),
        containsAll(['old_evt_1', 'old_evt_2']),
      );

      // New service instance makes 0 reads and 0 deletes
      final service2 = makeService();
      await triggerStreamSession(service2, roomCode);
      expect(fakePort.legacyLootReadCalls, 1);
      expect(fakePort.deleteLegacyRoomCopiesCalls, hasLength(1));
    });

    test('(b) player device imports, makes 0 deleteLegacyRoomCopies calls, and sets marker',
        () async {
      const roomCode = 'ROOM-PLR1';
      const dmHostKey = 'dm-secret-host-key-1234';
      final dmHostHash = CryptoUtils.sha256Hex(dmHostKey);

      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Player View Campaign',
        playerName: 'Player Two',
      );
      // Replace membership with player (no hostKey) and seed room doc with DM's hostKeyHash
      await registry.saveMembership(
        CampaignMembership(
          roomCode: roomCode,
          campaignName: 'Player View Campaign',
          hostKey: null,
          lastPlayed: DateTime.utc(2026, 12, 9),
        ),
      );
      fakePort.roomDataByCode[roomCode] = {
        'roomCode': roomCode,
        'campaignName': 'Player View Campaign',
        'hostKeyHash': dmHostHash,
      };
      fakePort.legacyLootDocs[roomCode] = _twoOldLootDocs();
      fakePort.legacyEventDocs[roomCode] = _twoOldEventDocs(roomCode);

      await triggerStreamSession(service1, roomCode);

      expect(fakePort.deleteLegacyRoomCopiesCalls, isEmpty);
      expect(await markerStore.isDone(roomCode), isTrue);
    });

    test('(c) import read throws -> 0 delete calls and no marker', () async {
      const roomCode = 'ROOM-READERR';
      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Read Fail DM',
        playerName: 'DM Host',
      );
      fakePort.shouldThrowOnLegacyRead = StateError('network down');

      await triggerStreamSession(service1, roomCode);

      expect(fakePort.deleteLegacyRoomCopiesCalls, isEmpty);
      expect(await markerStore.isDone(roomCode), isFalse);
    });

    test(
        '(d) delete throws UnauthorizedHostActionException -> logged once, no marker; new instance reads, imports nothing new, and retries delete',
        () async {
      const roomCode = 'ROOM-UNAUTH';
      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      final session = await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Unauth Delete DM',
        playerName: 'DM Host',
      );
      fakePort.roomDataByCode[roomCode] = {
        'roomCode': roomCode,
        'campaignName': 'Unauth Delete DM',
        'hostKeyHash': session.hostKeyHash,
      };
      fakePort.legacyLootDocs[roomCode] = _twoOldLootDocs();
      fakePort.legacyEventDocs[roomCode] = _twoOldEventDocs(roomCode);
      fakePort.shouldThrowOnLegacyDelete =
          UnauthorizedHostActionException('rules not deployed yet');
      logSink.nonFatalReasons.clear();

      await triggerStreamSession(service1, roomCode);

      expect(fakePort.deleteLegacyRoomCopiesCalls, hasLength(1));
      expect(await markerStore.isDone(roomCode), isFalse);
      final cleanupLogs = logSink.nonFatalReasons
          .where((r) => r.contains('cleanup failed'))
          .toList();
      expect(cleanupLogs, hasLength(1));

      // Next instance: rules are live -> reads, imports nothing new (0 updateProfile calls), retries delete, sets marker
      fakePort.shouldThrowOnLegacyDelete = null;
      final updatesBeforeSecond = recordingRepo.updateProfileCalls;
      final service2 = makeService();
      await triggerStreamSession(service2, roomCode);

      expect(fakePort.legacyLootReadCalls, 2);
      expect(recordingRepo.updateProfileCalls, updatesBeforeSecond);
      expect(fakePort.deleteLegacyRoomCopiesCalls, hasLength(2));
      expect(await markerStore.isDone(roomCode), isTrue);
    });

    test('(e) room with no hostKeyHash -> 0 delete calls', () async {
      const roomCode = 'ROOM-NOHASH';
      final service1 = makeService();
      PartyRoomService.setCustomInstanceForTesting(service1);

      await service1.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Hostless Room',
        playerName: 'Player Hostless',
      );
      // Seed hostless room document & local lobby with empty hostKeyHash
      fakePort.roomDataByCode[roomCode] = {
        'roomCode': roomCode,
        'campaignName': 'Hostless Room',
        'hostKeyHash': '',
      };
      service1.cacheLobbyForTesting(
        PartyRoomLobby(
          roomCode: roomCode,
          campaignName: 'Hostless Room',
          hostKeyHash: '',
          lastUpdated: DateTime.utc(2026, 12, 9),
          expiresAt: DateTime.utc(2027, 1, 8),
        ),
      );
      fakePort.legacyLootDocs[roomCode] = _twoOldLootDocs();

      await triggerStreamSession(service1, roomCode);

      expect(fakePort.deleteLegacyRoomCopiesCalls, isEmpty);
      expect(await markerStore.isDone(roomCode), isTrue);
    });
  });
}
