import 'dart:math' as math;
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import '../../domain/models/dpr/dpr_models.dart';

/// Pure 5e probabilistic mathematical calculation engine for DPR, Accuracy, and Break-Even Analysis.
class DprCalculatorEngine {
  DprCalculatorEngine._();

  static D20RollMode _toRollMode(AdvantageType advantage) => switch (advantage) {
        AdvantageType.normal => D20RollMode.normal,
        AdvantageType.advantage => D20RollMode.advantage,
        AdvantageType.disadvantage => D20RollMode.disadvantage,
        AdvantageType.rollThreeKeepHighest => D20RollMode.threeDiceKeepHighest,
      };

  /// Computes the expected value of a single die considering Great Weapon Fighting style rules.
  static double expectedDieValue(int sides,
      {GwfVersion gwf = GwfVersion.none}) {
    if (sides <= 0) return 0.0;
    final s = sides.toDouble();

    return switch (gwf) {
      GwfVersion.none => (s + 1.0) / 2.0,
      // Formula: (sides + 3)/2 - 2/sides
      GwfVersion.v2014Reroll => ((s + 3.0) / 2.0) - (2.0 / s),
      // Rolls of 1 and 2 are treated as 3: Average = (sides + 1)/2 + 3/sides
      GwfVersion.v2024Floor3 => ((s + 1.0) / 2.0) + (3.0 / s),
    };
  }

  /// Calculates the flat attack bonus excluding buff dice (used with [computeAttackOddsWithBuffDie]).
  static double _calculateBaseAttackBonus(DprAttackAction attack) {
    var bonus =
        attack.attackBonus.toDouble() + attack.attackBuffFlat.toDouble();
    if (attack.hasArchery) bonus += 2.0;
    if (attack.gwmMode == GwmMode.v2014PowerAttack) bonus -= 5.0;
    return bonus;
  }

  /// Calculates the effective attack bonus including flat buffs and expected buff dice (like Bless).
  static double calculateEffectiveAttackBonus(DprAttackAction attack) {
    var bonus = _calculateBaseAttackBonus(attack);
    if (attack.attackBuffDiceSides > 0) {
      bonus +=
          (attack.attackBuffDiceSides + 1.0) / 2.0; // e.g. +2.5 for Bless (1d4)
    }
    return bonus;
  }

  /// Calculates hit probability given effective attack bonus, target AC, and advantage state.
  static double calculateHitProbability(
    double effectiveAttackBonus,
    int targetAc,
    AdvantageType advantage, {
    bool hasHalflingLuck = false,
    int critThreshold = 20,
  }) {
    return computeAttackOdds(
      attackBonus: effectiveAttackBonus,
      targetAc: targetAc,
      critThreshold: critThreshold,
      mode: _toRollMode(advantage),
      rerollOnes: hasHalflingLuck,
    ).hit;
  }

  /// Calculates critical hit probability.
  static double calculateCritProbability(
    AdvantageType advantage, {
    int critThreshold = 20,
    bool hasHalflingLuck = false,
  }) {
    return computeAttackOdds(
      attackBonus: 0,
      targetAc: 100,
      critThreshold: critThreshold,
      mode: _toRollMode(advantage),
      rerollOnes: hasHalflingLuck,
    ).crit;
  }

  /// Calculates saving throw failure probability for spells (Save-for-Half or Save-for-None).
  static double calculateSaveFailureProbability({
    required int saveDc,
    required int targetSaveBonus,
    bool targetHasAdvantage = false,
    bool targetHasDisadvantage = false,
  }) {
    final mode = targetHasAdvantage
        ? D20RollMode.advantage
        : (targetHasDisadvantage ? D20RollMode.disadvantage : D20RollMode.normal);
    return computeSaveFailureProbability(
      saveDc: saveDc,
      saveBonus: targetSaveBonus,
      mode: mode,
    );
  }

