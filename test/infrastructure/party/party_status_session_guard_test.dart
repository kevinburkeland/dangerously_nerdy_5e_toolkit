import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_session_state.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Step 4 guard: linked character status updates appear in streamSession under slug and name with characterRoster showing name',
      () async {
    SharedPreferences.setMockInitialValues({});
    final harness = HiveTestHarness();
    await harness.setUpInMemory();
    final replica = ReplicaId('step4_guard_replica');
    final clock = StatefulHlcClock(replicaId: replica);
    final campRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: LocalCharacterRepository(),
    );
    sl.registerSingleton<ICampaignRepository>(campRepo);
    configureTestServices(
      repository: campRepo,
      replicaId: replica,
      clock: clock,
    );
    addTearDown(() async {
      campRepo.dispose();
      PartyRoomService.resetCustomInstanceForTesting();
      resetTestServices();
      sl.reset();
      await harness.tearDown();
    });

    final partyService = PartyRoomService.newInstance(
      replicaId: replica,
      clock: clock,
      diceRoomService: createBoundTestDiceRoomService(),
    );
    PartyRoomService.setCustomInstanceForTesting(partyService);

    final draft = CharacterDraft()
      ..characterName = 'Bram Ironfoot'
      ..rulesEdition = DmRulesEdition.v2024
      ..speciesRef = const EntityReference.empty(
        refType: EntityType.species,
        slug: 'dwarf',
        displayName: 'Dwarf',
      )
      ..backgroundRef = const EntityReference.empty(
        refType: EntityType.background,
        slug: 'soldier',
        displayName: 'Soldier',
      )
      ..startingClassRef = const EntityReference.empty(
        refType: EntityType.classDefinition,
        slug: 'fighter',
        displayName: 'Fighter',
      )
      ..startingClassHitDie = 'd10'
      ..baseScores = const AbilityScores(
        strength: 16,
        dexterity: 12,
        constitution: 15,
        intelligence: 10,
        wisdom: 12,
        charisma: 8,
      );

    final character = buildCharacterFromDraft(draft);
    final slug = character.id.slug;
    const roomCode = 'GUARD4';

    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Guard Campaign',
      playerName: 'DM',
    );

    final emitted = <PartySessionState>[];
    final sub = partyService.streamSession(roomCode).listen((state) {
      if (state != null) {
        emitted.add(state);
      }
    });
    addTearDown(sub.cancel);

    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      existingRosterName: character.name,
      isNewImport: true,
    );

    final updatedCharacter = character.copyWith(
      resources: character.resources.copyWith(currentHp: 5),
      conditions: const [
        CharacterCondition(conditionName: 'Poisoned'),
      ],
    );

    await partyService.updateCharacterTelemetry(
      roomCode: roomCode,
      character: updatedCharacter,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(emitted, isNotEmpty);
    final latest = emitted.last;
    expect(latest.characterRoster, contains('Bram Ironfoot'));
    expect(latest.partyTelemetry[slug]?.currentHp, equals(5));
    expect(latest.partyTelemetry[slug]?.conditions, equals(['Poisoned']));
    expect(latest.partyTelemetry['Bram Ironfoot']?.currentHp, equals(5));
    expect(latest.partyTelemetry['Bram Ironfoot']?.conditions,
        equals(['Poisoned']));
  });
}
