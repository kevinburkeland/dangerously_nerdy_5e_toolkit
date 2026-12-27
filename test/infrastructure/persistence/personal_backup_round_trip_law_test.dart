import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_store_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/app_settings.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/custom_preset.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dice_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dpr/dpr_models.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart' as di;
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/fluff/entity_fluff_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_backup_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_backup_settings_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/dpr_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/homebrew_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/preset_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/fake_blob_store.dart';
import '../../test_doubles/hive_test_harness.dart';

const String _kSecretHostKey = 'SUPER_SECRET_HOST_KEY_99999';

final Uint8List _kValid1x1Jpeg = Uint8List.fromList(<int>[
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
  0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0xFF, 0xD9,
]);

Character _makeHero(String slug, String name) {
  return Dnd5eCharacterFactory.create(
    CharacterCreationRequest(
      languages: const <String>[],
      baseSpeedFeet: null,
      characterName: name,
      ruleset: RulesetVersion.v2024,
      speciesRef: const EntityReference.empty(
        refType: EntityType.species,
        slug: 'human',
        displayName: 'Human',
      ),
      backgroundRef: const EntityReference.empty(
        refType: EntityType.background,
        slug: 'acolyte',
        displayName: 'Acolyte',
      ),
      startingClassSlug: 'fighter',
      startingClassDisplayName: 'Fighter',
      startingClassHitDie: 'd10',
      baseScores: const AbilityScores.standardArray(),
      bonusScores: const AbilityScores(strength: 2, constitution: 1),
    ),
  ).copyWith(
    id: EntityId(slug: slug, ruleset: RulesetVersion.v2024),
    name: name,
  );
}

