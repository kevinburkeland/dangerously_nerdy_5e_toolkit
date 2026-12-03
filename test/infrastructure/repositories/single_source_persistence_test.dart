import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/app_services.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';

class _RecordingDatabaseService extends AppDatabaseService {
  final Map<String, Map<String, dynamic>> writtenData = {};
  int putCalls = 0;
  int deleteCalls = 0;

  _RecordingDatabaseService() : super.custom();

  @override
  Future<void> put(String boxName, String key, dynamic value) async {
    putCalls++;
    writtenData.putIfAbsent(boxName, () => {})[key] = value;
  }

  @override
  Future<void> putAll(String boxName, Map<String, dynamic> entries) async {
    putCalls += entries.length;
    writtenData.putIfAbsent(boxName, () => {}).addAll(entries);
  }

  @override
  dynamic get(String boxName, String key, {dynamic defaultValue}) {
    return writtenData[boxName]?[key] ?? defaultValue;
  }

  @override
  Future<void> delete(String boxName, String key) async {
    deleteCalls++;
    writtenData[boxName]?.remove(key);
  }

  @override
  Future<void> deleteAll(String boxName, Iterable<String> keys) async {
    deleteCalls += keys.length;
    for (final k in keys) {
      writtenData[boxName]?.remove(k);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingDatabaseService mockDb;
  late LocalCharacterRepository charRepo;
  late LocalCampaignRepository campRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockDb = _RecordingDatabaseService();
    charRepo = LocalCharacterRepository(db: mockDb);
    campRepo = LocalCampaignRepository(
        replicaId: ReplicaId('test_camp_node'),
        clock: StatefulHlcClock(replicaId: ReplicaId('test_camp_node')),
        db: mockDb,
        characterRepo: charRepo);
  });

  tearDown(() async {
    await AppServices.instance.debouncedStorage.flushAll();
    campRepo.dispose();
  });

  final testHero = Character(
    languages: const [],
    baseSpeedFeet: null,
    id: const EntityId(slug: 'char_test_hero', ruleset: RulesetVersion.v2024),
    name: 'Thorek Ironbreaker',
    speciesRef: const EntityReference.empty(
        refType: EntityType.species, slug: 'dwarf', displayName: 'Dwarf'),
    baseScores: const AbilityScores(
        strength: 14,
        dexterity: 10,
        constitution: 14,
        intelligence: 10,
        wisdom: 10,
        charisma: 10),
    progression: const CharacterProgression(classes: []),
    resources: const CharacterResourcePool(),
  );

  final legacyHero = Character(
    languages: const [],
    baseSpeedFeet: null,
    id: const EntityId(slug: 'legacy_wizard', ruleset: RulesetVersion.v2024),
    name: 'Alden the Grey',
    speciesRef: const EntityReference.empty(
        refType: EntityType.species, slug: 'human', displayName: 'Human'),
    baseScores: const AbilityScores(
        strength: 10,
        dexterity: 10,
        constitution: 10,
        intelligence: 16,
        wisdom: 14,
        charisma: 12),
    progression: const CharacterProgression(classes: []),
    resources: const CharacterResourcePool(),
  );

  group('Single-Source Persistence Verification Tests', () {
    test(
        'saveCharacter writes to AppDatabaseService box and bypasses SharedPreferences',
        () async {
      final initialPrefs = await SharedPreferences.getInstance();
      expect(initialPrefs.getKeys(), isEmpty);

      await charRepo.saveCharacter(testHero);
      // Flush debounced write
      await AppServices.instance.debouncedStorage.flushAll();

      // Verify database write
      expect(mockDb.writtenData.containsKey(AppDatabaseService.boxCharacters),
          isTrue);
      final charBox = mockDb.writtenData[AppDatabaseService.boxCharacters]!;
      expect(charBox.containsKey('saved_characters_roster_v1'), isTrue);
      final rawList = charBox['saved_characters_roster_v1'] as List<dynamic>;
      expect(rawList.length, equals(1));
      expect(rawList.first['name'], equals('Thorek Ironbreaker'));

      // Verify SharedPreferences received zero writes
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty,
          reason:
              'No SharedPreferences setString/put calls should occur during standard saveCharacter');
    });

    test(
        'saveProfile writes to AppDatabaseService box and bypasses SharedPreferences',
        () async {
      final initialPrefs = await SharedPreferences.getInstance();
      expect(initialPrefs.getKeys(), isEmpty);

      final profile = CampaignProfile.defaultProfile(
        id: 'camp_iron_peaks',
        name: 'Iron Peaks Campaign',
        nodeId: 'test_node',
        timestamp: const HybridLogicalClock(physicalTime: 1000, logicalCounter: 0, nodeId: 'test_node'),
      );

      await campRepo.saveProfileImmediate(profile);

      // Verify database write
      expect(
          mockDb.writtenData
              .containsKey(AppDatabaseService.boxCampaignProfiles),
          isTrue);
      final campBox =
          mockDb.writtenData[AppDatabaseService.boxCampaignProfiles]!;
      expect(
          campBox.containsKey('dn5e_campaign_profile_camp_iron_peaks'), isTrue);

      // Verify SharedPreferences received zero writes
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty,
          reason:
              'No SharedPreferences setString/setStringList calls should occur during standard saveProfile');
    });

    test(
        'retains SharedPreferences read strictly inside load methods as one-time legacy fallback',
        () async {
      final legacyJson =
          json.encode([CharacterDto.fromDomain(legacyHero).toMap()]);

      // Seed SharedPreferences with legacy roster
      SharedPreferences.setMockInitialValues({
        'saved_characters_roster_v1': legacyJson,
      });

      // DB is initially empty
      expect(mockDb.writtenData[AppDatabaseService.boxCharacters], isNull);

      // Load characters should fallback to SharedPreferences and migrate to DB
      final loaded = await charRepo.loadCharacters();
      expect(loaded.length, equals(1));
      expect(loaded.first.name, equals('Alden the Grey'));

      // Flushed to database box during migration
      expect(
          mockDb.writtenData[AppDatabaseService.boxCharacters]
              ?['saved_characters_roster_v1'],
          isNotNull);
    });
  });
}
