import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_telemetry_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_limits.dart';

class _MutationSpec {
  final String name;
  final String expectedField;
  final String Function(Map<String, Object?> map, Random rng) mutate;

  const _MutationSpec({
    required this.name,
    required this.expectedField,
    required this.mutate,
  });
}

String _randToken(Random rng, int minLen, int maxLen) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789-_';
  final len = minLen + rng.nextInt(maxLen - minLen + 1);
  final buf = StringBuffer();
  for (var i = 0; i < len; i++) {
    buf.write(chars[rng.nextInt(chars.length)]);
  }
  return buf.toString();
}

String _randTrimmedName(Random rng) {
  final pick = rng.nextInt(4);
  if (pick == 0) return 'A';
  if (pick == 1) return 'N' * CharacterStatusLimits.maxStatusNameLength;
  if (pick == 2) return 'N' * (CharacterStatusLimits.maxStatusNameLength - 1);
  return 'Hero ${_randToken(rng, 2, 16)}';
}

CharacterTelemetryDto _generateValidDto(Random rng, String slug) {
  final classCount = rng.nextInt(4);
  final classes = <ClassLevelPointerDto>[
    for (var i = 0; i < classCount; i++)
      ClassLevelPointerDto(
        classSlug: 'class_${i}_${_randToken(rng, 1, 8)}',
        subclassSlug: rng.nextBool() ? 'sub_${_randToken(rng, 1, 8)}' : null,
        level: 1 + rng.nextInt(20),
      ),
  ];

  final condCount = rng.nextInt(4);
  final conditions = <String>[
    for (var i = 0; i < condCount; i++) 'Cond_${_randToken(rng, 2, 10)}',
  ];

  final featCount = rng.nextInt(3);
  final feats = <String>[
    for (var i = 0; i < featCount; i++) 'feat-${_randToken(rng, 2, 10)}',
  ];

  final eqCount = rng.nextInt(3);
  final equipped = <String>[
    for (var i = 0; i < eqCount; i++) 'item-${_randToken(rng, 2, 10)}',
  ];

  final slotCount = rng.nextInt(4);
  final spellSlots = <String, int>{
    for (var i = 1; i <= slotCount; i++) 'cur_$i': rng.nextInt(100),
  };

  final speedPick = rng.nextInt(4);
  final int? speed = switch (speedPick) {
    0 => null,
    1 => CharacterStatusLimits.minSpeed,
    2 => CharacterStatusLimits.maxSpeed,
    _ => 25 + rng.nextInt(40),
  };

  final bgPick = rng.nextInt(3);
  final String? bg = switch (bgPick) {
    0 => null,
    1 => 'b' * CharacterStatusLimits.maxStatusStringFieldLength,
    _ => 'bg-${_randToken(rng, 2, 12)}',
  };

  return CharacterTelemetryDto(
    id: slug,
    name: _randTrimmedName(rng),
    speciesSlug: rng.nextBool() ? '' : 'sp-${_randToken(rng, 2, 12)}',
    backgroundSlug: bg,
    classPointers: classes,
    currentHp: rng.nextInt(CharacterStatusLimits.maxHp + 1),
    maxHp: 1 + rng.nextInt(CharacterStatusLimits.maxMaxHp),
    tempHp: rng.nextInt(CharacterStatusLimits.maxTempHp + 1),
    armorClass: 1 + rng.nextInt(CharacterStatusLimits.maxAc),
    speed: speed,
    level: 1 + rng.nextInt(CharacterStatusLimits.maxLevel),
    passivePerception: 1 + rng.nextInt(CharacterStatusLimits.maxPassivePerception),
    exhaustionLevel: rng.nextInt(CharacterStatusLimits.maxExhaustion + 1),
    deathSaveSuccesses: rng.nextInt(CharacterStatusLimits.maxDeathSaves + 1),
    deathSaveFailures: rng.nextInt(CharacterStatusLimits.maxDeathSaves + 1),
    conditions: conditions,
    spellSlots: spellSlots,
    featSlugs: feats,
    equippedItemSlugs: equipped,
    rulesEdition: rng.nextBool() ? 'v2024' : 'v2014',
    timestamp: 0,
  );
}