  /// Calculates single attack expected DPR against target AC.
  static DprPoint calculateSingleAttackDpr(
    DprAttackAction attack,
    int targetAc,
    AdvantageType advantage, {
    int proficiencyBonus = 2,
    bool hasHalflingLuck = false,
    int? targetSaveBonusOverride,
  }) {
    // Utility / non-damaging actions
    if (attack.deliveryType == DprActionDeliveryType.utility ||
        (attack.diceCount == 0 &&
            attack.secondaryDiceCount == 0 &&
            attack.damageBonus == 0 &&
            attack.secondaryDamageBonus == 0 &&
            !attack.hasDueling &&
            !attack.hasThrownWeapon &&
            attack.gwmMode == GwmMode.none)) {
      return DprPoint(
        ac: targetAc,
        dpr: 0.0,
        hitChance: 0.0,
        critChance: 0.0,
        expectedDamageOnHit: 0.0,
        expectedDamageOnCrit: 0.0,
        expectedDamageOnMiss: 0.0,
      );
    }

    // Saving throw actions (Spells, Dragon Breaths, Save Cantrips)
    if (attack.deliveryType == DprActionDeliveryType.savingThrow) {
      final saveDc = attack.saveDc ??
          (8 + proficiencyBonus + math.max(0, attack.damageBonus));
      final targetSaveBonus =
          targetSaveBonusOverride ?? ((targetAc - 13).clamp(-2, 12));

      final targetHasAdv = advantage == AdvantageType.disadvantage;
      final targetHasDisadv = advantage == AdvantageType.advantage ||
          advantage == AdvantageType.rollThreeKeepHighest;

      final failChance = calculateSaveFailureProbability(
        saveDc: saveDc,
        targetSaveBonus: targetSaveBonus,
        targetHasAdvantage: targetHasAdv,
        targetHasDisadvantage: targetHasDisadv,
      );
      final passChance = 1.0 - failChance;

      final primaryDieEv =
          expectedDieValue(attack.diceSides, gwf: attack.gwfVersion);
      final secDieEv = expectedDieValue(attack.secondaryDiceSides);
      final fullDamage = (attack.diceCount * primaryDieEv) +
          attack.damageBonus +
          (attack.secondaryDiceCount * secDieEv) +
          attack.secondaryDamageBonus;

      final damagePerTarget = attack.halfDamageOnSave
          ? (fullDamage * failChance) + ((fullDamage * 0.5) * passChance)
          : (fullDamage * failChance);

      final targets = attack.isAoe ? math.max(1, attack.targetCount) : 1;
      final totalDpr = damagePerTarget * targets * attack.attacksPerRound;

      return DprPoint(
        ac: targetAc,
        dpr: totalDpr,
        hitChance: failChance, // Probability target fails save
        critChance: 0.0,
        expectedDamageOnHit: fullDamage,
        expectedDamageOnCrit: fullDamage,
        expectedDamageOnMiss:
            attack.halfDamageOnSave ? (fullDamage * 0.5) : 0.0,
      );
    }

    // Standard attack roll actions (to-hit vs target AC)
    final baseBonus = _calculateBaseAttackBonus(attack);
    final luck = hasHalflingLuck || attack.hasHalflingLuck;
    final odds = computeAttackOddsWithBuffDie(
      attackBonus: baseBonus,
      targetAc: targetAc,
      buffDieSides: attack.attackBuffDiceSides,
      critThreshold: attack.critThreshold,
      mode: _toRollMode(advantage),
      rerollOnes: luck,
    );
    return _buildAttackPointFromOdds(
      attack,
      targetAc,
      odds,
      proficiencyBonus: proficiencyBonus,
    );
  }

