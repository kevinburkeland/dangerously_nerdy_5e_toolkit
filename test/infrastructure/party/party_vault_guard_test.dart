import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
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

  test(
    'Step 5 guard: add, claim, toggleAttunement, archive, and restore reflect in streamLoot and claiming character inventory',
    () async {
      SharedPreferences.setMockInitialValues({});
      final harness = HiveTestHarness();
      await harness.setUpInMemory();
      final replica = ReplicaId('step5_vault_guard_replica');
      final clock = StatefulHlcClock(replicaId: replica);
      final charRepo = LocalCharacterRepository();
      final campRepo = LocalCampaignRepository(
        replicaId: replica,
        clock: clock,
        characterRepo: charRepo,
      );
      sl.registerSingleton<ICampaignRepository>(campRepo);
      sl.registerSingleton<ICharacterRepository<Character>>(charRepo);
      sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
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
        ..characterName = 'Lyra Vale'
        ..rulesEdition = DmRulesEdition.v2024
        ..speciesRef = const EntityReference.empty(
          refType: EntityType.species,
          slug: 'elf',
          displayName: 'Elf',
        )
        ..backgroundRef = const EntityReference.empty(
          refType: EntityType.background,
          slug: 'sage',
          displayName: 'Sage',
        )
        ..startingClassRef = const EntityReference.empty(
          refType: EntityType.classDefinition,
          slug: 'wizard',
          displayName: 'Wizard',
        )
        ..startingClassHitDie = 'd6'
        ..baseScores = const AbilityScores(
          strength: 8,
          dexterity: 14,
          constitution: 12,
          intelligence: 16,
          wisdom: 12,
          charisma: 10,
        );
      final character = buildCharacterFromDraft(draft);
      await charRepo.saveCharacter(character);

      const roomCode = 'VLTGRD5';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Guard Campaign',
        playerName: 'DM',
      );
      await CampaignRegistryService().loadMemberships();
      final hostKey = CampaignRegistryService()
          .memberships
          .firstWhere((m) => m.roomCode == roomCode)
          .hostKey!;

      final now = DateTime.utc(2026, 12, 7, 12, 0);
      final item1 = PartyLootItem(
        id: 'loot_g1',
        name: 'Cloak of Protection',
        category: 'magicItem',
        count: 1,
        gpValue: 500,
        requiresAttunement: true,
        createdAt: now,
        expiresAt: now.add(const Duration(days: 30)),
      );
      final item2 = PartyLootItem(
        id: 'loot_g2',
        name: 'Azurite',
        category: 'gem',
        count: 3,
        gpValue: 10,
        createdAt: now.add(const Duration(seconds: 1)),
        expiresAt: now.add(const Duration(days: 30)),
      );

      await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: item1,
      );
      await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: item2,
      );

      final afterAdd = await partyService.streamLoot(roomCode).first;
      expect(afterAdd.map((i) => i.id), containsAll(['loot_g1', 'loot_g2']));

      await partyService.claimLootItem(
        roomCode: roomCode,
        lootId: 'loot_g1',
        playerName: 'Lyra Vale',
      );
      final afterClaim = await partyService.streamLoot(roomCode).first;
      final claimedItem = afterClaim.firstWhere((i) => i.id == 'loot_g1');
      expect(claimedItem.claimedByPlayer, equals('Lyra Vale'));

      final loadedChars = await charRepo.loadCharacters();
      final lyra = loadedChars.firstWhere((c) => c.name == 'Lyra Vale');
      expect(
        lyra.inventory.any((inst) => inst.instanceId == 'loot_loot_g1'),
        isTrue,
        reason: 'Claiming character must hold loot_<id> inventory instance',
      );

      await partyService.toggleAttunement(
        roomCode: roomCode,
        lootId: 'loot_g1',
        isAttuned: true,
        playerName: 'Lyra Vale',
      );
      final afterAttune = await partyService.streamLoot(roomCode).first;
      expect(
        afterAttune.firstWhere((i) => i.id == 'loot_g1').isAttuned,
        isTrue,
      );

      await partyService.archiveLootItem(
        roomCode: roomCode,
        lootId: 'loot_g2',
        playerName: 'DM',
      );
      final activeAfterArchive = await partyService.streamLoot(roomCode).first;
      expect(activeAfterArchive.map((i) => i.id), isNot(contains('loot_g2')));
      final allAfterArchive =
          await partyService.streamLoot(roomCode, includeArchived: true).first;
      final archivedItem =
          allAfterArchive.firstWhere((i) => i.id == 'loot_g2');
      expect(archivedItem.isArchived, isTrue);
      expect(archivedItem.archivedBy, equals('DM'));

      await partyService.restoreLootItem(
        roomCode: roomCode,
        lootId: 'loot_g2',
        hostKey: hostKey,
        playerName: 'DM',
      );
      final afterRestore = await partyService.streamLoot(roomCode).first;
      final restoredItem = afterRestore.firstWhere((i) => i.id == 'loot_g2');
      expect(restoredItem.isArchived, isFalse);
    },
  );
}