List<_MutationSpec> _buildMutationSpecs() {
  String encode(Map<String, Object?> m) => jsonEncode(m);
  return [
    _MutationSpec(
      name: 'root_list',
      expectedField: 'root',
      mutate: (_, _) => jsonEncode([1, 2, 3]),
    ),
    _MutationSpec(
      name: 'extra_key',
      expectedField: 'rogueKey',
      mutate: (m, _) => encode({...m, 'rogueKey': 1}),
    ),
    _MutationSpec(
      name: 'ts_key_present',
      expectedField: 'ts',
      mutate: (m, _) => encode({...m, 'ts': 123456789}),
    ),
    _MutationSpec(
      name: 'missing_hp',
      expectedField: 'hp',
      mutate: (m, _) {
        final copy = Map<String, Object?>.from(m)..remove('hp');
        return encode(copy);
      },
    ),
    _MutationSpec(
      name: 'id_mismatch',
      expectedField: 'id',
      mutate: (m, _) => encode({...m, 'id': 'different-slug'}),
    ),
    _MutationSpec(
      name: 'name_mismatch',
      expectedField: 'name',
      mutate: (m, _) => encode({...m, 'name': '${m['n']}_diff'}),
    ),
    _MutationSpec(
      name: 'name_untrimmed',
      expectedField: 'n',
      mutate: (m, _) => encode({...m, 'n': ' ${m['n']} ', 'name': ' ${m['n']} '}),
    ),
    _MutationSpec(
      name: 'name_too_long',
      expectedField: 'n',
      mutate: (m, _) {
        final over = 'x' * (CharacterStatusLimits.maxStatusNameLength + 1);
        return encode({...m, 'n': over, 'name': over});
      },
    ),
    _MutationSpec(
      name: 'sp_too_long',
      expectedField: 'sp',
      mutate: (m, _) => encode({
        ...m,
        'sp': 's' * (CharacterStatusLimits.maxStatusStringFieldLength + 1),
      }),
    ),
    _MutationSpec(
      name: 'bg_empty',
      expectedField: 'bg',
      mutate: (m, _) => encode({...m, 'bg': ''}),
    ),
    _MutationSpec(
      name: 'cl_too_many',
      expectedField: 'cl',
      mutate: (m, _) => encode({
        ...m,
        'cl': [
          for (var i = 0; i <= CharacterStatusLimits.maxStatusClassEntries; i++)
            {'c': 'fighter', 'l': 1},
        ],
      }),
    ),
    _MutationSpec(
      name: 'cl_extra_key',
      expectedField: 'cl',
      mutate: (m, _) => encode({
        ...m,
        'cl': [
          {'c': 'fighter', 'l': 1, 'extra': true},
        ],
      }),
    ),
    _MutationSpec(
      name: 'cl_level_double',
      expectedField: 'cl',
      mutate: (m, _) => encode({
        ...m,
        'cl': [
          {'c': 'fighter', 'l': 1.5},
        ],
      }),
    ),
    _MutationSpec(
      name: 'hp_below_min',
      expectedField: 'hp',
      mutate: (m, _) => encode({...m, 'hp': -1}),
    ),
    _MutationSpec(
      name: 'hp_double',
      expectedField: 'hp',
      mutate: (m, _) => encode({...m, 'hp': 10.5}),
    ),
    _MutationSpec(
      name: 'mhp_below_min',
      expectedField: 'mhp',
      mutate: (m, _) => encode({...m, 'mhp': 0}),
    ),
    _MutationSpec(
      name: 'thp_above_max',
      expectedField: 'thp',
      mutate: (m, _) => encode({...m, 'thp': 1000}),
    ),
    _MutationSpec(
      name: 'ac_above_max',
      expectedField: 'ac',
      mutate: (m, _) => encode({...m, 'ac': 51}),
    ),
    _MutationSpec(
      name: 'spd_above_max',
      expectedField: 'spd',
      mutate: (m, _) => encode({...m, 'spd': 301}),
    ),
    _MutationSpec(
      name: 'lvl_above_max',
      expectedField: 'lvl',
      mutate: (m, _) => encode({...m, 'lvl': 21}),
    ),
    _MutationSpec(
      name: 'pp_above_max',
      expectedField: 'pp',
      mutate: (m, _) => encode({...m, 'pp': 36}),
    ),
    _MutationSpec(
      name: 'exh_above_max',
      expectedField: 'exh',
      mutate: (m, _) => encode({...m, 'exh': 7}),
    ),
    _MutationSpec(
      name: 'dss_above_max',
      expectedField: 'dss',
      mutate: (m, _) => encode({...m, 'dss': 4}),
    ),
    _MutationSpec(
      name: 'dsf_below_min',
      expectedField: 'dsf',
      mutate: (m, _) => encode({...m, 'dsf': -1}),
    ),
    _MutationSpec(
      name: 're_empty',
      expectedField: 're',
      mutate: (m, _) => encode({...m, 're': ''}),
    ),
    _MutationSpec(
      name: 're_too_long',
      expectedField: 're',
      mutate: (m, _) => encode({
        ...m,
        're': 'r' * (CharacterStatusLimits.maxStatusRulesEditionLength + 1),
      }),
    ),
    _MutationSpec(
      name: 'cnd_empty_list',
      expectedField: 'cnd',
      mutate: (m, _) => encode({...m, 'cnd': <String>[]}),
    ),
    _MutationSpec(
      name: 'cnd_untrimmed',
      expectedField: 'cnd',
      mutate: (m, _) => encode({...m, 'cnd': [' Poisoned ']}),
    ),
    _MutationSpec(
      name: 'cnd_too_many',
      expectedField: 'cnd',
      mutate: (m, _) => encode({
        ...m,
        'cnd': [
          for (var i = 0; i <= CharacterStatusLimits.maxStatusConditions; i++)
            'c$i',
        ],
      }),
    ),
    _MutationSpec(
      name: 'ft_too_many',
      expectedField: 'ft',
      mutate: (m, _) => encode({
        ...m,
        'ft': [
          for (var i = 0; i <= CharacterStatusLimits.maxStatusFeats; i++) 'f$i',
        ],
      }),
    ),
    _MutationSpec(
      name: 'eq_too_many',
      expectedField: 'eq',
      mutate: (m, _) => encode({
        ...m,
        'eq': [
          for (var i = 0; i <= CharacterStatusLimits.maxStatusEquipped; i++)
            'e$i',
        ],
      }),
    ),
    _MutationSpec(
      name: 'ss_empty_map',
      expectedField: 'ss',
      mutate: (m, _) => encode({...m, 'ss': <String, int>{}}),
    ),
    _MutationSpec(
      name: 'ss_value_above_max',
      expectedField: 'ss',
      mutate: (m, _) => encode({...m, 'ss': {'cur_1': 100}}),
    ),
    _MutationSpec(
      name: 'ss_too_many',
      expectedField: 'ss',
      mutate: (m, _) => encode({
        ...m,
        'ss': {
          for (var i = 0; i <= CharacterStatusLimits.maxStatusSpellSlotKeys; i++)
            'k$i': 1,
        },
      }),
    ),
  ];
}

