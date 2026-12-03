import 'dart:math' as math;

import 'package:dangerously_nerdy_5e_toolkit/application/rules/arena/arena_challenge_rating_validator.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/arena/arena_combatant.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

Monster _makeMonster({
  String id = 'shard_beetle',
  String name = 'Shard Beetle',
  int? strScore = 14,
  int? dexScore = 12,
  int? conScore = 12,
  int? intScore = 6,
  int? wisScore = 10,
  int? chaScore = 8,
}) {
  final sb = MonsterStatBlock(
    id: id,
    name: name,
    sizeDisplay: 'Medium',
    typeDisplay: 'Beast',
    alignment: 'unaligned',
    ac: 12,
    maxHp: 20,
    hitDice: '3d8+6',
    speed: '30 ft.',
    strScore: strScore,
    dexScore: dexScore,
    conScore: conScore,
    intScore: intScore,
    wisScore: wisScore,
    chaScore: chaScore,
    crDisplay: '1',
    attackBonus: 4,
    damageDiceCount: 1,
    damageDiceSides: 6,
    damageBonus: 2,
    damageType: 'slashing',
  );
  return Monster(
    id: EntityId(slug: id, ruleset: RulesetVersion.homebrew),
    name: name,
    actionsMarkdown: '',
    statBlock2014: sb,
    statBlock2024: sb,
  );
}

ArenaCombatant _makeCombatant(Monster monster, String id) {
  return ArenaCombatant(
    id: id,
    monster: monster,
    team: ArenaTeam.teamA,
    displayName: monster.name,
    maxHp: 20,
    currentHp: 20,
    ac: 12,
    initiativeBonus: 1,
  );
}

void main() {
  group('Fix 3.1: Unknown ability scores are never read as numbers in arena', () {
    test('unknown STR returns null score/modifier and survives 1-point STR drain', () {
      final monster = _makeMonster(strScore: null);
      final combatant = _makeCombatant(monster, 'c-unknown-str');

      expect(combatant.getAbilityScore(AbilityType.strength), isNull);
      expect(combatant.getAbilityModifier(AbilityType.strength), isNull);
      expect(combatant.getMeleeAttackBonus(), equals(4));
      expect(combatant.getAbilitySavingThrowBonus(AbilityType.strength), isNull);

      combatant.applyAttributeDrain(AbilityType.strength, 1, deathAtZero: true);
      expect(combatant.isAlive, isTrue);
      expect(combatant.currentHp, equals(20));
      expect(combatant.drainedAbilityScores['str'], equals(1));
    });

    test('control: known STR 14 reads +2 and 14-point STR drain kills it', () {
      final monster = _makeMonster(strScore: 14);
      final combatant = _makeCombatant(monster, 'c-known-str');

      expect(combatant.getAbilityScore(AbilityType.strength), equals(14));
      expect(combatant.getAbilityModifier(AbilityType.strength), equals(2));
      expect(combatant.getAbilitySavingThrowBonus(AbilityType.strength), equals(2));

      combatant.applyAttributeDrain(AbilityType.strength, 14, deathAtZero: true);
      expect(combatant.isAlive, isFalse);
      expect(combatant.currentHp, equals(0));
    });
  });

  group('Fix 3.2: Pre-match validator refuses monsters with any unknown ability score', () {
    test('seeded law (200 cases + fixed empty and all-six): refuses iff unknown subset non-empty', () {
      const abilities = ['STR', 'DEX', 'CON', 'INT', 'WIS', 'CHA'];

      void checkCase(int caseIndex, Set<String> unknown) {
        final monster = _makeMonster(
          id: 'beetle_$caseIndex',
          name: 'Shard Beetle #$caseIndex',
          strScore: unknown.contains('STR') ? null : 14,
          dexScore: unknown.contains('DEX') ? null : 12,
          conScore: unknown.contains('CON') ? null : 12,
          intScore: unknown.contains('INT') ? null : 10,
          wisScore: unknown.contains('WIS') ? null : 10,
          chaScore: unknown.contains('CHA') ? null : 8,
        );
        final combatant = _makeCombatant(monster, 'c-$caseIndex');

        if (unknown.isEmpty) {
          expect(
            () => validateArenaCombatantsChallengeRatings([combatant]),
            returnsNormally,
            reason: 'case=$caseIndex unknown=empty should be accepted',
          );
          return;
        }

        InvalidArenaChallengeRatingException? caught;
        try {
          validateArenaCombatantsChallengeRatings([combatant]);
        } on InvalidArenaChallengeRatingException catch (e) {
          caught = e;
        }
        expect(
          caught,
          isNotNull,
          reason: 'case=$caseIndex unknown=$unknown should throw InvalidArenaChallengeRatingException',
        );
        final msg = caught!.message;
        expect(
          msg,
          contains('Shard Beetle #$caseIndex'),
          reason: 'case=$caseIndex message missing monster name: $msg',
        );
        for (final ab in abilities) {
          final wordPattern = RegExp('\\b$ab\\b');
          if (unknown.contains(ab)) {
            expect(
              wordPattern.hasMatch(msg),
              isTrue,
              reason: 'case=$caseIndex unknown=$unknown missing $ab in message: $msg',
            );
          } else {
            expect(
              wordPattern.hasMatch(msg),
              isFalse,
              reason: 'case=$caseIndex unknown=$unknown unexpectedly named known $ab in message: $msg',
            );
          }
        }
      }

      // Fixed cases: empty subset and all six unknown
      checkCase(0, <String>{});
      checkCase(1, abilities.toSet());

      // 200 seeded cases
      final rng = math.Random(20261203);
      for (var seedIdx = 0; seedIdx < 200; seedIdx++) {
        final mask = rng.nextInt(64);
        final unknown = <String>{};
        for (var bit = 0; bit < 6; bit++) {
          if ((mask & (1 << bit)) != 0) {
            unknown.add(abilities[bit]);
          }
        }
        checkCase(seedIdx + 2, unknown);
      }
    });
  });
}