  static DprPoint _buildAttackPointFromOdds(
    DprAttackAction attack,
    int targetAc,
    AttackOdds odds, {
    required int proficiencyBonus,
  }) {
    final totalHitChance = odds.hit;
    final critChance = odds.crit;
    final regularHitChance = odds.regularHit;
    final missChance = odds.miss;

    // Expected primary damage per die
    final primaryDieEv =
        expectedDieValue(attack.diceSides, gwf: attack.gwfVersion);
    final secDieEv = expectedDieValue(attack.secondaryDiceSides);

    // Flat damage modifiers
    var flatDamage = attack.damageBonus;
    if (attack.hasDueling) flatDamage += 2;
    if (attack.hasThrownWeapon) flatDamage += 2;
    if (attack.hasAgonizingBlast && attack.abilityModForAgonizing > 0) {
      flatDamage += attack.abilityModForAgonizing;
    }
    if (attack.gwmMode == GwmMode.v2014PowerAttack) flatDamage += 10;
    if (attack.gwmMode == GwmMode.v2024ProficiencyBonus)
      flatDamage += proficiencyBonus;
    if (attack.isOffhandWithoutTwf) {
      // Offhand without TWF removes ability modifier from damage
      flatDamage = math.max(0, flatDamage - attack.damageBonus);
    }

    final regularHitDamage = (attack.diceCount * primaryDieEv) +
        flatDamage +
        (attack.secondaryDiceCount * secDieEv) +
        attack.secondaryDamageBonus;

    // Critical hit damage: double base dice + double secondary dice + extra crit dice + flat bonus
    var extraCritDieEv = 0.0;
    if (attack.extraCritDiceCount > 0) {
      final extraSides = attack.extraCritDiceSides > 0
          ? attack.extraCritDiceSides
          : attack.diceSides;
      extraCritDieEv = attack.extraCritDiceCount *
          expectedDieValue(extraSides, gwf: attack.gwfVersion);
    }

    final critDamage = (attack.diceCount * 2 * primaryDieEv) +
        extraCritDieEv +
        flatDamage +
        (attack.secondaryDiceCount * 2 * secDieEv) +
        attack.secondaryDamageBonus;

    // Miss damage (e.g. Graze 2024 mastery)
    var missDamage = 0.0;
    if (attack.weaponMastery == WeaponMastery.graze) {
      missDamage = math.max(0, attack.abilityModForGraze).toDouble();
    }

    final targetMult = attack.isAoe ? math.max(1, attack.targetCount) : 1;
    final dpr = ((regularHitChance * regularHitDamage) +
            (critChance * critDamage) +
            (missChance * missDamage)) *
        targetMult;

    return DprPoint(
      ac: targetAc,
      dpr: dpr * attack.attacksPerRound,
      hitChance: totalHitChance,
      critChance: critChance,
      expectedDamageOnHit: regularHitDamage,
      expectedDamageOnCrit: critDamage,
      expectedDamageOnMiss: missDamage,
    );
  }

