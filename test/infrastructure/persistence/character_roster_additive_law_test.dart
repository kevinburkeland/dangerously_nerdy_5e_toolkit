import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/ports/i_character_repository.dart';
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

List<Object?> _readRawRoster() {
  final raw = AppDatabaseService.instance.get(
    AppDatabaseService.boxCharacters,
    _kRosterKey,
  );
  if (raw is List) return List<Object?>.from(raw);
  if (raw is String && raw.isNotEmpty) {
    final decoded = jsonDecode(raw);
    if (decoded is List) return List<Object?>.from(decoded);
  }
  return <Object?>[];
}

String? _recordIdSlug(Object? rawItem) {
  if (rawItem is Map) {
    final idField = rawItem['id'];
    if (idField is Map && idField['slug'] != null) {
      return idField['slug'].toString();
    }
    if (idField is String && idField.isNotEmpty) {
      return idField;
    }
  }
  return null;
}

Future<int> _runLawAgainst(
  String label,
  ICharacterRepository<Character> repo,
) async {
  const seedCount = 100;
  var totalNameCollisions = 0;

  for (var seed = 0; seed < seedCount; seed++) {
    final rng = Random(seed + (label == 'repo' ? 10000 : 0));

    // Seed mixed raw roster: map id, string id, id-less record, malformed record.
    final mapIdHero = _makeHero('map_id_$seed', 'MapHero $seed').toMap();
    final strIdHero = _makeHero('str_id_$seed', 'StrHero $seed').toMap()
      ..['id'] = 'str_id_$seed';
    final idLessHero = _makeHero('tmp', 'IdLessHero $seed').toMap()
      ..remove('id');
    final malformed = <String, Object?>{
      'id': <String, Object?>{'slug': 'malformed_$seed', 'ruleset': 'v2024'},
      'name': 'Broken $seed',
      'baseScores': 'not_a_map_at_all',
      'progression': 12345,
    };

    final initialRaw = <Object?>[mapIdHero, strIdHero, idLessHero, malformed];
    await AppDatabaseService.instance.put(
      AppDatabaseService.boxCharacters,
      _kRosterKey,
      initialRaw,
    );
    final malformedJson = jsonEncode(malformed);

    final knownIds = <String>['map_id_$seed', 'str_id_$seed'];
    final collisionNames = <String>[
      'map_id_$seed',
      'str_id_$seed',
      'MapHero $seed',
      'StrHero $seed',
      'IdLessHero $seed',
      'malformed_$seed',
    ];

    var freshCounter = 0;
    var seedCollisions = 0;

    // 4 single saves per seed (guaranteed at least 1 name collision per seed)
    for (var step = 0; step < 4; step++) {
      final before = _readRawRoster();
      final beforeJson = before.map(jsonEncode).toList();

      final isFresh = step == 0 || rng.nextBool();
      final slug = isFresh
          ? 'fresh_${seed}_${freshCounter++}'
          : knownIds[rng.nextInt(knownIds.length)];

      // Step 0 ALWAYS forces a fresh character whose name equals another record's id.
      final String name;
      if (step == 0) {
        name = 'map_id_$seed';
        seedCollisions++;
        totalNameCollisions++;
      } else if (rng.nextBool()) {
        name = collisionNames[rng.nextInt(collisionNames.length)];
        seedCollisions++;
        totalNameCollisions++;
      } else {
        name = 'UniqueName_${seed}_$step';
      }

      final char = _makeHero(slug, name);
      await repo.saveCharacter(char);

      final after = _readRawRoster();
      final afterJson = after.map(jsonEncode).toList();

      // (c) Malformed record must remain byte-identical.
      expect(
        afterJson.contains(malformedJson),
        isTrue,
        reason: '[$label seed=$seed step=$step] malformed record was lost or modified',
      );

      if (isFresh) {
        knownIds.add(slug);
        // (a) Fresh id adds exactly 1 record and leaves all previous records byte-identical.
        expect(
          after.length,
          equals(before.length + 1),
          reason: '[$label seed=$seed step=$step] fresh id "$slug" (name="$name") '
              'changed roster length from ${before.length} to ${after.length} '
              '(expected ${before.length + 1})',
        );
        for (var i = 0; i < beforeJson.length; i++) {
          expect(
            afterJson[i],
            equals(beforeJson[i]),
            reason: '[$label seed=$seed step=$step] fresh save modified existing record $i',
          );
        }
      } else {
        // (b) Reused id replaces exactly that record and leaves every other record byte-identical.
        expect(
          after.length,
          equals(before.length),
          reason: '[$label seed=$seed step=$step] reused id "$slug" changed roster length',
        );
        final expectedIdx = before.indexWhere((r) => _recordIdSlug(r) == slug);
        expect(expectedIdx, greaterThanOrEqualTo(0));
        for (var i = 0; i < beforeJson.length; i++) {
          if (i == expectedIdx) continue;
          expect(
            afterJson[i],
            equals(beforeJson[i]),
            reason: '[$label seed=$seed step=$step] reused-id save modified unrelated record $i',
          );
        }
      }
    }

    // Batch saveCharacters: 1 fresh (with colliding name) + 1 existing id
    final batchBefore = _readRawRoster();
    final batchBeforeJson = batchBefore.map(jsonEncode).toList();
    final batchFreshSlug = 'batch_fresh_$seed';
    final batchExistingSlug = 'str_id_$seed';
    final batchChars = <Character>[
      _makeHero(batchFreshSlug, 'str_id_$seed'),
      _makeHero(batchExistingSlug, 'Updated StrHero $seed'),
    ];
    totalNameCollisions++;
    seedCollisions++;

    await repo.saveCharacters(batchChars);
    final batchAfter = _readRawRoster();
    final batchAfterJson = batchAfter.map(jsonEncode).toList();

    expect(
      batchAfter.length,
      equals(batchBefore.length + 1),
      reason: '[$label seed=$seed batch] expected +1 record',
    );
    expect(
      batchAfterJson.contains(malformedJson),
      isTrue,
      reason: '[$label seed=$seed batch] malformed record lost',
    );
    final existingIdx =
        batchBefore.indexWhere((r) => _recordIdSlug(r) == batchExistingSlug);
    for (var i = 0; i < batchBeforeJson.length; i++) {
      if (i == existingIdx) continue;
      expect(
        batchAfterJson[i],
        equals(batchBeforeJson[i]),
        reason: '[$label seed=$seed batch] modified unrelated record $i',
      );
    }

    expect(seedCollisions, greaterThanOrEqualTo(1));
  }

  return totalNameCollisions;
}