void main() {
  final harness = HiveTestHarness();
  late FakeBlobStore blobStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await harness.setUp('backup_rt_law_');
    blobStore = FakeBlobStore();
    if (di.sl.isRegistered<BlobStorePort>()) {
      di.sl.unregister<BlobStorePort>();
    }
    di.sl.registerSingleton<BlobStorePort>(blobStore);
  });

  tearDown(() async {
    if (di.sl.isRegistered<BlobStorePort>()) {
      di.sl.unregister<BlobStorePort>();
    }
    await harness.tearDown();
  });

  test(
    'personal backup round-trip and privacy law: characters and homebrew survive export-wipe-import, campaigns and secrets never leak',
    () async {
      final now = DateTime.utc(2026, 12, 10);

      // Seed characters
      final hero = _makeHero('backup_hero_1', 'Elara Vance');
      await CharacterPersistenceService().saveCharacter(hero);

      // Seed campaign + host secret
      final replicaId = ReplicaId('backup_law_node');
      final campRepo = LocalCampaignRepository(
        db: AppDatabaseService.instance,
        replicaId: replicaId,
        clock: StatefulHlcClock(replicaId: replicaId),
      );
      await campRepo.putProfile(
        CampaignProfile(
          id: 'secret_camp_id',
          name: 'Secret DM Campaign',
          edition: const RulesetIdentifier('v2024'),
          createdAt: now,
          lastPlayedAt: now,
          roomState: const RoomNodeState.empty(),
          nodeId: 'backup_law_node',
        ),
      );
      await CampaignRegistryService().saveMembership(
        CampaignMembership(
          roomCode: 'SEC999',
          campaignName: 'Secret DM Campaign',
          role: CampaignRole.host,
          hostKey: _kSecretHostKey,
          lastPlayed: now,
        ),
      );

      // Seed homebrew, preset, DPR build, note, settings, blob
      await HomebrewPersistenceService().saveCustomSpell(
        Spell.singleEdition(
          id: const EntityId(slug: 'hb_rt_spell', ruleset: RulesetVersion.homebrew),
          name: 'Backup Bolt',
          level: 2,
          school: 'Evocation',
          castingTime: const CastingTime(cost: 1, actionType: ActionType.action),
          duration: const SpellDuration(type: DurationType.instantaneous),
          range: '60 feet',
          components: const SpellComponents(v: true, s: true),
          descriptionMarkdown: 'Backup test spell.',
        ),
      );
      await PresetService().savePreset(
        CustomPreset(
          id: 'preset_rt_1',
          name: 'Backup Roll',
          modifier: 5,
          dieType: DieType.d20,
          count: 1,
        ),
      );
      await DprPersistenceService().saveProfileToLibrary(
        const DprCombatantProfile(
          id: 'dpr_rt_1',
          name: 'Backup Archer',
        ),
      );
      EntityFluffService().setUserNotes('spell', 'shield', 'Always prepare');

      await blobStore.put(
        BlobRef(
          sha256Hex: sha256.convert(_kValid1x1Jpeg).toString(),
          byteSize: _kValid1x1Jpeg.length,
          width: 1,
          height: 1,
          format: BlobFormat.jpeg,
        ),
        _kValid1x1Jpeg,
        campaignId: 'secret_camp_id',
      );

      const seededSettings = AppSettings(
        hapticLevel: HapticFeedbackLevel.off,
        oledPitchBlack: true,
      );

      // Fix 3.3 privacy extension: seed a membership with a known JoinSecret
      final seededSecret =
          JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
      final seededSecretBody = seededSecret.revealForInviteLink
          .substring(JoinSecret.prefix.length);
      final seededSecretMembership = CampaignMembership(
        roomCode: seededSecret.roomId,
        campaignName: 'Secret Invite Campaign',
        role: CampaignRole.host,
        hostKey: _kSecretHostKey,
        joinSecret: seededSecret,
        lastPlayed: DateTime.utc(2026, 12, 26),
      );
      // Control: the seeded membership's own toMap() text DOES contain the body
      expect(
        jsonEncode(seededSecretMembership.toMap()),
        contains(seededSecretBody),
      );
      await CampaignRegistryService()
          .saveMembership(seededSecretMembership);

      // Export
      final exportedJson =
          await AppBackupService().exportFullBackupJson(seededSettings);

      // Privacy law: no campaign secret in exported JSON
      expect(exportedJson.contains(_kSecretHostKey), isFalse);
      expect(exportedJson.contains('secret_camp_id'), isFalse);
      expect(exportedJson.contains('SEC999'), isFalse);
      expect(exportedJson.contains(seededSecret.revealForInviteLink), isFalse);
      expect(exportedJson.contains(seededSecretBody), isFalse);
      expect(exportedJson.contains(seededSecret.roomId), isFalse);

      // Exported JSON contains characters and data for every inFullBackup: true inventory entry
      final decoded = jsonDecode(exportedJson) as Map<String, Object?>;
      expect(decoded['schemaVersion'], equals(AppBackupService.currentSchemaVersion));
      expect(
        decoded['characters'],
        isA<List<Object?>>(),
        reason: 'Exported personal backup must include a characters list',
      );
      expect(
        (decoded['characters']! as List<Object?>).length,
        equals(1),
        reason: 'Exported personal backup must include the seeded character',
      );
      expect((decoded['customSpells']! as List<Object?>).length, equals(1));
      expect((decoded['dicePresets']! as List<Object?>).length, equals(1));
      expect((decoded['dprProfiles']! as List<Object?>).length, equals(1));
      expect((decoded['userNotesData']! as Map<String, Object?>).isNotEmpty, isTrue);
      expect((decoded['settings']! as Map<String, Object?>).isNotEmpty, isTrue);

      // Wipe everything
      for (final boxName in <String>[
        AppDatabaseService.boxCharacters,
        AppDatabaseService.boxCampaignProfiles,
        AppDatabaseService.boxHomebrew,
        AppDatabaseService.boxHomebrewRaw,
        AppDatabaseService.boxMetadata,
      ]) {
        await AppDatabaseService.instance.clearBox(boxName);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      PresetService().clearCache();
      await blobStore.releaseCampaign('secret_camp_id');

      // Import
      final restore =
          await AppBackupService().importFullBackupJson(exportedJson);
      expect(restore.success, isTrue, reason: restore.errorMessage);

      // Verify inFullBackup: true entries came back
      final loadedChars = await CharacterPersistenceService().loadCharacters();
      expect(
        loadedChars.map((c) => c.id.slug).toList(),
        equals(<String>['backup_hero_1']),
        reason: 'Seeded character must round-trip through personal backup',
      );
      expect(loadedChars.first.name, equals('Elara Vance'));

      final loadedPresets = await PresetService().loadCustomPresets();
      expect(loadedPresets.map((p) => p.id).toList(), equals(<String>['preset_rt_1']));

      final loadedDpr = await DprPersistenceService().loadSavedProfiles();
      expect(loadedDpr.map((d) => d.id).toList(), equals(<String>['dpr_rt_1']));

      final restoredSettings = SettingsProvider.hydrateFromPrefs(prefs);
      expect(restoredSettings.oledPitchBlack, isTrue);
      expect(restoredSettings.hapticLevel, equals(HapticFeedbackLevel.off));

      // Verify inFullBackup: false entries did NOT come back
      final freshReplica = ReplicaId('backup_law_node_2');
      final freshCampRepo = LocalCampaignRepository(
        db: AppDatabaseService.instance,
        replicaId: freshReplica,
        clock: StatefulHlcClock(replicaId: freshReplica),
      );
      expect(await freshCampRepo.loadAllProfiles(), isEmpty);
      expect(blobStore.count, equals(0));
    },
  );

  test('schema version 3 backup (without characters) still imports cleanly', () async {
    final v3BackupJson = jsonEncode(<String, Object?>{
      'schemaVersion': 3,
      'exportedAt': '2026-12-10T00:00:00.000Z',
      'settings': encodeAppBackupSettings(
        const AppSettings(oledPitchBlack: true),
      ),
      'dicePresets': <Object?>[],
      'dprProfiles': <Object?>[],
      'customSpells': <Object?>[],
      'customMonsters': <Object?>[],
      'customItems': <Object?>[],
      'customClasses': <Object?>[],
      'customSubclasses': <Object?>[],
      'customRaces': <Object?>[],
      'customSubraces': <Object?>[],
      'customFeats': <Object?>[],
      'customBackgrounds': <Object?>[],
      'customOtherEntries': <Object?>[],
      'fluffData': <String, Object?>{},
      'userNotesData': <String, Object?>{'spell_fireball': 'v3 note'},
    });

    final result = await AppBackupService().importFullBackupJson(v3BackupJson);
    expect(result.success, isTrue, reason: result.errorMessage);
    final prefs = await SharedPreferences.getInstance();
    expect(SettingsProvider.hydrateFromPrefs(prefs).oledPitchBlack, isTrue);
  });
}
