import 'package:dangerously_nerdy_5e_toolkit/application/ports/legacy_copies_marker_store.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/ports/log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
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

  @override
  Future<bool> isDone(String roomCode) async =>
      doneRooms.contains(roomCode.trim().toUpperCase());

  @override
  Future<void> markDone(String roomCode) async {
    final clean = roomCode.trim().toUpperCase();
    doneRooms.add(clean);
    markDoneCalls.add(clean);
  }
}

class _CapturingLogSink implements LogSink {
  final List<String> infoMessages = [];
  final List<String> nonFatalReasons = [];

  @override
  void info(String sanitizedMessage) {
    infoMessages.add(sanitizedMessage);
  }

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

class _CountingCampaignRepo implements ICampaignRepository {
  final LocalCampaignRepository inner;
  int updateProfileCalls = 0;

  _CountingCampaignRepo(this.inner);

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late LocalCampaignRepository localRepo;
  late _CountingCampaignRepo countingRepo;
  late LocalCharacterRepository charRepo;
  late _CountingLegacyPort fakePort;
  late _InMemoryMarkerStore markerStore;
  late CampaignRegistryService registry;
  late _CapturingLogSink logSink;
  late ReplicaId replica;
  late StatefulHlcClock clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    replica = ReplicaId('net6_leftovers_replica');
    clock = StatefulHlcClock(replicaId: replica);
    charRepo = LocalCharacterRepository();
    localRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: charRepo,
    );
    countingRepo = _CountingCampaignRepo(localRepo);
    fakePort = _CountingLegacyPort();
    markerStore = _InMemoryMarkerStore();
    registry = CampaignRegistryService.newInstance();
    logSink = _CapturingLogSink();
    LoggingService.installSink(logSink);
    sl.registerSingleton<ICampaignRepository>(countingRepo);
    sl.registerSingleton<ICharacterRepository<Character>>(charRepo);
    sl.registerSingleton<IRoomDocumentPort>(fakePort);
    sl.registerSingleton<ILegacyCopiesMarkerStore>(markerStore);
    configureTestServices(
      repository: countingRepo,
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

  PartyRoomService makeService({
    StatefulHlcClock? customClock,
    int Function()? nowMsProvider,
  }) =>
      PartyRoomService.newInstance(
        replicaId: replica,
        clock: customClock ?? clock,
        nowMsProvider:
            nowMsProvider ?? () => DateTime.utc(2026, 12, 10, 12, 0, 0).millisecondsSinceEpoch,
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

  group('Fix 3.1: confirmed-gone room document stops retrying delete', () {
    test(
      '(a) confirmed gone: no delete call, marker is set, and new run makes 0 legacy reads',
      () async {
        const roomCode = 'ROOM-GONE1';
        final service1 = makeService();
        PartyRoomService.setCustomInstanceForTesting(service1);
        await service1.createCampaign(
          customRoomCode: roomCode,
          campaignName: 'Gone Campaign',
          playerName: 'DM Host',
        );
        // Simulate Firestore room document no longer existing (confirmed gone).
        fakePort.roomDataByCode.remove(roomCode);
        fakePort.shouldThrowOnLegacyDelete = UnauthorizedHostActionException();

        await triggerStreamSession(service1, roomCode);

        expect(
          fakePort.deleteLegacyRoomCopiesCalls,
          isEmpty,
          reason: 'Confirmed-gone room must not attempt deleteLegacyRoomCopies',
        );
        expect(await markerStore.isDone(roomCode), isTrue);
        expect(
          logSink.infoMessages.any((m) => m.contains(roomCode)),
          isTrue,
          reason: 'Expected an info log naming the room',
        );

        final readsAfterFirstRun =
            fakePort.legacyLootReadCalls + fakePort.legacyEventReadCalls;
        expect(readsAfterFirstRun, greaterThan(0));

        // Second run over the same marker store must make 0 legacy reads.
        final service2 = makeService();
        await triggerStreamSession(service2, roomCode);
        expect(
          fakePort.legacyLootReadCalls + fakePort.legacyEventReadCalls,
          equals(readsAfterFirstRun),
        );
      },
    );

    test('(b) could not check: no delete call, no marker', () async {
      const roomCode = 'ROOM-ERR01';
      final service = makeService();
      PartyRoomService.setCustomInstanceForTesting(service);
      await service.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Err Campaign',
        playerName: 'DM Host',
      );
      fakePort.shouldThrowOnGet = Exception('Firebase not initialised');

      await triggerStreamSession(service, roomCode);

      expect(fakePort.deleteLegacyRoomCopiesCalls, isEmpty);
      expect(await markerStore.isDone(roomCode), isFalse);
    });

    test(
      '(c) found with matching hostKeyHash: delete called once, then marker set',
      () async {
        const roomCode = 'ROOM-FND01';
        final service = makeService();
        PartyRoomService.setCustomInstanceForTesting(service);
        await service.createCampaign(
          customRoomCode: roomCode,
          campaignName: 'Found Campaign',
          playerName: 'DM Host',
        );
        final hostKey = registry.getMembership(roomCode)!.hostKey!;
        fakePort.roomDataByCode[roomCode] = {
          'roomCode': roomCode,
          'hostKeyHash': CryptoUtils.sha256Hex(CryptoUtils.extractHostKey(hostKey)),
        };

        await triggerStreamSession(service, roomCode);

        expect(fakePort.deleteLegacyRoomCopiesCalls.length, equals(1));
        expect(await markerStore.isDone(roomCode), isTrue);
      },
    );
  });

  group('Fix 3.2: old ledger import writes nothing when nothing changed', () {
    test(
      'first pass writes once, second and third passes make 0 updateProfile calls',
      () async {
        const roomCode = 'ROOM-LDG01';
        final service1 = makeService();
        PartyRoomService.setCustomInstanceForTesting(service1);
        await service1.createCampaign(
          customRoomCode: roomCode,
          campaignName: 'Ledger Campaign',
          playerName: 'DM Host',
        );
        final hostKey = registry.getMembership(roomCode)!.hostKey!;
        // Add legacy ledger fields to the room document.
        fakePort.roomDataByCode[roomCode] = {
          'roomCode': roomCode,
          'hostKeyHash': CryptoUtils.sha256Hex(CryptoUtils.extractHostKey(hostKey)),
          'partyPurse': {'gp': 100},
        };
        // Delete throws so marker stays unset across passes.
        fakePort.shouldThrowOnLegacyDelete = UnauthorizedHostActionException();
        countingRepo.updateProfileCalls = 0;

        await triggerStreamSession(service1, roomCode);
        expect(countingRepo.updateProfileCalls, equals(1));
        expect(await markerStore.isDone(roomCode), isFalse);

        // Pass 2: nothing changed in old ledger -> 0 additional updateProfile calls.
        final service2 = makeService();
        await triggerStreamSession(service2, roomCode);
        expect(
          countingRepo.updateProfileCalls,
          equals(1),
          reason: 'Second pass must not call updateProfile when ledger unchanged',
        );

        // Pass 3: still 0 additional updateProfile calls.
        final service3 = makeService();
        await triggerStreamSession(service3, roomCode);
        expect(
          countingRepo.updateProfileCalls,
          equals(1),
          reason: 'Third pass must not call updateProfile when ledger unchanged',
        );
      },
    );

    test(
      'control: room document with new ledger value gets its one updateProfile call',
      () async {
        const roomCode = 'ROOM-LDG02';
        final service = makeService();
        PartyRoomService.setCustomInstanceForTesting(service);
        final session = await service.createCampaign(
          customRoomCode: roomCode,
          campaignName: 'Ledger Control',
          playerName: 'DM Host',
        );
        final profile = (await localRepo.loadAllProfiles()).firstWhere(
          (p) => p.roomState.roomCode.toUpperCase() == session.roomCode,
        );
        final hostKey = registry.getMembership(roomCode)!.hostKey!;
        fakePort.roomDataByCode[roomCode] = {
          'roomCode': roomCode,
          'hostKeyHash': CryptoUtils.sha256Hex(CryptoUtils.extractHostKey(hostKey)),
          'partyPurse': {'gp': 50, 'sp': 25},
        };
        countingRepo.updateProfileCalls = 0;

        await triggerStreamSession(service, roomCode);
        expect(countingRepo.updateProfileCalls, equals(1));
        final updated = await countingRepo.getProfile(profile.id);
        expect(updated!.partyPurse.getBalance('gp'), equals(50));
        expect(updated.partyPurse.getBalance('sp'), equals(25));
      },
    );
  });

  group('Fix 3.3: old-copies import reads now from service time source', () {
    test(
      'skips event 7 minutes ahead of time source even when HLC clock is 10 minutes ahead',
      () async {
        const roomCode = 'ROOM-CLK01';
        final baseMs =
            DateTime.utc(2026, 12, 10, 12, 0, 0).millisecondsSinceEpoch;
        final hlcAheadClock = StatefulHlcClock(
          replicaId: replica,
          timeProvider: () =>
              baseMs + const Duration(minutes: 10).inMilliseconds,
        );
        final service = makeService(
          customClock: hlcAheadClock,
          nowMsProvider: () => baseMs,
        );
        PartyRoomService.setCustomInstanceForTesting(service);
        final session = await service.createCampaign(
          customRoomCode: roomCode,
          campaignName: 'Clock Campaign',
          playerName: 'DM Host',
        );
        final profile = (await localRepo.loadAllProfiles()).firstWhere(
          (p) => p.roomState.roomCode.toUpperCase() == session.roomCode,
        );
        fakePort.legacyEventDocs[roomCode] = [
          {
            'id': 'now_evt',
            'roomCode': roomCode,
            'type': 'lootAdded',
            'playerName': 'DM',
            'details': 'Event at now',
            'timestamp':
                DateTime.fromMillisecondsSinceEpoch(baseMs, isUtc: true)
                    .toIso8601String(),
          },
          {
            'id': 'future_7m_evt',
            'roomCode': roomCode,
            'type': 'lootAdded',
            'playerName': 'DM',
            'details': 'Event 7 minutes ahead',
            'timestamp': DateTime.fromMillisecondsSinceEpoch(
              baseMs + const Duration(minutes: 7).inMilliseconds,
              isUtc: true,
            ).toIso8601String(),
          },
        ];

        await triggerStreamSession(service, roomCode);

        final updated = await countingRepo.getProfile(profile.id);
        final eventIds = updated!.changeLog.map((e) => e.id).toSet();
        expect(eventIds, contains('now_evt'));
        expect(
          eventIds,
          isNot(contains('future_7m_evt')),
          reason:
              'Event dated 7 minutes ahead of service time source must be skipped',
        );
      },
    );

    test(
      'clock.latest is unchanged before and after an import that writes nothing',
      () async {
        const roomCode = 'ROOM-CLK02';
        final baseMs =
            DateTime.utc(2026, 12, 10, 12, 0, 0).millisecondsSinceEpoch;
        final fixedClock = StatefulHlcClock(
          replicaId: replica,
          timeProvider: () => baseMs,
        );
        final service = makeService(
          customClock: fixedClock,
          nowMsProvider: () => baseMs,
        );
        PartyRoomService.setCustomInstanceForTesting(service);
        await service.createCampaign(
          customRoomCode: roomCode,
          campaignName: 'No-Write Clock Campaign',
          playerName: 'DM Host',
        );
        fakePort.roomDataByCode[roomCode] = {
          'roomCode': roomCode,
        };

        final latestBefore = fixedClock.latest;
        await triggerStreamSession(service, roomCode);
        final latestAfter = fixedClock.latest;

        expect(latestAfter, equals(latestBefore));
      },
    );
  });
}