  /// Calculates total round DPR for a complete combatant profile against target AC.
  static DprPoint calculateProfileDpr(
    DprCombatantProfile profile,
    int targetAc, {
    AdvantageType? advantageOverride,
  }) {
    final baseAdv = advantageOverride ?? profile.defaultAdvantage;
    double totalDpr = 0.0;
    double primaryHitChance = 0.0;
    double primaryCritChance = 0.0;
    double primaryDamageOnHit = 0.0;
    double primaryDamageOnCrit = 0.0;
    double primaryDamageOnMiss = 0.0;

    final baseAttackOddsForSneak = <AttackOdds>[];
    var priorVexHitProbability = 0.0;

    for (int i = 0; i < profile.attacks.length; i++) {
      final attack = profile.attacks[i];
      final singleAttack = attack.copyWith(attacksPerRound: 1);
      final isUtility =
          singleAttack.deliveryType == DprActionDeliveryType.utility ||
              (singleAttack.diceCount == 0 &&
                  singleAttack.secondaryDiceCount == 0 &&
                  singleAttack.damageBonus == 0 &&
                  singleAttack.secondaryDamageBonus == 0 &&
                  !singleAttack.hasDueling &&
                  !singleAttack.hasThrownWeapon &&
                  singleAttack.gwmMode == GwmMode.none);
      final isAttackRoll = !isUtility &&
          singleAttack.deliveryType != DprActionDeliveryType.savingThrow;

      for (int count = 0; count < attack.attacksPerRound; count++) {
        final DprPoint pt;
        if (isAttackRoll) {
          final baseBonus = _calculateBaseAttackBonus(singleAttack);
          final luck = profile.hasHalflingLuck || singleAttack.hasHalflingLuck;
          final baseOdds = computeAttackOddsWithBuffDie(
            attackBonus: baseBonus,
            targetAc: targetAc,
            buffDieSides: singleAttack.attackBuffDiceSides,
            critThreshold: singleAttack.critThreshold,
            mode: _toRollMode(baseAdv),
            rerollOnes: luck,
          );
          baseAttackOddsForSneak.add(baseOdds);

          final AttackOdds effectiveOdds;
          if (priorVexHitProbability > 0.0 && baseAdv == AdvantageType.normal) {
            final advOdds = computeAttackOddsWithBuffDie(
              attackBonus: baseBonus,
              targetAc: targetAc,
              buffDieSides: singleAttack.attackBuffDiceSides,
              critThreshold: singleAttack.critThreshold,
              mode: D20RollMode.advantage,
              rerollOnes: luck,
            );
            effectiveOdds = computeVexConditionalOdds(
              priorHitProbability: priorVexHitProbability,
              oddsWithAdvantage: advOdds,
              oddsWithoutVex: baseOdds,
            );
          } else {
            effectiveOdds = baseOdds;
          }

          pt = _buildAttackPointFromOdds(
            singleAttack,
            targetAc,
            effectiveOdds,
            proficiencyBonus: profile.proficiencyBonus,
          );

          // 2024 Vex Mastery: Hitting grants Advantage on the subsequent attack
          // with probability equal to this attack's hit chance.
          if (attack.weaponMastery == WeaponMastery.vex &&
              baseAdv == AdvantageType.normal) {
            priorVexHitProbability = effectiveOdds.hit;
          } else {
            priorVexHitProbability = 0.0;
          }
        } else {
          pt = calculateSingleAttackDpr(
            singleAttack,
            targetAc,
            baseAdv,
            proficiencyBonus: profile.proficiencyBonus,
            hasHalflingLuck: profile.hasHalflingLuck,
          );
          baseAttackOddsForSneak.add(AttackOdds(
            hit: pt.hitChance,
            crit: pt.critChance,
            regularHit: math.max(0.0, pt.hitChance - pt.critChance),
            miss: math.max(0.0, 1.0 - pt.hitChance),
          ));
          priorVexHitProbability = 0.0;
        }

        totalDpr += pt.dpr;

        if (i == 0 && count == 0) {
          primaryHitChance = pt.hitChance;
          primaryCritChance = pt.critChance;
          primaryDamageOnHit = pt.expectedDamageOnHit;
          primaryDamageOnCrit = pt.expectedDamageOnCrit;
          primaryDamageOnMiss = pt.expectedDamageOnMiss;
        }
      }
    }

    // Rogue Sneak Attack: Once per turn on the first hit (exact first-hit model).
    // Conditioned on all prior attacks missing, no prior attack triggered Vex,
    // so the base (non-Vex) attack odds govern Sneak Attack.
    if (profile.sneakAttackDiceCount > 0 && baseAttackOddsForSneak.isNotEmpty) {
      final sneakDieEv = expectedDieValue(profile.sneakAttackDiceSides);
      final singleSneakDamage = profile.sneakAttackDiceCount * sneakDieEv;
      totalDpr += computeFirstHitSneakAttackExpectedDamage(
        attackOdds: baseAttackOddsForSneak,
        expectedSneakDamage: singleSneakDamage,
      );
    }

    return DprPoint(
      ac: targetAc,
      dpr: totalDpr,
      hitChance: primaryHitChance,
      critChance: primaryCritChance,
      expectedDamageOnHit: primaryDamageOnHit,
      expectedDamageOnCrit: primaryDamageOnCrit,
      expectedDamageOnMiss: primaryDamageOnMiss,
    );
  }

