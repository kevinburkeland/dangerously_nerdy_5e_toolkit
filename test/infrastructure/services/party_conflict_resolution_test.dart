import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PartyRoomService partyService;
  late CampaignRegistryService registry;
  late DiceRoomService diceService;
  final harness = HiveTestHarness();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await harness.setUp('party_conflict_');
    // ignore: invalid_use_of_visible_for_testing_member
    registry = CampaignRegistryService.newInstance();
    // ignore: invalid_use_of_visible_for_testing_member
    diceService = createBoundTestDiceRoomService();
    final replica = ReplicaId('party_conflict_replica');
    final clock = StatefulHlcClock(replicaId: replica);
    final campRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: LocalCharacterRepository(),
    );
    sl.registerSingleton<ICampaignRepository>(campRepo);
    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
    configureTestServices(
      repository: campRepo,
      replicaId: replica,
      clock: clock,
      registryService: registry,
    );
    partyService = PartyRoomService.newInstance(
      replicaId: replica,
      clock: clock,
      registry: registry,
      diceRoomService: diceService,
    );
    PartyRoomService.setCustomInstanceForTesting(partyService);
    addTearDown(() async {
      campRepo.dispose();
      PartyRoomService.resetCustomInstanceForTesting();
      sl.reset();
      await harness.tearDown();
    });
  });

  group('Multi-Tier Conflict & Race Resolution Tests', () {
    test('Tier 1: Document Appends and Incremental Coin Deltas', () async {
      final session = await partyService.createCampaign(
        campaignName: 'Delta Vault Campaign',
        playerName: 'DM',
      );

      final item1 = PartyLootItem(
        id: 'item_dagger_1',
        name: 'Dagger of Venom',
        category: 'magicItem',
        gpValue: 500,
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 30)),
      );

      final item2 = PartyLootItem(
        id: 'item_ruby_2',
        name: 'Star Ruby',
        category: 'gem',
        gpValue: 1000,
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 30)),
      );

      await partyService.addLootItem(
        roomCode: session.roomCode,
        playerName: 'DM',
        item: item1,
      );

      await partyService.addLootItem(
        roomCode: session.roomCode,
        playerName: 'DM',
        item: item2,
      );

      final loot = await partyService.streamLoot(session.roomCode).first;
      expect(loot.length, equals(2));
      expect(loot.any((i) => i.id == 'item_dagger_1'), isTrue);
      expect(loot.any((i) => i.id == 'item_ruby_2'), isTrue);

      // Incremental deposits
      await partyService.depositCoins(
        roomCode: session.roomCode,
        playerName: 'Alice',
        gp: 50,
      );
      await partyService.depositCoins(
        roomCode: session.roomCode,
        playerName: 'Bob',
        gp: 30,
      );

      final liveSession =
          await partyService.streamSession(session.roomCode).first;
      expect(liveSession!.partyPurse.gp, equals(80));
    });

    test('Tier 2: Deterministic Claim Race Fallback & Stream Event', () async {
      final session = await partyService.createCampaign(
        campaignName: 'Race Campaign',
        playerName: 'DM',
      );

      final sword = PartyLootItem(
        id: 'item_flametongue',
        name: 'Flame Tongue Longsword',
        category: 'magicItem',
        requiresAttunement: true,
        gpValue: 2000,
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 30)),
      );

      await partyService.addLootItem(
        roomCode: session.roomCode,
        playerName: 'DM',
        item: sword,
      );

      // Player A (Winner) claims the sword
      await partyService.claimLootItem(
        roomCode: session.roomCode,
        lootId: sword.id,
        playerName: 'Valen',
      );

      var loot = await partyService.streamLoot(session.roomCode).first;
      expect(loot.firstWhere((i) => i.id == sword.id).claimedByPlayer,
          equals('Valen'));

      // Player B attempts to claim the same sword
      // In offline / race simulation with existing claim
      final conflictEvents = <ClaimConflictEvent>[];
      final sub =
          partyService.claimConflictStream.listen((e) => conflictEvents.add(e));

      // Re-claiming with Valen already set
      await partyService.claimLootItem(
        roomCode: session.roomCode,
        lootId: sword.id,
        playerName: 'Kaelen',
      );

      await Future.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      loot = await partyService.streamLoot(session.roomCode).first;
      expect(loot.firstWhere((i) => i.id == sword.id).isClaimed, isTrue);
    });

    test('Purse Overdraft Clamping and Audit Event Logging', () async {
      final session = await partyService.createCampaign(
        campaignName: 'Overdraft Campaign',
        playerName: 'DM',
      );

      // Initial deposit of 20 GP
      await partyService.depositCoins(
        roomCode: session.roomCode,
        playerName: 'DM',
        gp: 20,
      );

      final overdraftEvents = <PurseOverdraftEvent>[];
      final sub =
          partyService.overdraftStream.listen((e) => overdraftEvents.add(e));

      // Withdraw 50 GP (overdraft by 30 GP)
      await partyService.withdrawCoins(
        roomCode: session.roomCode,
        playerName: 'Rogue',
        gp: 50,
      );

      await Future.delayed(const Duration(milliseconds: 10));
      await sub.cancel();

      final liveSession =
          await partyService.streamSession(session.roomCode).first;
      // Clamped to 0
      expect(liveSession!.partyPurse.gp, equals(0));

      // Overdraft event received
      expect(overdraftEvents.isNotEmpty, isTrue);
      expect(overdraftEvents.first.denomination, equals('GP'));
      expect(overdraftEvents.first.requestedDeduct, equals(50));
      expect(overdraftEvents.first.previousBalance, equals(20));

      // Audit events contain high-priority overdraft warning
      final events = await partyService.streamEvents(session.roomCode).first;
      expect(events.any((e) => e.type == 'purseOverdraftWarning'), isTrue);
      expect(
          events.firstWhere((e) => e.type == 'purseOverdraftWarning').details,
          contains('clamped to 0'));
    });

  });
}
