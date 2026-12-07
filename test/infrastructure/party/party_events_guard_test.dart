import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Step 4 guard: streamEvents emits roomCreate, coinDeposit, and itemAdd newest first with types and details',
    () async {
      SharedPreferences.setMockInitialValues({});
      final harness = HiveTestHarness();
      await harness.setUpInMemory();
      final replica = ReplicaId('step4_events_guard_replica');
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

      const roomCode = 'EVGRD4';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Event Guard Campaign',
        playerName: 'DM',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      await partyService.depositCoins(
        roomCode: roomCode,
        playerName: 'Lyra Vale',
        gp: 25,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      final now = DateTime.utc(2026, 12, 7, 12, 0);
      await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'Lyra Vale',
        item: PartyLootItem(
          id: 'loot_guard_1',
          name: 'Silver Ring',
          category: 'gem',
          count: 1,
          gpValue: 50,
          createdAt: now,
          expiresAt: now.add(const Duration(days: 30)),
        ),
      );

      final latest = await partyService.streamEvents(roomCode).first;
      expect(latest.length, greaterThanOrEqualTo(3));
      expect(
        latest.take(3).map((e) => e.type).toList(),
        equals(['itemAdd', 'coinDeposit', 'roomCreate']),
      );
      expect(latest[0].details, contains('Silver Ring'));
      expect(latest[1].details, contains('25'));
      expect(latest[2].details, contains('Event Guard Campaign'));
    },
  );
}