  /// Generates the complete DPR curve across an AC range (e.g. AC 5 to 30).
  static DprCurveData generateCurve(
    DprCombatantProfile profile, {
    AdvantageType? advantageOverride,
    int minAc = 5,
    int maxAc = 30,
  }) {
    final adv = advantageOverride ?? profile.defaultAdvantage;
    final points = <int, DprPoint>{};

    for (int ac = minAc; ac <= maxAc; ac++) {
      points[ac] = calculateProfileDpr(profile, ac, advantageOverride: adv);
    }

    return DprCurveData(
      profile: profile,
      advantage: adv,
      points: points,
    );
  }

  /// Performs full Break-Even Analysis comparing baseline attacks vs Power Attack (-5/+10).
  static DprBreakEvenAnalysis calculatePowerAttackBreakEven(
    DprCombatantProfile baselineProfile, {
    AdvantageType? advantage,
    int minAc = 5,
    int maxAc = 30,
  }) {
    final adv = advantage ?? baselineProfile.defaultAdvantage;

    // Create power attack profile copy with Power Attack 2014 (-5/+10) applied to all attacks
    final powerAttacks = baselineProfile.attacks.map((a) {
      return a.copyWith(gwmMode: GwmMode.v2014PowerAttack);
    }).toList();

    final powerProfile = baselineProfile.copyWith(
      id: '${baselineProfile.id}_power_attack',
      name: '${baselineProfile.name} (Power Attack Active)',
      attacks: powerAttacks,
    );

    final baselineCurve = generateCurve(baselineProfile,
        advantageOverride: adv, minAc: minAc, maxAc: maxAc);
    final powerCurve = generateCurve(powerProfile,
        advantageOverride: adv, minAc: minAc, maxAc: maxAc);

    int? maxOptimalAc;
    bool hadPowerAttackAdvantage = false;

    for (int ac = minAc; ac <= maxAc; ac++) {
      final baseDpr = baselineCurve.pointAt(ac)?.dpr ?? 0;
      final powerDpr = powerCurve.pointAt(ac)?.dpr ?? 0;

      if (powerDpr >= baseDpr) {
        if (!hadPowerAttackAdvantage || maxOptimalAc == ac - 1) {
          maxOptimalAc = ac;
          hadPowerAttackAdvantage = true;
        }
      } else {
        if (hadPowerAttackAdvantage) {
          // First time power attack falls below baseline - this establishes the standard break-even threshold
          break;
        }
      }
    }

    String rec;
    if (maxOptimalAc == null) {
      rec =
          'Power Attack (-5/+10) is suboptimal across all evaluated ACs for this build.';
    } else if (maxOptimalAc >= maxAc) {
      rec =
          'Power Attack (-5/+10) is optimal against ALL target ACs (up to AC $maxAc)!';
    } else {
      rec =
          'Use Power Attack (-5/+10) against target AC $maxOptimalAc or lower. Switch to Normal attacks against AC ${maxOptimalAc + 1}+.';
    }

    return DprBreakEvenAnalysis(
      baselineProfile: baselineProfile,
      powerAttackProfile: powerProfile,
      baselineCurve: baselineCurve,
      powerAttackCurve: powerCurve,
      maxOptimalAc: maxOptimalAc,
      recommendation: rec,
    );
  }

  /// Backwards-compatible alias for [calculatePowerAttackBreakEven].
  static DprBreakEvenAnalysis calculateGwmBreakEven(
    DprCombatantProfile baselineProfile, {
    AdvantageType? advantage,
    int minAc = 5,
    int maxAc = 30,
  }) =>
      calculatePowerAttackBreakEven(
        baselineProfile,
        advantage: advantage,
        minAc: minAc,
        maxAc: maxAc,
      );
}
