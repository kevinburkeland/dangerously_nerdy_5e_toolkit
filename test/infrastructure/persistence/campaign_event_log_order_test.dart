import 'package:dangerously_nerdy_5e_toolkit/application/services/combat_encounter_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/campaign_profile_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/dm_dashboard_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/fake_blob_store.dart';
import '../../test_doubles/fake_campaign_repository.dart';

class _EmptyCharacterRepo extends Fake implements ICharacterRepository<Character> {
  @override
  Future<List<Character>> loadCharacters() async => const [];

  @override
  Future<List<Character>> getCharactersByIds(List<String> ids) async => const [];
}

class _FakeCombatEncounterService extends Fake implements CombatEncounterService {}

void main() {
  tearDown(() {
    CampaignProfileService.fullResetForTesting();
  });

  test(
    'Fix 3.4: logCampaignEvent and DmDashboardController roster removal keep changeLog in canonical (timestamp, id) join order',
    () async {
      final repo = FakeCampaignRepository();
      final replicaId = ReplicaId('node_order_1');
      final clock = StatefulHlcClock(replicaId: replicaId);
      final ts = clock.nextTimestamp();
      final profile = CampaignProfile.initial(
        id: 'camp_order_1',
        name: 'Order Check',
        nodeId: replicaId.value,
      ).copyWith(
        partyRoster: const CrdtOrSet<String>.empty().add('char_1', 'char_1', ts),
      );
      await repo.putProfile(profile);
      await repo.setActiveProfileId(profile.id);
      CampaignProfileService.configure(
        repository: repo,
        clock: clock,
        replicaId: replicaId,
        registryService: CampaignRegistryService(),
        blobStoreProvider: () => FakeBlobStore(),
      );

      await CampaignProfileService().logCampaignEvent(
        characterId: 'char_1',
        characterName: 'Lyra Vale',
        type: 'featAdded',
        details: 'Added Alert',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await CampaignProfileService().logCampaignEvent(
        characterId: 'char_1',
        characterName: 'Lyra Vale',
        type: 'levelUp',
        details: 'Reached level 2',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));

      final dmController = DmDashboardController(
        replicaId: replicaId,
        clock: clock,
        campaignRepository: repo,
        characterRepository: _EmptyCharacterRepo(),
        combatEncounterService: _FakeCombatEncounterService(),
      );
      await dmController.loadData();
      await dmController.removeCharacterFromParty('char_1');

      final updated = (await repo.getProfile(profile.id))!;
      expect(updated.changeLog, hasLength(3));

      final selfJoined = CampaignProfile.join(updated, updated);
      expect(
        updated.changeLog,
        equals(selfJoined.changeLog),
        reason: 'changeLog must be in canonical ascending (timestamp, id) order matching join',
      );
      for (var i = 1; i < updated.changeLog.length; i++) {
        final prev = updated.changeLog[i - 1];
        final curr = updated.changeLog[i];
        final cmp = prev.timestamp.compareTo(curr.timestamp);
        expect(
          cmp < 0 || (cmp == 0 && prev.id.compareTo(curr.id) <= 0),
          isTrue,
          reason: 'changeLog out of ascending (timestamp, id) order at index $i',
        );
      }
      dmController.dispose();
    },
  );
}
