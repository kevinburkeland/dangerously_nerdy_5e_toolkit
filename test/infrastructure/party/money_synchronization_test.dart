import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/combat_encounter_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/models/party_purse.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/character_sheet_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/dm_dashboard_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/dm_dashboard_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/app_services.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/campaign_profile_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:vtt_engine_core/ports/i_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

Widget _buildTestApp({required Widget home}) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: home,
  );
}

Character _createHeroWithPurse(
    {required String id, required String name, required PartyPurse purse}) {
  return Character(
    languages: const [],
    baseSpeedFeet: null,
    id: EntityId(slug: id, ruleset: RulesetVersion.v2024),
    name: name,
    speciesRef: const EntityReference.empty(
        slug: 'human', refType: EntityType.species, displayName: 'Human'),
    progression: const CharacterProgression(
      classes: [
        ClassLevelProgression(
          classRef: EntityReference.empty(
              slug: 'fighter',
              refType: EntityType.classDefinition,
              displayName: 'Fighter'),
          level: 3,
          hitDie: 'd10',
          isStartingClass: true,
        ),
      ],
    ),
    baseScores: const AbilityScores.standardArray(),
    resources: const CharacterResourcePool(currentHp: 25),
    purse: purse,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final harness = HiveTestHarness();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await harness.setUpInMemory();
    AppServices.reset();
    sl.reset();
    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
    final repId = ReplicaId('money_sync_replica');
    sl.registerSingleton<ReplicaId>(repId);
    sl.registerSingleton<StatefulHlcClock>(StatefulHlcClock(replicaId: repId));
    final charRepo = LocalCharacterRepository();
    sl.registerSingleton<ICharacterRepository>(charRepo);
    final campRepo = LocalCampaignRepository(
      replicaId: repId,
      clock: sl<StatefulHlcClock>(),
      characterRepo: charRepo,
    );
    sl.registerSingleton<ICampaignRepository>(campRepo);
    sl.registerSingleton<CombatEncounterService>(CombatEncounterService(
      characterRepo: charRepo,
      campaignRepo: campRepo,
      combatResolver: const Dnd5eCombatResolver(),
      replicaId: repId,
      clock: sl<StatefulHlcClock>(),
    ));
    sl.registerSingleton<RoomSyncOrchestrator>(NoOpRoomSyncOrchestrator());
    addTearDown(campRepo.dispose);
    configureTestServices(
      repository: campRepo,
      replicaId: repId,
      clock: sl<StatefulHlcClock>(),
    );
    CampaignProfileService();
    final partyService = PartyRoomService.newInstance(
      replicaId: repId,
      clock: sl<StatefulHlcClock>(),
      diceRoomService: createBoundTestDiceRoomService(),
    );
    PartyRoomService.setCustomInstanceForTesting(partyService);
    addTearDown(() async {
      PartyRoomService.resetCustomInstanceForTesting();
      sl.reset();
      await harness.tearDown();
    });
  });

  group('Money Synchronization Tests', () {
    test('CharacterSheetController modifies purse and persists changes',
        () async {
      final hero = _createHeroWithPurse(
        id: 'hero_purse_1',
        name: 'Dain Goldfinger',
        purse: PartyPurse(gp: 50, sp: 20),
      );
      final persistence = CharacterPersistenceService();
      await persistence.saveCharacter(hero);

      final controller = CharacterSheetController(
        character: hero,
        persistenceService: persistence,
        replicaId: ReplicaId('test_runner_replica'),
      );
      expect(controller.character.purse.gp, equals(50));

      await controller.modifyPurseCoin('gp', 25);
      expect(controller.character.purse.gp, equals(75));

      await controller.flush();
      final loaded = await persistence.getCharacter('hero_purse_1');
      expect(loaded?.purse.gp, equals(75));
    });

    test(
        'PartyRoomService.linkCharacterToCampaign initializes memberPurses from character.purse',
        () async {
      final hero = _createHeroWithPurse(
        id: 'hero_sylas',
        name: 'Sylas',
        purse: PartyPurse(pp: 2, gp: 100, sp: 50),
      );
      final partyService = PartyRoomService();
      await partyService.createCampaign(
        campaignName: 'Lothlorien',
        playerName: 'DM',
        customRoomCode: 'LOTHO1',
      );

      final session = await partyService.linkCharacterToCampaign(
        roomCode: 'LOTHO1',
        character: hero,
        existingRosterName: 'Sylas',
      );

      // Verify session memberPurse has the character's exact money
      final memberPurse = session.getMemberPurse('Sylas');
      expect(memberPurse.gp, equals(100));
      expect(memberPurse.pp, equals(2));
      expect(memberPurse.sp, equals(50));
    });

    test(
        'DmDashboardController separates shared party treasury from individual character purses',
        () async {
      final hero1 = _createHeroWithPurse(
        id: 'hero_valen',
        name: 'Valen',
        purse: PartyPurse(gp: 40),
      );
      final hero2 = _createHeroWithPurse(
        id: 'hero_boromir',
        name: 'Kaelen',
        purse: PartyPurse(gp: 80),
      );
      final persistence = CharacterPersistenceService();
      await persistence.saveCharacter(hero1);
      await persistence.saveCharacter(hero2);

      final profileService = CampaignProfileService();
      final profile = CampaignProfile.defaultProfile(
        id: 'camp_gondor',
        name: 'Gondor Defense',
        nodeId: 'test_node', timestamp: const HybridLogicalClock(physicalTime: 1000, logicalCounter: 0, nodeId: 'test_node'),
      ).copyWith(
        partyPurse: PartyPurse(gp: 500),
        partyCharacterIds: [hero1.id.slug, hero2.id.slug],
      );
      await profileService.saveProfileImmediate(profile);
      await profileService.switchProfile(profile.id);

      final controller = DmDashboardController(
        campaignRepository: sl<ICampaignRepository>(),
        characterRepository: persistence,
        combatEncounterService: CombatEncounterService(
          characterRepo: persistence,
          campaignRepo: sl<ICampaignRepository>(),
          combatResolver: const Dnd5eCombatResolver(),
          replicaId: sl<ReplicaId>(),
          clock: sl<StatefulHlcClock>(),
        ),
        replicaId: sl<ReplicaId>(),
        clock: sl<StatefulHlcClock>(),
      );
      await controller.loadData();

      // Shared treasury
      expect(controller.partyPurse.gp, equals(500));

      // Characters have their individual purses
      expect(controller.partyCharactersMap['hero_valen']?.purse.gp, equals(40));
      expect(
          controller.partyCharactersMap['hero_boromir']?.purse.gp, equals(80));

      // Total wealth is shared treasury + characters' wealth (500 + 40 + 80 = 620 GP)
      expect(controller.totalPartyWealth.gp, equals(620));

      // Modifying shared party purse does NOT alter character purses
      await controller.modifyPartyPurseCoin('gp', 50);
      expect(controller.partyPurse.gp, equals(550));
      expect(controller.partyCharactersMap['hero_valen']?.purse.gp, equals(40));

      // Modifying individual character purse
      await controller.modifyCharacterPurseCoin('hero_valen', 'gp', 10);
      expect(controller.partyCharactersMap['hero_valen']?.purse.gp, equals(50));
      expect(controller.partyPurse.gp, equals(550));

      final savedAragorn = await persistence.getCharacter('hero_valen');
      expect(savedAragorn?.purse.gp, equals(50));
    });

    testWidgets(
        'DM Dashboard UI displays both character purse and shared treasury',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final hero = _createHeroWithPurse(
        id: 'hero_frodo',
        name: 'Corin Hilltopper',
        purse: PartyPurse(gp: 25),
      );
      await CharacterPersistenceService().saveCharacter(hero);

      final profile = CampaignProfile.defaultProfile(
        id: 'camp_shire',
        name: 'Shire Journey',
        nodeId: 'test_node', timestamp: const HybridLogicalClock(physicalTime: 1000, logicalCounter: 0, nodeId: 'test_node'),
      ).copyWith(
        partyPurse: PartyPurse(gp: 150),
        partyCharacterIds: [hero.id.slug],
      );
      await CampaignProfileService().saveProfileImmediate(profile);
      await CampaignProfileService().switchProfile(profile.id);

      await tester.pumpWidget(_buildTestApp(home: const DmDashboardScreen()));
      await tester.pumpAndSettle();

      // Character card displays personal purse
      expect(find.text('Corin Hilltopper'), findsOneWidget);
      expect(find.text('25 GP • ~25.0 GP eq'), findsOneWidget);

      // Shared Party Treasury displays treasury total
      expect(find.text('SHARED PARTY TREASURY (~150.0 GP)'), findsOneWidget);
      expect(find.text('~175.0 GP Total Wealth'), findsOneWidget);

      // Tap +10 GP on character card
      await tester.tap(find.text('+10 GP'));
      await tester.pumpAndSettle();

      expect(find.text('35 GP • ~35.0 GP eq'), findsOneWidget);
      final updatedHero =
          await CharacterPersistenceService().getCharacter('hero_frodo');
      expect(updatedHero?.purse.gp, equals(35));
    });
  });
}
