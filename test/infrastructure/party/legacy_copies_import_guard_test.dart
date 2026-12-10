import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late LocalCampaignRepository campaignRepo;
  late LocalCharacterRepository charRepo;
  late RecordingRoomDocumentPort fakePort;
  late ReplicaId replica;
  late StatefulHlcClock clock;
  late PartyRoomService partyService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    replica = ReplicaId('step5_guard_replica');
    clock = StatefulHlcClock(replicaId: replica);
    charRepo = LocalCharacterRepository();
    campaignRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: charRepo,
    );
    fakePort = RecordingRoomDocumentPort();
    sl.registerSingleton<ICampaignRepository>(campaignRepo);
    sl.registerSingleton<ICharacterRepository<Character>>(charRepo);
    sl.registerSingleton<IRoomDocumentPort>(fakePort);
    configureTestServices(
      repository: campaignRepo,
      replicaId: replica,
      clock: clock,
    );
    partyService = PartyRoomService.newInstance(
      replicaId: replica,
      clock: clock,
      nowMsProvider: () =>
          DateTime.utc(2026, 12, 10, 12, 0, 0).millisecondsSinceEpoch,
      roomDocumentPort: fakePort,
      diceRoomService: createBoundTestDiceRoomService(),
    );
    PartyRoomService.setCustomInstanceForTesting(partyService);
  });

  tearDown(() async {
    campaignRepo.dispose();
    PartyRoomService.resetCustomInstanceForTesting();
    resetTestServices();
    sl.reset();
    await harness.tearDown();
  });

  test(
      'Step 5 guard: starting streamSession imports 2 old loot items and 2 old events from fake port into profile',
      () async {
    const roomCode = 'ROOM-GRD5';

    final session = await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Guard Campaign',
      playerName: 'DM Guard',
    );
    final profile = (await campaignRepo.loadAllProfiles()).firstWhere(
      (p) => p.roomState.roomCode.toUpperCase() == session.roomCode,
    );

    fakePort.legacyLootDocs[roomCode] = [
      {
        'id': 'guard_loot_1',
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
        'id': 'guard_loot_2',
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
    fakePort.legacyEventDocs[roomCode] = [
      {
        'id': 'guard_evt_1',
        'roomCode': roomCode,
        'type': 'lootAdded',
        'playerName': 'DM Guard',
        'details': 'Added Silver Ring',
        'timestamp': '2026-10-01T12:01:00.000Z',
      },
      {
        'id': 'guard_evt_2',
        'roomCode': roomCode,
        'type': 'lootAdded',
        'playerName': 'DM Guard',
        'details': 'Added Azurite',
        'timestamp': '2026-10-02T12:01:00.000Z',
      },
    ];

    partyService.setFirebaseAvailableForTesting(true);
    try {
      partyService.streamSession(roomCode);
    } catch (_) {
      // Uninitialized FirebaseFirestore.instance throws after _maybeImportLegacyVaultAndHistory starts.
    }

    await Future<void>.delayed(const Duration(milliseconds: 200));

    final updated = (await campaignRepo.getProfile(profile.id))!;
    expect(updated.partyLootItemOf('guard_loot_1'), isNotNull);
    expect(updated.partyLootItemOf('guard_loot_2'), isNotNull);
    expect(
      updated.changeLog.map((e) => e.id),
      containsAll(['guard_evt_1', 'guard_evt_2']),
    );
  });
}
