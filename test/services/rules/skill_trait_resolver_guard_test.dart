import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_backgrounds_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_classes_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_feats_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_species_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../support/character_rules_fixture_adapter.dart';
import '../../support/seeded_character_rules_input_generator.dart';

void _expectValueEqual(String context, Object? actual, Object? expected) {
  if (actual is Map && expected is Map) {
    final keys = {...actual.keys, ...expected.keys}.map((k) => k.toString()).toList()..sort();
    for (final k in keys) {
      _expectValueEqual('$context.$k', actual[k], expected[k]);
    }
    return;
  }
  if (actual is List && expected is List) {
    expect(actual.length, expected.length,
        reason: '$context: length ${actual.length} != ${expected.length}');
    for (var i = 0; i < expected.length; i++) {
      _expectValueEqual('$context[$i]', actual[i], expected[i]);
    }
    return;
  }
  expect(actual, expected, reason: '$context: actual=$actual != expected=$expected');
}

void main() {
  test('Fix 3.2 guard: SkillTraitResolver matches recorded fixture', () {
    final raw = File('test/fixtures/character_rules/skill_trait_resolver.json')
        .readAsStringSync();
    final expected = jsonDecode(raw) as Map<String, Object?>;

    final actual = <String, Object?>{};
    for (final ed in const [DmRulesEdition.v2014, DmRulesEdition.v2024]) {
      final edTag = ed == DmRulesEdition.v2014 ? '2014' : '2024';
      final rv = ed == DmRulesEdition.v2014
          ? RulesetVersion.v2014
          : RulesetVersion.v2024;
      final speciesList = SrdSpeciesLibrary.getSpeciesForRuleset(rv);
      final bgs = SrdBackgroundsLibrary.allBackgrounds;
      final classes = SrdClassesLibrary.baseClasses;
      final feats = SrdFeatsLibrary.allFeats;

      for (final sp in speciesList) {
        final key = '${edTag}_sp_${sp.id.slug}';
        actual[key] = resolveSpeciesTraitsAndProficienciesForGuard(
          speciesSlug: sp.id.slug,
          edition: ed,
        );
        for (final sub in sp.subraces) {
          final subKey = '${edTag}_sub_${sp.id.slug}_${sub.id.slug}';
          actual[subKey] = resolveSubraceTraitsAndProficienciesForGuard(
            speciesSlug: sp.id.slug,
            subraceSlug: sub.id.slug,
            edition: ed,
          );
        }
      }

      for (final bg in bgs) {
        for (final cls in classes) {
          final key = '${edTag}_skills_${bg.id.slug}_${cls.id.slug}';
          actual[key] = resolveBgClassSkillsAndProficienciesForGuard(
            speciesSlug: speciesList.first.id.slug,
            backgroundSlug: bg.id.slug,
            classSlug: cls.id.slug,
            edition: ed,
          );
        }
      }

      for (final f in feats) {
        final key = '${edTag}_feat_${f.id.slug}';
        actual[key] = resolveFeatProficienciesForGuard(f.id.slug);
      }
    }

    actual['unknown_and_empty'] = resolveUnknownAndEmptySkillTraitsForGuard();

    final normalizedActual =
        jsonDecode(canonicalJsonEncode(actual, pretty: false)) as Map<String, Object?>;
    _expectValueEqual('skill_trait_resolver', normalizedActual, expected);
  });
}

