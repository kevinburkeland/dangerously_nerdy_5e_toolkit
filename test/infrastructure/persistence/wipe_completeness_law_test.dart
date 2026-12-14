import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_store_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/app_settings.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/custom_preset.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dice_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dpr/dpr_models.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart' as di;
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/fluff/entity_fluff_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_backup_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/dpr_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/homebrew_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/minion_session_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/preset_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/fake_blob_store.dart';
import '../../test_doubles/hive_test_harness.dart';

const List<String> _kExpectedBoxNames = <String>[
  AppDatabaseService.boxCharacters,
  AppDatabaseService.boxCampaignProfiles,
  AppDatabaseService.boxHomebrew,
  AppDatabaseService.boxHomebrewRaw,
  AppDatabaseService.boxMetadata,
];

// Minimal valid 1x1 JPEG bytes
final Uint8List _kValid1x1Jpeg = Uint8List.fromList(<int>[
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
  0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0xFF, 0xD9,
]);

Character _makeHero() {
  return Dnd5eCharacterFactory.create(
    const CharacterCreationRequest(
      languages: <String>[],
      baseSpeedFeet: null,
      characterName: 'Wipe Test Hero',
      ruleset: RulesetVersion.v2024,
      speciesRef: EntityReference.empty(
        refType: EntityType.species,
        slug: 'human',
        displayName: 'Human',
      ),
      backgroundRef: EntityReference.empty(
        refType: EntityType.background,
        slug: 'acolyte',
        displayName: 'Acolyte',
      ),
      startingClassSlug: 'fighter',
      startingClassDisplayName: 'Fighter',
      startingClassHitDie: 'd10',
      baseScores: AbilityScores.standardArray(),
      bonusScores: AbilityScores(strength: 2, constitution: 1),
    ),
  ).copyWith(
    id: const EntityId(slug: 'wipe_hero_1', ruleset: RulesetVersion.v2024),
    name: 'Wipe Test Hero',
  );
}

Future<void> _seedEveryStore(FakeBlobStore blobStore) async {
  final now = DateTime.utc(2026, 12, 10);

  // 1. Character + active character id
  final charSvc = CharacterPersistenceService();
  await charSvc.saveCharacter(_makeHero());
  await charSvc.saveActiveCharacterId('wipe_hero_1');

  // 2. Campaign profile + campaign registry (with hostKey)
  final replicaId = ReplicaId('wipe_test_node');
  final campRepo = LocalCampaignRepository(
    db: AppDatabaseService.instance,
    replicaId: replicaId,
    clock: StatefulHlcClock(replicaId: replicaId),
  );
  await campRepo.putProfile(
    CampaignProfile(
      id: 'wipe_camp_1',
      name: 'Wipe Campaign',
      edition: const RulesetIdentifier('v2024'),
      createdAt: now,
      lastPlayedAt: now,
      roomState: const RoomNodeState.empty(),
      nodeId: 'wipe_test_node',
    ),
  );
  await CampaignRegistryService().saveMembership(
    CampaignMembership(
      roomCode: 'WIPE01',
      campaignName: 'Wipe Campaign',
      role: CampaignRole.host,
      hostKey: 'top-secret-host-key-wipe',
      lastPlayed: now,
    ),
  );

  // 3. Homebrew (spell)
  await HomebrewPersistenceService().saveCustomSpell(
    Spell.singleEdition(
      id: const EntityId(slug: 'hb_wipe_spell', ruleset: RulesetVersion.homebrew),
      name: 'Wipe Spark',
      level: 1,
      school: 'Evocation',
      castingTime: const CastingTime(cost: 1, actionType: ActionType.action),
      duration: const SpellDuration(type: DurationType.instantaneous),
      range: '30 feet',
      components: const SpellComponents(v: true),
      descriptionMarkdown: 'Test spell.',
    ),
  );

  // 4. Dice preset
  await PresetService().savePreset(
    CustomPreset(
      id: 'preset_wipe_1',
      name: 'Wipe Roll',
      modifier: 3,
      dieType: DieType.d6,
      count: 2,
    ),
  );

  // 5. DPR build
  await DprPersistenceService().saveProfileToLibrary(
    const DprCombatantProfile(
      id: 'dpr_wipe_1',
      name: 'Wipe Striker',
    ),
  );

  // 6. Minion session
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('minion_persisted_sessions_v1', '{"wipe_session": {}}');

  // 7. Fluff + user note
  EntityFluffService().setUserNotes('spell', 'fireball', 'Remember range');

  // 8. Settings
  await SettingsProvider.writeToPrefs(
    prefs,
    const AppSettings(
      hapticLevel: HapticFeedbackLevel.off,
      oledPitchBlack: true,
    ),
  );

  // 9. Unknown SharedPreferences key + raw key in every Hive box
  await prefs.setString('unknown_extra_pref_key', 'should_be_wiped');
  for (final boxName in _kExpectedBoxNames) {
    await AppDatabaseService.instance.put(boxName, 'raw_sentinel_$boxName', 'v');
  }

  // 10. Map image blob
  final hash = sha256.convert(_kValid1x1Jpeg).toString();
  final ref = BlobRef(
    sha256Hex: hash,
    byteSize: _kValid1x1Jpeg.length,
    width: 1,
    height: 1,
    format: BlobFormat.jpeg,
  );
  await blobStore.put(ref, _kValid1x1Jpeg, campaignId: 'wipe_camp_1');
}