void main() {
  final harness = HiveTestHarness();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await harness.setUp('roster_additive_law_');
  });

  tearDown(() async {
    await harness.tearDown();
  });

  test(
    'control (Carbon probe 5D): saving a new character whose name equals another record id keeps both records',
    () async {
      for (final repo in <ICharacterRepository<Character>>[
        CharacterPersistenceService(),
        LocalCharacterRepository(),
      ]) {
        await AppDatabaseService.instance.put(
          AppDatabaseService.boxCharacters,
          _kRosterKey,
          <Object?>[],
        );
        final first = _makeHero('hero_alpha', 'Alpha');
        final second = _makeHero('hero_beta', 'hero_alpha');

        await repo.saveCharacter(first);
        await repo.saveCharacter(second);

        final loaded = await repo.loadCharacters();
        expect(
          loaded.length,
          equals(2),
          reason: '${repo.runtimeType}: expected 2 distinct characters, got ${loaded.length}',
        );
        expect(loaded.map((c) => c.id.slug).toSet(), equals(<String>{'hero_alpha', 'hero_beta'}));
      }
    },
  );

  test(
    'additive roster law: saving characters never overwrites another record (100 seeds x both stores)',
    () async {
      final svcCollisions =
          await _runLawAgainst('service', CharacterPersistenceService());
      final repoCollisions =
          await _runLawAgainst('repo', LocalCharacterRepository());
      expect(svcCollisions, greaterThanOrEqualTo(100));
      expect(repoCollisions, greaterThanOrEqualTo(100));
      stdout.writeln(
        'Additive roster law collision counts: service=$svcCollisions, repo=$repoCollisions',
      );
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
