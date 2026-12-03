import 'dart:convert';
import 'package:dangerously_nerdy_5e_toolkit/application/services/combat_encounter_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/dm_dashboard_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/animated_object.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/session_graph_models.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/dm_dashboard_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:vtt_engine_core/ports/i_network_time_port.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/app_services.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/campaign_profile_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/campaign_storage_migration.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DmDashboardController Relational & Performance Tests', () {
    late CampaignProfileService campaignService;
    late CharacterPersistenceService characterService;
    late DmDashboardController controller;
    late LocalCampaignRepository campaignRepo;
    final harness = HiveTestHarness();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await harness.setUp('dm_dash_');
      AppServices.reset();
      sl.reset();
      final repId = ReplicaId('test_dm_node');
      sl.registerSingleton<ReplicaId>(repId);
      final clock = StatefulHlcClock(replicaId: repId);
      sl.registerSingleton<StatefulHlcClock>(clock);
      campaignRepo = LocalCampaignRepository(
        replicaId: repId,
        clock: clock,
        characterRepo: LocalCharacterRepository(),
      );
      sl.registerSingleton<ICampaignRepository>(campaignRepo);
      configureTestServices(
        repository: campaignRepo,
        replicaId: repId,
        clock: clock,
      );
      campaignService = CampaignProfileService();
      characterService = CharacterPersistenceService();
      controller = DmDashboardController(
        campaignRepository: campaignRepo,
        characterRepository: characterService,
        combatEncounterService: CombatEncounterService(
          characterRepo: characterService,
          campaignRepo: campaignRepo,
          combatResolver: const Dnd5eCombatResolver(),
          replicaId: repId,
          clock: clock,
        ),
        replicaId: repId,
        clock: clock,
      );
    });

    tearDown(() async {
      campaignRepo.dispose();
      sl.reset();
      await harness.tearDown();
    });

    test('Initial loadData resolves relational characters by foreign key IDs',
        () async {
      // 1. Seed Character database with top-level characters
      final hero1 = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'hero_valen', ruleset: RulesetVersion.v2024),
        name: 'Valen',
        speciesRef: const EntityReference.empty(
            slug: 'human', refType: EntityType.species, displayName: 'Human'),
        progression: const CharacterProgression(classes: []),
        baseScores: const AbilityScores.standardArray(),
        resources: const CharacterResourcePool(currentHp: 50),
      );
      final hero2 = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'hero_sylas', ruleset: RulesetVersion.v2024),
        name: 'Sylas',
        speciesRef: const EntityReference.empty(
            slug: 'elf', refType: EntityType.species, displayName: 'Elf'),
        progression: const CharacterProgression(classes: []),
        baseScores: const AbilityScores.standardArray(),
        resources: const CharacterResourcePool(currentHp: 40),
      );
      await characterService.saveCharacters([hero1, hero2]);

      // 2. Seed CampaignProfile with only string foreign keys
      final now = DateTime.now();
      final campaign = CampaignProfile(
        id: 'camp_heroes',
        name: 'The Fellowship',
        edition: DmRulesEdition.v2024,
        createdAt: now,
        lastPlayedAt: now,
        roomState: RoomNodeState(
            roomId: 'r_1', roomCode: 'R-1', title: 'Sun Haven'),
        partyCharacterIds: const ['hero_valen', 'hero_sylas'],
        notesMarkdown: '# Secret Ring Lore',
        nodeId: 'test_node',
      );
      await campaignService.saveProfileImmediate(campaign);
      await campaignService.switchProfile(campaign.id);

      // 3. Controller loads data
      await controller.loadData();

      expect(controller.activeProfile?.id, equals('camp_heroes'));
      expect(controller.partyCharacters.length, equals(2));
      expect(controller.partyCharacters.map((c) => c.name), containsAll(['Valen', 'Sylas']));
      expect(controller.partyCharactersMap.containsKey('hero_valen'), isTrue);
      expect(controller.partyCharactersMap.containsKey('hero_sylas'), isTrue);
    });

    test(
        'modifyCharacterHp updates Character in persistence without re-saving CampaignProfile',
        () async {
      final hero = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'hero_dain', ruleset: RulesetVersion.v2024),
        name: 'Dain',
        speciesRef: const EntityReference.empty(
            slug: 'dwarf', refType: EntityType.species, displayName: 'Dwarf'),
        progression: const CharacterProgression(classes: []),
        baseScores: const AbilityScores.standardArray(),
        resources: const CharacterResourcePool(currentHp: 60),
      );
      await characterService.saveCharacter(hero);

      final now = DateTime(2025, 1, 1);
      final campaign = CampaignProfile(
        id: 'camp_deepmine',
        name: 'Deep Mine Expedition',
        edition: DmRulesEdition.v2024,
        createdAt: now,
        lastPlayedAt: now,
        roomState: RoomNodeState(
            roomId: 'r_deepmine', roomCode: 'DM-1', title: 'Deep Mine Gates'),
        partyCharacterIds: const ['hero_dain'],
        notesMarkdown: '# Initial Undisturbed Notes',
        nodeId: 'test_node',
      );
      await campaignService.saveProfileImmediate(campaign);
      await campaignService.switchProfile(campaign.id);

      await controller.loadData();

      // Timestamp of campaign before HP modification
      final lastPlayedBefore = controller.activeProfile!.lastPlayedAt;

      // Mutate HP by -15
      await controller.modifyCharacterHp('hero_dain', -15);

      // Character HP in controller is updated
      expect(controller.partyCharacters.first.resources.currentHp, equals(45));

      // Character in Character database is updated
      final fromDb = await characterService.getCharactersByIds(['hero_dain']);
      expect(fromDb.first.resources.currentHp, equals(45));

      // CRITICAL: CampaignProfile lastPlayedAt was NOT modified and notes was NOT re-serialized
      expect(controller.activeProfile!.lastPlayedAt, equals(lastPlayedBefore));
      expect(controller.activeProfile!.notesMarkdown,
          equals('# Initial Undisturbed Notes'));
    });

    test(
        'toggleSpellSlot mutates spell slots in Character without touching CampaignProfile',
        () async {
      final wizard = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'hero_alden', ruleset: RulesetVersion.v2024),
        name: 'Alden',
        speciesRef: const EntityReference.empty(
            slug: 'human', refType: EntityType.species, displayName: 'Human'),
        progression: const CharacterProgression(classes: []),
        baseScores: const AbilityScores.standardArray(),
        resources: const CharacterResourcePool(
          currentHp: 30,
          spellSlots: SpellSlotPool(
            maxSlots: {1: 4, 2: 3},
            currentSlots: {1: 4, 2: 3},
          ),
        ),
      );
      await characterService.saveCharacter(wizard);

      final campaign = CampaignProfile(
        id: 'camp_tower',
        name: 'High Tower Watch',
        edition: DmRulesEdition.v2024,
        createdAt: DateTime.now(),
        lastPlayedAt: DateTime(2025, 1, 1),
        roomState: RoomNodeState(
            roomId: 'r_spire', roomCode: 'SPI-1', title: 'Spire Tower'),
        partyCharacterIds: const ['hero_alden'],
        notesMarkdown: '# Wizard Council',
        nodeId: 'test_node',
      );
      await campaignService.saveProfileImmediate(campaign);
      await campaignService.switchProfile(campaign.id);

      await controller.loadData();

      // Toggle level 1 slot: 4 -> 3
      await controller.toggleSpellSlot('hero_alden', 1);

      expect(
          controller.partyCharacters.first.resources.spellSlots.currentSlots[1],
          equals(3));
      final fromDb = await characterService.getCharactersByIds(['hero_alden']);
      expect(fromDb.first.resources.spellSlots.currentSlots[1], equals(3));
    });

    test('Minions in RoomNodeState mutate and persist correctly', () async {
      final campaign = CampaignProfile(
        id: 'camp_summon',
        name: 'Summoners Circle',
        edition: DmRulesEdition.v2024,
        createdAt: DateTime.now(),
        lastPlayedAt: DateTime.now(),
        roomState: RoomNodeState(
            roomId: 'r_s', roomCode: 'S-1', title: 'Chamber'),
        partyCharacterIds: const [],
        nodeId: 'test_node',
      );
      await campaignService.saveProfileImmediate(campaign);
      await campaignService.switchProfile(campaign.id);

      await controller.loadData();
      expect(controller.activeMinions.isEmpty, isTrue);

      // Add minion
      final minion = AnimatedObjectInstance(
        id: 'minion_broom',
        name: 'Flying Broom',
        size: ObjectSize.small,
        currentHp: 25,
        maxHp: 25,
      );
      await controller.addMinion(minion);

      expect(controller.activeMinions.length, equals(1));
      expect(controller.activeMinions.first.name, equals('Flying Broom'));

      // Modify minion HP (-10)
      await controller.modifyMinionHp('minion_broom', -10);
      expect(controller.activeMinions.first.currentHp, equals(15));

      // Verify persisted in roomState
      final reloaded = await campaignService.getActiveProfile();
      expect(reloaded!.roomState.activeMinions.first.currentHp, equals(15));

      // Remove minion
      await controller.removeMinion('minion_broom');
      expect(controller.activeMinions.isEmpty, isTrue);
    });

    test(
        'Full legacy migration in CampaignProfileService flattens JSON in storage',
        () async {
      final prefs = await SharedPreferences.getInstance();

      final legacyCharacterMap = {
        'id': {'slug': 'cleric_nested', 'ruleset': 'v2024'},
        'name': 'Nested Cleric',
        'speciesRef': {
          'slug': 'human',
          'refType': 'species',
          'displayName': 'Human'
        },
        'progression': {'classes': []},
        'resources': {'currentHp': 28},
      };

      final legacyPayload = {
        'id': 'legacy_campaign_test',
        'name': 'Old Legacy Campaign',
        'edition': 'v2024',
        'createdAt': DateTime.now().toIso8601String(),
        'lastPlayedAt': DateTime.now().toIso8601String(),
        'roomState': {
          'roomId': 'room_old',
          'roomCode': 'OLD-1',
          'title': 'Old Chamber',
        },
        'partyRoster': [legacyCharacterMap],
        'notesMarkdown': '# Old Notes',
      };

      // Seed directly into SharedPreferences as raw legacy JSON
      await prefs.setString(
        'dn5e_campaign_profile_legacy_campaign_test',
        json.encode(legacyPayload),
      );
      await prefs.setStringList(
          'dn5e_campaign_profile_index', ['legacy_campaign_test']);

      // Run startup migration to copy prefs into Hive, extract legacy characters, and sanitize profile
      await CampaignStorageMigration.runStartupMigration(
        repository: campaignRepo,
        databaseService: AppDatabaseService.instance,
        characterPersistenceService: characterService,
        registryService: CampaignRegistryService.newInstance(),
        clock: sl<StatefulHlcClock>(),
        nodeId: sl<ReplicaId>().value,
      );

      final loadedProfiles = await campaignService.loadAllProfiles();
      expect(loadedProfiles.length, equals(1));

      final loaded = loadedProfiles.first;
      expect(loaded.partyCharacterIds, equals(['cleric_nested']));

      // Verify character was saved to top-level Character database
      final savedChars =
          await characterService.getCharactersByIds(['cleric_nested']);
      expect(savedChars.length, equals(1));
      expect(savedChars.first.name, equals('Nested Cleric'));

      // Verify the campaign JSON saved back to Hive storage was flattened
      final savedBackJson = AppDatabaseService.instance.get(
        AppDatabaseService.boxCampaignProfiles,
        '${LocalCampaignRepository.profileKeyPrefix}legacy_campaign_test',
      );
      final savedBackMap =
          json.decode(savedBackJson as String) as Map<String, dynamic>;
      expect(savedBackMap['partyCharacterIds'], equals(['cleric_nested']));
      expect(savedBackMap.containsKey('partyRoster'), isFalse);
    });

    test('Injecting RoomSyncOrchestrator exposes telemetryStream to controller',
        () {
      final mockTransport = _MockTransportPort();
      final orchestrator = RoomSyncOrchestrator(
        replicaId: ReplicaId('test_dm_node'),
        transportPort: mockTransport,
        campaignRepo: campaignRepo,
        payloadMapper: const RoomSyncPayloadMapper(),
        reconciliationService: RoomStateReconciliationService(
          networkTimeProvider: () =>
              DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
        clockSyncService: ClockSyncService(
          networkTimePort: _MockNetworkTimePort(),
        ),
        clock: sl<StatefulHlcClock>(),
      );

      final orchClock = sl<StatefulHlcClock>();
      final orchController = DmDashboardController(
        campaignRepository: campaignRepo,
        characterRepository: characterService,
        combatEncounterService: CombatEncounterService(
          characterRepo: characterService,
          campaignRepo: campaignRepo,
          combatResolver: const Dnd5eCombatResolver(),
          replicaId: orchClock.replicaId,
          clock: orchClock,
        ),
        roomSyncOrchestrator: orchestrator,
        replicaId: orchClock.replicaId,
        clock: orchClock,
      );

      expect(orchController.roomSyncOrchestrator, equals(orchestrator));
      expect(orchController.telemetryStream, isNotNull);

      orchestrator.stopSynchronization();
    });

    testWidgets(
      'Fix 7.2: DmDashboardScreen throws StateError when required DI types are missing',
      (tester) async {
        sl.reset();
        await tester.pumpWidget(
          const MaterialApp(home: DmDashboardScreen()),
        );
        final err = tester.takeException();
        expect(err, isA<StateError>());
      },
    );
  });
}

class _MockTransportPort implements IP2pTransportPort {
  @override
  TransportState get currentState => TransportState.webRtc;
  @override
  Map<String, int> get peerLastSeen => const {};
  @override
  Future<void> broadcastPayload(String jsonPayload) async {}
  @override
  Stream<String> watchIncomingPayloads() => const Stream.empty();
  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {}
  @override
  Future<void> disconnect() async {}
  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);
  @override
  Future<void> prepareSession() async {}
  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async =>
      false;
}

class _MockNetworkTimePort implements INetworkTimePort {
  @override
  Future<int> getNetworkTimeMs() async => 1700000000000;
}
