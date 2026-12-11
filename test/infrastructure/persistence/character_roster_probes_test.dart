import 'dart:convert';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/hive_test_harness.dart';

const String _kRosterKey = 'saved_characters_roster_v1';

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

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await harness.setUp('roster_probes_');
  });

  tearDown(() async {
    await harness.tearDown();
  });

  group('Fix 4.3 Probe (a): saveCharacter before loadCharacters with legacy SharedPreferences roster', () {
    test('CharacterPersistenceService preserves legacy SharedPreferences roster on first save', () async {
      final legacy1 = _makeHero('legacy_1', 'Legacy One').toMap();
      final legacy2 = _makeHero('legacy_2', 'Legacy Two').toMap();
      SharedPreferences.setMockInitialValues(<String, Object>{
        _kRosterKey: jsonEncode(<Object?>[legacy1, legacy2]),
      });
      await AppDatabaseService.instance.delete(
        AppDatabaseService.boxCharacters,
        _kRosterKey,
      );

      final service = CharacterPersistenceService();
      await service.saveCharacter(_makeHero('new_3', 'New Three'));

      final loaded = await service.loadCharacters();
      expect(
        loaded.map((c) => c.id.slug).toSet(),
        equals(<String>{'legacy_1', 'legacy_2', 'new_3'}),
      );
    });

    test('LocalCharacterRepository preserves legacy SharedPreferences roster on first save', () async {
      final legacy1 = _makeHero('legacy_1', 'Legacy One').toMap();
      final legacy2 = _makeHero('legacy_2', 'Legacy Two').toMap();
      SharedPreferences.setMockInitialValues(<String, Object>{
        _kRosterKey: jsonEncode(<Object?>[legacy1, legacy2]),
      });
      await AppDatabaseService.instance.delete(
        AppDatabaseService.boxCharacters,
        _kRosterKey,
      );

      final repo = LocalCharacterRepository();
      await repo.saveCharacter(_makeHero('new_3', 'New Three'));

      final loaded = await repo.loadCharacters();
      expect(
        loaded.map((c) => c.id.slug).toSet(),
        equals(<String>{'legacy_1', 'legacy_2', 'new_3'}),
      );
    });
  });

  group('Fix 4.3 Probe (b): 20 concurrent saves across both classes', () {
    test('20 concurrent saves of distinct new characters all persist', () async {
      final service = CharacterPersistenceService();
      final repo = LocalCharacterRepository();

      final futures = <Future<void>>[];
      for (var i = 0; i < 20; i++) {
        final hero = _makeHero('concurrent_$i', 'Concurrent Hero $i');
        if (i.isEven) {
          futures.add(service.saveCharacter(hero));
        } else {
          futures.add(repo.saveCharacter(hero));
        }
      }
      await Future.wait(futures);

      final loaded = await service.loadCharacters();
      final slugs = loaded.map((c) => c.id.slug).toSet();
      expect(slugs.length, equals(20), reason: 'Expected 20 characters, got ${slugs.length}: $slugs');
      for (var i = 0; i < 20; i++) {
        expect(slugs.contains('concurrent_$i'), isTrue);
      }
    });
  });
}