void main() {
  final harness = HiveTestHarness();
  late FakeBlobStore blobStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await harness.setUp('wipe_law_');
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

  test('control: without wipe, every seeded store contains data', () async {
    await _seedEveryStore(blobStore);
    for (final boxName in _kExpectedBoxNames) {
      expect(
        AppDatabaseService.instance.getKeys(boxName),
        isNotEmpty,
        reason: 'Control: box $boxName must be seeded',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isNotEmpty);
    expect(blobStore.count, greaterThan(0));
  });

  test('wipe completeness law: nothing survives clearAllAppData', () async {
    await _seedEveryStore(blobStore);

    await AppBackupService().clearAllAppData();

    // (a) Every Hive box is empty
    final nonEmptyBoxes = <String>[];
    for (final boxName in _kExpectedBoxNames) {
      final keys = AppDatabaseService.instance.getKeys(boxName);
      if (keys.isNotEmpty) {
        nonEmptyBoxes.add('$boxName (${keys.length} keys: $keys)');
      }
    }
    expect(
      nonEmptyBoxes,
      isEmpty,
      reason: 'Boxes still had data after Delete Everything: $nonEmptyBoxes',
    );

    // (b) SharedPreferences has no keys
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty, reason: 'SharedPreferences still had keys');

    // (c) Blob store has no blobs
    expect(blobStore.count, equals(0), reason: 'Blob store still had map blobs');

    // (d) Fresh service loads return empty / defaults
    expect(await CharacterPersistenceService().loadCharacters(), isEmpty);
    expect(await CharacterPersistenceService().loadActiveCharacterId(), isNull);
    final freshReplica = ReplicaId('wipe_test_node_2');
    final freshCampRepo = LocalCampaignRepository(
      db: AppDatabaseService.instance,
      replicaId: freshReplica,
      clock: StatefulHlcClock(replicaId: freshReplica),
    );
    expect(await freshCampRepo.loadAllProfiles(), isEmpty);
    expect(await PresetService().loadCustomPresets(), isEmpty);
    expect(await DprPersistenceService().loadSavedProfiles(), isEmpty);
    expect(MinionSessionService().getSession('wipe_session'), isNull);
    expect(
      SettingsProvider.hydrateFromPrefs(prefs).oledPitchBlack,
      equals(const AppSettings().oledPitchBlack),
    );
  });
}
