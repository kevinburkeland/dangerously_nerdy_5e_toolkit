import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party/campaign_dialogs/add_loot_item_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../../test_doubles/fake_room_document_port.dart';
import '../../../test_doubles/hive_test_harness.dart';
import '../../../test_doubles/service_test_configurator.dart';

void main() {
  testWidgets(
    'Fix 5.3: AddLootItemDialog shows exact vault-full SnackBar when vault holds 200 active items',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final harness = HiveTestHarness();
      await harness.setUpInMemory();
      final replica = ReplicaId('step5_dialog_replica');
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
      );
      final partyService = PartyRoomService.newInstance(
        replicaId: replica,
        clock: clock,
        diceRoomService: createBoundTestDiceRoomService(),
      );
      PartyRoomService.setCustomInstanceForTesting(partyService);
      addTearDown(() async {
        campRepo.dispose();
        PartyRoomService.resetCustomInstanceForTesting();
        resetTestServices();
        sl.reset();
        await harness.tearDown();
      });

      const roomCode = 'DLG53';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Full Vault Dialog',
        playerName: 'DM',
      );
      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      final now = DateTime.utc(2026, 12, 7);
      await campRepo.updateProfile(profile.id, (current) {
        var working = current;
        for (var i = 0; i < CampaignProfile.maxPartyLootItems; i++) {
          final item = PartyLootItem(
            id: 'full_$i',
            name: 'Item $i',
            createdAt: now,
            expiresAt: now.add(const Duration(days: 30)),
          );
          working = working.withPartyLootItem(
            item.id,
            encodeLootItem(item),
            clock.nextTimestamp(),
          );
        }
        return working;
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AddLootItemDialog.show(
                  context,
                  roomCode: roomCode,
                  playerName: 'DM',
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Overflow Gem');
      await tester.tap(find.text('Add to Vault'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The party vault is full (200 items). Move items to the trash to make room.',
        ),
        findsOneWidget,
      );
    },
  );
}
