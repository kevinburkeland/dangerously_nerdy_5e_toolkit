import 'dart:convert';
import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_telemetry_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_limits.dart';
import 'package:flutter_test/flutter_test.dart';

String _randChars(Random rng, int len, {bool includeSpaces = false}) {
  const base = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_';
  final alphabet = includeSpaces ? '$base   ' : base;
  final buf = StringBuffer();
  for (var i = 0; i < len; i++) {
    buf.write(alphabet[rng.nextInt(alphabet.length)]);
  }
  return buf.toString();
}

String _randWildString(Random rng, {required int maxLen}) {
  final mode = rng.nextInt(6);
  switch (mode) {
    case 0:
      return '';
    case 1:
      return '   \t  ';
    case 2:
      return '  ${_randChars(rng, 1 + rng.nextInt(maxLen))}  ';
    case 3:
      return _randChars(rng, maxLen + 1 + rng.nextInt(maxLen * 2));
    case 4:
      return '   ${_randChars(rng, maxLen + 20, includeSpaces: true)}   ';
    default:
      return _randChars(rng, 1 + rng.nextInt(maxLen));
  }
}

int _pickEdgeOrRange(Random rng, int min, int max) {
  final pick = rng.nextInt(5);
  return switch (pick) {
    0 => min,
    1 => max,
    2 => min + 1 <= max ? min + 1 : min,
    3 => max - 1 >= min ? max - 1 : max,
    _ => min + rng.nextInt(max - min + 1),
  };
}

CharacterTelemetryDto _generateWildDto(Random rng, int seed) {
  final slug = 'char_${seed}_${_randChars(rng, 4)}';
  final nameLenMode = rng.nextInt(5);
  final String name;
  if (nameLenMode == 0) {
    name = '';
  } else if (nameLenMode == 1) {
    name = ' ' * (1 + rng.nextInt(20));
  } else if (nameLenMode == 2) {
    name = '  ${_randChars(rng, 1 + rng.nextInt(400), includeSpaces: true)}  ';
  } else if (nameLenMode == 3) {
    name = _randChars(rng, CharacterStatusLimits.maxStatusNameLength + 1 + rng.nextInt(272));
  } else {
    name = _randChars(rng, 1 + rng.nextInt(CharacterStatusLimits.maxStatusNameLength));
  }

  final classCount = rng.nextInt(CharacterStatusLimits.maxStatusClassEntries * 3 + 1);
  final classes = <ClassLevelPointerDto>[
    for (var i = 0; i < classCount; i++)
      ClassLevelPointerDto(
        classSlug: _randWildString(
          rng,
          maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
        ),
        subclassSlug: rng.nextBool()
            ? _randWildString(
                rng,
                maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
              )
            : null,
        level: _pickEdgeOrRange(
          rng,
          CharacterStatusLimits.minLevel,
          CharacterStatusLimits.maxLevel,
        ),
      ),
  ];

  final condCount = rng.nextInt(CharacterStatusLimits.maxStatusConditions * 3 + 1);
  final conditions = <String>[
    for (var i = 0; i < condCount; i++)
      _randWildString(
        rng,
        maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
      ),
  ];

  final featCount = rng.nextInt(CharacterStatusLimits.maxStatusFeats * 3 + 1);
  final feats = <String>[
    for (var i = 0; i < featCount; i++)
      _randWildString(
        rng,
        maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
      ),
  ];

  final eqCount = rng.nextInt(CharacterStatusLimits.maxStatusEquipped * 3 + 1);
  final equipped = <String>[
    for (var i = 0; i < eqCount; i++)
      _randWildString(
        rng,
        maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
      ),
  ];

  final slotCount = rng.nextInt(CharacterStatusLimits.maxStatusSpellSlotKeys * 3 + 1);
  final spellSlots = <String, int>{};
  for (var i = 0; i < slotCount; i++) {
    final key = rng.nextBool()
        ? 'cur_$i'
        : _randWildString(
            rng,
            maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
          );
    spellSlots[key] = _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minSpellSlotValue,
      CharacterStatusLimits.maxSpellSlotValue,
    );
  }

  return CharacterTelemetryDto(
    id: slug,
    name: name,
    speciesSlug: _randWildString(
      rng,
      maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
    ),
    backgroundSlug: rng.nextBool()
        ? _randWildString(
            rng,
            maxLen: CharacterStatusLimits.maxStatusStringFieldLength,
          )
        : null,
    classPointers: classes,
    currentHp: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minHp,
      CharacterStatusLimits.maxHp,
    ),
    maxHp: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minMaxHp,
      CharacterStatusLimits.maxMaxHp,
    ),
    tempHp: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minTempHp,
      CharacterStatusLimits.maxTempHp,
    ),
    armorClass: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minAc,
      CharacterStatusLimits.maxAc,
    ),
    speed: rng.nextBool()
        ? null
        : _pickEdgeOrRange(
            rng,
            CharacterStatusLimits.minSpeed,
            CharacterStatusLimits.maxSpeed,
          ),
    level: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minLevel,
      CharacterStatusLimits.maxLevel,
    ),
    passivePerception: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minPassivePerception,
      CharacterStatusLimits.maxPassivePerception,
    ),
    exhaustionLevel: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minExhaustion,
      CharacterStatusLimits.maxExhaustion,
    ),
    deathSaveSuccesses: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minDeathSaves,
      CharacterStatusLimits.maxDeathSaves,
    ),
    deathSaveFailures: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minDeathSaves,
      CharacterStatusLimits.maxDeathSaves,
    ),
    conditions: conditions,
    spellSlots: spellSlots,
    featSlugs: feats,
    equippedItemSlugs: equipped,
    rulesEdition: rng.nextBool()
        ? (rng.nextBool() ? 'v2024' : 'v2014')
        : _randWildString(
            rng,
            maxLen: CharacterStatusLimits.maxStatusRulesEditionLength,
          ),
    timestamp: 0,
  );
}