void main() {
  group('Fix 4.1: Character status check law', () {
    test('Control: with mutations disabled, all 330 seeds are accepted and round-trip identically', () {
      for (var seed = 0; seed < 330; seed++) {
        final rng = Random(seed);
        final slug = 'char-$seed';
        final dto = _generateValidDto(rng, slug);
        final encoded = encodeCharacterStatus(dto);

        final res = checkCharacterStatus(
          characterSlug: slug,
          statusJson: encoded,
        );
        expect(
          res,
          isA<CharacterStatusAccepted>(),
          reason: 'Control seed $seed refused valid encoded status: $res',
        );
        final accepted = res as CharacterStatusAccepted;
        expect(
          encodeCharacterStatus(accepted.dto),
          equals(encoded),
          reason: 'Control seed $seed re-encode mismatch',
        );
      }
    });

    test('Law (a)-(c): 330 seeds accept iff unmodified, round-trip identically, and name mutated field on refusal', () {
      final mutations = _buildMutationSpecs();
      final drawCounts = <String, int>{
        'none': 0,
        for (final m in mutations) m.name: 0,
      };

      for (var seed = 0; seed < 330; seed++) {
        final rng = Random(seed + 10000);
        final slug = 'char-$seed';
        final dto = _generateValidDto(rng, slug);
        final encoded = encodeCharacterStatus(dto);
        final decoded = jsonDecode(encoded) as Map<String, Object?>;

        final applyMutation = seed % 5 != 0;
        if (!applyMutation) {
          drawCounts['none'] = drawCounts['none']! + 1;
          final res = checkCharacterStatus(
            characterSlug: slug,
            statusJson: encoded,
          );
          expect(
            res,
            isA<CharacterStatusAccepted>(),
            reason: 'Seed $seed change=none expected accept, got $res',
          );
          final accepted = res as CharacterStatusAccepted;
          expect(
            encodeCharacterStatus(accepted.dto),
            equals(encoded),
            reason: 'Seed $seed law (b) re-encode mismatch',
          );
        } else {
          final spec = mutations[seed % mutations.length];
          drawCounts[spec.name] = drawCounts[spec.name]! + 1;
          final mutatedJson = spec.mutate(decoded, rng);
          final res = checkCharacterStatus(
            characterSlug: slug,
            statusJson: mutatedJson,
          );
          expect(
            res,
            isA<CharacterStatusRefused>(),
            reason:
                'Seed $seed law (a) failed: change=${spec.name} field=${spec.expectedField} was accepted',
          );
          final refused = res as CharacterStatusRefused;
          expect(
            refused.field,
            equals(spec.expectedField),
            reason:
                'Seed $seed law (c) failed: change=${spec.name} expected field=${spec.expectedField}, got field=${refused.field} (${refused.reason})',
          );
        }
      }

      for (final entry in drawCounts.entries) {
        expect(
          entry.value,
          greaterThan(0),
          reason: 'Mutation ${entry.key} was never drawn',
        );
      }
      stdout.writeln('Fix 4.1 law draw counts: $drawCounts');
    });

    test('Max-limits example: status at every limit passes check and fits >= 4x inside core maxPartyStatusLength', () {
      final slug = 'c' * CampaignProfile.maxPartyStatusSlugLength;
      final dto = CharacterTelemetryDto(
        id: slug,
        name: 'N' * CharacterStatusLimits.maxStatusNameLength,
        speciesSlug: 's' * CharacterStatusLimits.maxStatusStringFieldLength,
        backgroundSlug: 'b' * CharacterStatusLimits.maxStatusStringFieldLength,
        classPointers: [
          for (var i = 0; i < CharacterStatusLimits.maxStatusClassEntries; i++)
            ClassLevelPointerDto(
              classSlug: 'c' * CharacterStatusLimits.maxStatusStringFieldLength,
              subclassSlug:
                  'u' * CharacterStatusLimits.maxStatusStringFieldLength,
              level: CharacterStatusLimits.maxLevel,
            ),
        ],
        currentHp: CharacterStatusLimits.maxHp,
        maxHp: CharacterStatusLimits.maxMaxHp,
        tempHp: CharacterStatusLimits.maxTempHp,
        armorClass: CharacterStatusLimits.maxAc,
        speed: CharacterStatusLimits.maxSpeed,
        level: CharacterStatusLimits.maxLevel,
        passivePerception: CharacterStatusLimits.maxPassivePerception,
        exhaustionLevel: CharacterStatusLimits.maxExhaustion,
        deathSaveSuccesses: CharacterStatusLimits.maxDeathSaves,
        deathSaveFailures: CharacterStatusLimits.maxDeathSaves,
        conditions: [
          for (var i = 0; i < CharacterStatusLimits.maxStatusConditions; i++)
            'd' * CharacterStatusLimits.maxStatusStringFieldLength,
        ],
        spellSlots: {
          for (var i = 0; i < CharacterStatusLimits.maxStatusSpellSlotKeys; i++)
            'slot_$i': CharacterStatusLimits.maxSpellSlotValue,
        },
        featSlugs: [
          for (var i = 0; i < CharacterStatusLimits.maxStatusFeats; i++)
            'f' * CharacterStatusLimits.maxStatusStringFieldLength,
        ],
        equippedItemSlugs: [
          for (var i = 0; i < CharacterStatusLimits.maxStatusEquipped; i++)
            'e' * CharacterStatusLimits.maxStatusStringFieldLength,
        ],
        rulesEdition: 'r' * CharacterStatusLimits.maxStatusRulesEditionLength,
      );

      final encoded = encodeCharacterStatus(dto);
      final res = checkCharacterStatus(
        characterSlug: slug,
        statusJson: encoded,
      );
      expect(res, isA<CharacterStatusAccepted>());
      expect(
        encoded.length * 4,
        lessThanOrEqualTo(CampaignProfile.maxPartyStatusLength),
        reason:
            'Encoded max-limits status (${encoded.length} chars) * 4 exceeds core maxPartyStatusLength (${CampaignProfile.maxPartyStatusLength})',
      );
    });
  });
}