CharacterTelemetryDto _generateInBoundsDto(Random rng, int seed) {
  final slug = 'char_ok_$seed';
  final classCount = rng.nextInt(4);
  final classes = <ClassLevelPointerDto>[
    for (var i = 0; i < classCount; i++)
      ClassLevelPointerDto(
        classSlug: 'cls_${i}_${_randChars(rng, 4)}',
        subclassSlug: rng.nextBool() ? 'sub_${_randChars(rng, 4)}' : null,
        level: _pickEdgeOrRange(
          rng,
          CharacterStatusLimits.minLevel,
          CharacterStatusLimits.maxLevel,
        ),
      ),
  ];
  final conditions = <String>[
    for (var i = 0; i < rng.nextInt(4); i++) 'Cond_${_randChars(rng, 5)}',
  ];
  final feats = <String>[
    for (var i = 0; i < rng.nextInt(4); i++) 'feat_${_randChars(rng, 5)}',
  ];
  final equipped = <String>[
    for (var i = 0; i < rng.nextInt(4); i++) 'eq_${_randChars(rng, 5)}',
  ];
  final spellSlots = <String, int>{
    for (var i = 1; i <= rng.nextInt(5); i++)
      'cur_$i': _pickEdgeOrRange(
        rng,
        CharacterStatusLimits.minSpellSlotValue,
        CharacterStatusLimits.maxSpellSlotValue,
      ),
  };

  return CharacterTelemetryDto(
    id: slug,
    name: 'Hero_${_randChars(rng, 1 + rng.nextInt(30))}',
    speciesSlug: rng.nextBool() ? '' : 'sp_${_randChars(rng, 6)}',
    backgroundSlug: rng.nextBool() ? null : 'bg_${_randChars(rng, 6)}',
    classPointers: classes,
    currentHp: _pickEdgeOrRange(rng, CharacterStatusLimits.minHp, CharacterStatusLimits.maxHp),
    maxHp: _pickEdgeOrRange(rng, CharacterStatusLimits.minMaxHp, CharacterStatusLimits.maxMaxHp),
    tempHp: _pickEdgeOrRange(rng, CharacterStatusLimits.minTempHp, CharacterStatusLimits.maxTempHp),
    armorClass: _pickEdgeOrRange(rng, CharacterStatusLimits.minAc, CharacterStatusLimits.maxAc),
    speed: rng.nextBool()
        ? null
        : _pickEdgeOrRange(rng, CharacterStatusLimits.minSpeed, CharacterStatusLimits.maxSpeed),
    level: _pickEdgeOrRange(rng, CharacterStatusLimits.minLevel, CharacterStatusLimits.maxLevel),
    passivePerception: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minPassivePerception,
      CharacterStatusLimits.maxPassivePerception,
    ),
    exhaustionLevel: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minExhaustion,
      CharacterStatusLimits.maxExhaustion,
    ),
    deathSaveSuccesses: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minDeathSaves,
      CharacterStatusLimits.maxDeathSaves,
    ),
    deathSaveFailures: _pickEdgeOrRange(
      rng,
      CharacterStatusLimits.minDeathSaves,
      CharacterStatusLimits.maxDeathSaves,
    ),
    conditions: conditions,
    spellSlots: spellSlots,
    featSlugs: feats,
    equippedItemSlugs: equipped,
    rulesEdition: rng.nextBool() ? 'v2024' : 'v2014',
    timestamp: 0,
  );
}

void main() {
  group('Fix 2.1: encodeCharacterStatus shaping laws', () {
    test('checkCharacterStatus accepts every encoded status across 330 wild seeds', () {
      const totalSeeds = 330;
      for (var seed = 1; seed <= totalSeeds; seed++) {
        final rng = Random(seed * 7919 + 17);
        final dto = _generateWildDto(rng, seed);
        final encoded = encodeCharacterStatus(dto);
        final result = checkCharacterStatus(
          characterSlug: dto.id,
          statusJson: encoded,
        );
        if (result is CharacterStatusRefused) {
          fail(
            'Seed $seed refused encoded status: field=${result.field}, reason=${result.reason}',
          );
        }
      }
    });

    test('in-bounds DTO encodes identically to toMap() minus ts across 330 seeds', () {
      const totalSeeds = 330;
      for (var seed = 1; seed <= totalSeeds; seed++) {
        final rng = Random(seed * 6151 + 29);
        final dto = _generateInBoundsDto(rng, seed);
        final encoded = encodeCharacterStatus(dto);
        final rawMap = Map<String, Object?>.from(dto.toMap())..remove('ts');
        final expected = jsonEncode(rawMap);
        expect(
          encoded,
          equals(expected),
          reason: 'Seed $seed: in-bounds DTO was unexpectedly shaped',
        );
      }
    });
  });
}
