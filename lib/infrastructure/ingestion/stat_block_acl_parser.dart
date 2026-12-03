import 'dart:math' as math;
import '../../domain/models/arena/arena_condition.dart';
import '../../domain/models/spellbook_data.dart';
import 'package:vtt_engine_core/simulation/precomputed_attack.dart';

/// Anti-Corruption Layer (ACL) Boundary Parser.
/// Quarantines all unstructured text scraping, regex heuristics, and legacy JSON
/// transformations to the system boundary so the core domain remains 100% strongly typed.
class StatBlockAclParser {
  StatBlockAclParser._();

  static final _reachPattern =
      RegExp(r'reach\s*(\d+)\s*ft', caseSensitive: false);
  static final _slotPattern = RegExp(
      r'(\d+)(?:st|nd|rd|th)\s*level\s*\((\d+)\s*slots?\)',
      caseSensitive: false);
  static final _casterLvlPattern = RegExp(
      r'(\d+)(?:st|nd|rd|th)[- ]level\s+spellcaster',
      caseSensitive: false);
  static final _spellSaveDcPattern =
      RegExp(r'spell\s*save\s*dc\s*(\d+)', caseSensitive: false);
  static final _spellAttackPattern = RegExp(
      r'([+-]?\s*\d+)\s*to\s*hit\s*with\s*spell\s*attacks',
      caseSensitive: false);
  static final _rechargeDayPattern = RegExp(r'(\d+)/day', caseSensitive: false);
  static final _staticAbilitySavePatterns = {
    AbilityType.strength:
        RegExp(r'\b(?:str|strength)\s*([+-]?\s*\d+)', caseSensitive: false),
    AbilityType.dexterity:
        RegExp(r'\b(?:dex|dexterity)\s*([+-]?\s*\d+)', caseSensitive: false),
    AbilityType.constitution:
        RegExp(r'\b(?:con|constitution)\s*([+-]?\s*\d+)', caseSensitive: false),
    AbilityType.intelligence:
        RegExp(r'\b(?:int|intelligence)\s*([+-]?\s*\d+)', caseSensitive: false),
    AbilityType.wisdom:
        RegExp(r'\b(?:wis|wisdom)\s*([+-]?\s*\d+)', caseSensitive: false),
    AbilityType.charisma:
        RegExp(r'\b(?:cha|charisma)\s*([+-]?\s*\d+)', caseSensitive: false),
  };

  // --- Combat Action Rider Pre-Compiled Matchers ---
  static final _grappleRestrainedPattern = RegExp(
    r"target is grappled(?:\s*\(escape DC\s*(\d+)\))?.*?(?:restrained until this grapple ends|until this grapple ends.*?\brestrained\b)",
    caseSensitive: false,
    dotAll: true,
  );
  static final _grapplePattern = RegExp(
    r"target is grappled(?:\s*\(escape DC\s*(\d+)\))?",
    caseSensitive: false,
  );
  static final _restrainedPattern = RegExp(
    r"\btarget is restrained\b|\brestrained until\b",
    caseSensitive: false,
  );
  static final _attributeDrainPattern = RegExp(
    r"target's\s*(Strength|Constitution|Dexterity|Intelligence|Wisdom|Charisma)\s*score is reduced by\s*([^.\n;]+)",
    caseSensitive: false,
    dotAll: true,
  );
  static final _attributeDrainDeathPattern = RegExp(
    r'dies if this reduces (?:its\s+)?(?:Strength|Constitution|Dexterity|Intelligence|Wisdom|Charisma|ability|score)?\s*to 0',
    caseSensitive: false,
  );
  static final _maxHpReductionPattern = RegExp(
    r"target's hit point maximum is reduced by (?:an amount equal to the (?:necrotic )?damage|([^.\n;]+))",
    caseSensitive: false,
  );
  static final _reelingPattern = RegExp(
    r'pulled up to (\d+)\s*feet straight toward',
    caseSensitive: false,
  );
  static final _healingSuppressionPattern = RegExp(
    r"target can't regain hit points(?: until ([^.]+))?",
    caseSensitive: false,
  );
  static final _periodicDamagePattern = RegExp(
    r'takes\s+(?:(?:\(\d+\)|\d+)\s+)?(.+?)\s+damage\s+at\s+the\s+(start|end)\s+of\s+(?:each\s+of\s+)?its\s+turns?',
    caseSensitive: false,
  );
  static final _saveConditionPattern = RegExp(
    r'(?:must\s+succeed\s+on\s+a\s+|takes?.*?and\s+a\s+)(?:DC\s*(\d+)\s+)?(Strength|Dexterity|Constitution|Intelligence|Wisdom|Charisma|STR|DEX|CON|INT|WIS|CHA)?\s*saving\s*throw.*?(?:or\s*(?:be\s*knocked|be|become|fall)?\s*(knocked prone|prone|poisoned|paralyzed|stunned|blinded|deafened|frightened|charmed|unconscious|restrained))',
    caseSensitive: false,
    dotAll: true,
  );
  static final _knockedPronePattern = RegExp(
    r'\b(?:knocked prone|falls? prone)\b',
    caseSensitive: false,
  );
  static final _attackToHitPattern = RegExp(
    r'([+-]?\s*\d+)\s*to\s*hit',
    caseSensitive: false,
  );

  /// Parses an unstructured/third-party [MonsterStatBlock] at the ingestion boundary
  /// to pre-calculate all combat metrics into explicit typed primitives.
  static ({
    Map<int, int> spellSlots,
    List<String> knownSpellIds,
    int spellSaveDc,
    int spellAttackBonus,
    int maxReachFt,
    bool canFly,
    bool hasHover,
    bool canSwim,
    bool canBurrow,
    bool canClimb,
    bool hasEvasion,
    bool hasFlyby,
    bool hasNimbleEscape,
    int maxLegendaryActions,
    int maxLegendaryResistances,
    Map<AbilityType, int> savingThrows,
    Map<String, PrecomputedAttack> attacks,
  }) parseStatBlockBoundary(
    MonsterStatBlock sb, {
    double? challengeRating,
  }) {
    final effectivePb = challengeRating == null
        ? 2
        : proficiencyBonusForChallengeRating(challengeRating);
    final spellCorpus = _buildMonsterSpellCorpus(sb);
    final fullCorpus = _buildMonsterCorpus(sb);

    // 1. Spell Slots
    final slots = <int, int>{};
    if (spellCorpus.isNotEmpty) {
      for (final match in _slotPattern.allMatches(spellCorpus)) {
        final lvl = int.tryParse(match.group(1) ?? '');
        final count = int.tryParse(match.group(2) ?? '');
        if (lvl != null && count != null && lvl >= 1 && lvl <= 9) {
          slots[lvl] = count;
        }
      }

      if (slots.isEmpty) {
        final casterLvlMatch = _casterLvlPattern.firstMatch(spellCorpus);
        if (casterLvlMatch != null) {
          final casterLevel = int.tryParse(casterLvlMatch.group(1) ?? '') ?? 1;
          final matrix = MulticlassSlotMatrix.getSpellSlots(casterLevel);
          for (int i = 0; i < matrix.length; i++) {
            if (matrix[i] > 0) slots[i + 1] = matrix[i];
          }
        }
      }

      if (slots.isEmpty &&
          (spellCorpus.contains('/day') || spellCorpus.contains('at will'))) {
        for (final spell in SpellbookLibrary.allSpells) {
          if (spell.level > 0 && _containsSpell(spellCorpus, spell.name)) {
            slots[spell.level] = (slots[spell.level] ?? 0) + 1;
          }
        }
      }
    }

    // 2. Known Spells
    final knownSpells = <String>[];
    if (spellCorpus.isNotEmpty) {
      for (final spell in SpellbookLibrary.allSpells) {
        if (_containsSpell(spellCorpus, spell.name)) {
          knownSpells.add(spell.id.slug);
        }
      }
    }

    // 3. Spell Save DC
    int dc = 10;
    final dcMatch = _spellSaveDcPattern.firstMatch(fullCorpus);
    if (dcMatch != null) {
      final val = int.tryParse(dcMatch.group(1) ?? '');
      if (val != null) dc = val;
    } else {
      final mods = [sb.intMod, sb.wisMod, sb.chaMod].whereType<int>();
      final castingMod = mods.isEmpty ? 0 : mods.reduce(math.max);
      dc = computeSaveDc(proficiencyBonus: effectivePb, abilityModifier: castingMod);
    }

    // 4. Spell Attack Bonus
    int attackBonus = 0;
    final atkMatch = _spellAttackPattern.firstMatch(fullCorpus);
    if (atkMatch != null) {
      final clean = atkMatch.group(1)!.replaceAll('+', '').replaceAll(' ', '');
      final val = int.tryParse(clean);
      if (val != null) attackBonus = val;
    } else {
      final mods = [sb.intMod, sb.wisMod, sb.chaMod].whereType<int>();
      final castingMod = mods.isEmpty ? 0 : mods.reduce(math.max);
      attackBonus = effectivePb + castingMod;
    }

    // 5. Reach
    int maxReach = 5;
    for (final a in sb.actions) {
      final match = _reachPattern.firstMatch(a.description);
      if (match != null) {
        final r = int.tryParse(match.group(1) ?? '') ?? 5;
        if (r > maxReach) maxReach = r;
      }
    }

    // 6. Mobility & Aerial
    final rawSpeed = sb.speed;
    final speedLower = rawSpeed == null ? '' : rawSpeed.toLowerCase();
    final traitsText = sb.traits
        .map((t) => '${t.name} ${t.description}')
        .join(' ')
        .toLowerCase();
    final actionsText = sb.actions
        .map((a) => '${a.name} ${a.description}')
        .join(' ')
        .toLowerCase();

    final canFly = speedLower.contains('fly') && !speedLower.contains('fly 0');
    final hasHover =
        speedLower.contains('hover') || traitsText.contains('hover');
    final canSwim = speedLower.contains('swim') ||
        traitsText.contains('amphibious') ||
        traitsText.contains('water breathing') ||
        traitsText.contains('breathe air and water') ||
        traitsText.contains('breathe water') ||
        traitsText.contains('breathes underwater');
    final canBurrow = speedLower.contains('burrow');
    final canClimb = speedLower.contains('climb');
    final hasEvasion =
        traitsText.contains('evasion') || actionsText.contains('evasion');
    final hasFlyby = traitsText.contains('flyby');
    final hasNimbleEscape = traitsText.contains('nimble escape');

    // 7. Legendary Actions & Resistances
    int maxLegendaryActions = 0;
    if (sb.legendaryActions.isNotEmpty ||
        fullCorpus.contains('legendary action')) {
      maxLegendaryActions = 3;
    }

    int maxLegendaryResistances = 0;
    for (final t in sb.traits) {
      if (t.name.toLowerCase().contains('legendary resistance')) {
        final match = _rechargeDayPattern.firstMatch(t.name);
        if (match != null) {
          final count = int.tryParse(match.group(1) ?? '');
          if (count != null) {
            maxLegendaryResistances = count;
            break;
          }
        }
        maxLegendaryResistances = 3;
        break;
      }
    }

    // 8. Saving Throw Bonuses
    final savingThrows = <AbilityType, int>{};
    for (final ab in AbilityType.values) {
      final bonus = _computeSavingThrowBonus(sb, ab);
      if (bonus != null) {
        savingThrows[ab] = bonus;
      }
    }

    // 9. Executable Attacks & Action Riders
    final attacks = <String, PrecomputedAttack>{};
    final physMods = [sb.strMod, sb.dexMod].whereType<int>();
    final physMod = physMods.isEmpty ? 0 : physMods.reduce(math.max);
    final fallbackDc = computeSaveDc(
      proficiencyBonus: effectivePb,
      abilityModifier: physMod,
    );
    final allActions = [
      ...sb.actions,
      ...sb.legendaryActions,
    ];

    for (final a in allActions) {
      final desc = a.description;
      final actionKey = a.name.toLowerCase().trim();
      if (actionKey.isEmpty) continue;

      int atkBonus = a.attackBonus ?? 0;
      final atkMatch = _attackToHitPattern.firstMatch(desc);
      if (atkMatch != null) {
        final parsed = int.tryParse(
            atkMatch.group(1)!.replaceAll('+', '').replaceAll(' ', ''));
        if (parsed != null) atkBonus = parsed;
      } else if (a.attackBonus == null &&
          (desc.contains('Attack:') || desc.contains('Hit:'))) {
        atkBonus = effectivePb + physMod;
      }

      final groups = <DamageDieGroup>[];
      int flatBonus = 0;
      final hitIndex = desc.indexOf('Hit:');
      final hitPart = hitIndex >= 0 ? desc.substring(hitIndex) : desc;
      for (final match in DiceExpression.findAll(hitPart)) {
        for (final term in match.expression.diceTerms) {
          groups.add(DamageDieGroup(count: term.count, faces: term.sides));
        }
        flatBonus += match.expression.constantSum;
      }

      final riders = extractRiders(
        desc,
        defaultDc: fallbackDc,
        defaultAbility: AbilityType.strength,
      );

      final attackId = actionKey.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      attacks[actionKey] = PrecomputedAttack(
        attackId: attackId,
        attackBonus: atkBonus,
        flatBonus: flatBonus,
        damageGroups: groups,
        riders: riders,
      );
    }

    return (
      spellSlots: slots,
      knownSpellIds: knownSpells,
      spellSaveDc: dc,
      spellAttackBonus: attackBonus,
      maxReachFt: maxReach,
      canFly: canFly,
      hasHover: hasHover,
      canSwim: canSwim,
      canBurrow: canBurrow,
      canClimb: canClimb,
      hasEvasion: hasEvasion,
      hasFlyby: hasFlyby,
      hasNimbleEscape: hasNimbleEscape,
      maxLegendaryActions: maxLegendaryActions,
      maxLegendaryResistances: maxLegendaryResistances,
      savingThrows: savingThrows,
      attacks: attacks,
    );
  }

  static bool _containsSpell(String corpus, String spellName) {
    final lowerName = spellName.toLowerCase();
    final escaped = RegExp.escape(lowerName);
    return RegExp('\\b$escaped\\b', caseSensitive: false).hasMatch(corpus);
  }

  static String _buildMonsterSpellCorpus(MonsterStatBlock sb) {
    final buffer = StringBuffer();
    for (final t in sb.traits) {
      final nameLower = t.name.toLowerCase();
      if (nameLower.contains('spell') ||
          nameLower.contains('magic') ||
          nameLower.contains('casting') ||
          nameLower.contains('pact') ||
          nameLower.contains('innate')) {
        buffer.writeln('${t.name}: ${t.description}');
      }
    }
    for (final a in sb.actions) {
      final nameLower = a.name.toLowerCase();
      if (nameLower.contains('spell') || nameLower.contains('cast')) {
        buffer.writeln('${a.name}: ${a.description}');
      }
    }
    return buffer
        .toString()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('*', ' ');
  }

  static String _buildMonsterCorpus(MonsterStatBlock sb) {
    final buffer = StringBuffer();
    for (final t in sb.traits) {
      buffer.writeln('${t.name}: ${t.description}');
    }
    for (final a in sb.actions) {
      buffer.writeln('${a.name}: ${a.description}');
    }
    for (final r in sb.reactions) {
      buffer.writeln('${r.name}: ${r.description}');
    }
    if (sb.specialTrait != null) {
      buffer.writeln(sb.specialTrait);
    }
    return buffer
        .toString()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('*', ' ');
  }

  static int? _computeSavingThrowBonus(MonsterStatBlock sb, AbilityType ab) {
    final rawSaves = sb.savingThrows;
    if (rawSaves != null && rawSaves.isNotEmpty) {
      final pattern = _staticAbilitySavePatterns[ab];
      if (pattern != null) {
        final match = pattern.firstMatch(rawSaves);
        if (match != null) {
          final parsed = int.tryParse(match.group(1)!.replaceAll(' ', ''));
          if (parsed != null) return parsed;
        }
      }
    }

    return switch (ab) {
      AbilityType.strength => sb.strMod,
      AbilityType.dexterity => sb.dexMod,
      AbilityType.constitution => sb.conMod,
      AbilityType.intelligence => sb.intMod,
      AbilityType.wisdom => sb.wisMod,
      AbilityType.charisma => sb.chaMod,
    };
  }

  /// Extracts stacked [CombatEffectRider]s from raw action descriptions
  /// at the ingestion boundary using pre-compiled regex tokens.
  static List<CombatEffectRider> extractRiders(
    String text, {
    int? defaultDc,
    AbilityType? defaultAbility,
  }) {
    if (text.isEmpty) return const [];
    final riders = <CombatEffectRider>[];

    // 1. Grappled / Restrained Condition Riders
    final grMatch = _grappleRestrainedPattern.firstMatch(text);
    if (grMatch != null) {
      final dc = int.tryParse(grMatch.group(1) ?? '');
      riders.add(ConditionRider(
        condition: ArenaCondition.grappled,
        requiresSave: false,
        saveDc: dc,
      ));
      riders.add(const ConditionRider(
        condition: ArenaCondition.restrained,
        requiresSave: false,
      ));
    } else {
      final gMatch = _grapplePattern.firstMatch(text);
      if (gMatch != null) {
        final dc = int.tryParse(gMatch.group(1) ?? '');
        riders.add(ConditionRider(
          condition: ArenaCondition.grappled,
          requiresSave: false,
          saveDc: dc,
        ));
      }
      final rMatch = _restrainedPattern.firstMatch(text);
      if (rMatch != null) {
        riders.add(const ConditionRider(
          condition: ArenaCondition.restrained,
          requiresSave: false,
        ));
      }
    }

    // 2. Forced Movement / Reeling Rider
    final reelMatch = _reelingPattern.firstMatch(text);
    if (reelMatch != null) {
      final dist = int.tryParse(reelMatch.group(1) ?? '') ?? 0;
      if (dist > 0) {
        riders.add(ForcedMovementRider(
          pullDistanceFeet: dist,
          toMeleeReach: text.toLowerCase().contains('reach') ||
              text.toLowerCase().contains('straight toward'),
        ));
      }
    }

    // 3. Attribute Drain Rider
    final drainMatch = _attributeDrainPattern.firstMatch(text);
    if (drainMatch != null) {
      final abilityStr = drainMatch.group(1)!;
      final ability = AbilityType.fromLooseString(abilityStr);
      final amountStr = drainMatch.group(2)!.trim();
      final deathAtZero =
          _attributeDrainDeathPattern.hasMatch(text) ||
          text.toLowerCase().contains('target dies if this reduces') ||
          text.toLowerCase().contains('dies if this reduces its');

      final diceMatches = DiceExpression.findAll(amountStr);
      if (diceMatches.isNotEmpty) {
        final d = diceMatches.first.expression.singleDieGroup;
        if (d != null) {
          riders.add(AttributeDrainRider(
            targetAttributeKey: ability.name,
            diceCount: d.count,
            diceSides: d.sides,
            flatBonus: diceMatches.first.expression.constantSum,
            deathAtZero: deathAtZero,
          ));
        }
      } else {
        final flatMatch = RegExp(r'^\s*(\d+)').firstMatch(amountStr);
        if (flatMatch != null) {
          final flatBonus = int.tryParse(flatMatch.group(1)!) ?? 0;
          riders.add(AttributeDrainRider(
            targetAttributeKey: ability.name,
            diceCount: 0,
            diceSides: 0,
            flatBonus: flatBonus,
            deathAtZero: deathAtZero,
          ));
        }
      }
    }

    // 4. Max HP Reduction Rider
    final maxHpMatch = _maxHpReductionPattern.firstMatch(text);
    if (maxHpMatch != null) {
      final textLower = text.toLowerCase();
      final deathAtZero =
          textLower.contains('to 0') || textLower.contains('dies');
      final reductionGroup = maxHpMatch.group(1);
      if (reductionGroup != null && reductionGroup.isNotEmpty) {
        final diceMatches = DiceExpression.findAll(reductionGroup);
        final flatVal = int.tryParse(reductionGroup.trim());
        if (diceMatches.isNotEmpty || flatVal != null) {
          riders.add(MaxHpReductionRider(
            reductionEqualsDamage: false,
            flatReduction: flatVal,
            deathAtZero: deathAtZero,
          ));
        }
      } else {
        riders.add(MaxHpReductionRider(
          reductionEqualsDamage: true,
          deathAtZero: deathAtZero,
        ));
      }
    }

    // 5. Healing Suppression Rider
    final healMatch = _healingSuppressionPattern.firstMatch(text);
    if (healMatch != null) {
      final textLower = text.toLowerCase();
      riders.add(HealingSupressionRider(
        duration: const Duration(hours: 24),
        cureViaRemoveCurse:
            textLower.contains('curse') || textLower.contains('remove curse'),
      ));
    }

    // 6. Periodic / Ongoing Damage Rider
    final dotMatch = _periodicDamagePattern.firstMatch(text);
    if (dotMatch != null) {
      final formulaAndType = dotMatch.group(1)!;
      final isStart = (dotMatch.group(2) ?? '').toLowerCase() == 'start';
      final diceMatches = DiceExpression.findAll(formulaAndType);
      if (diceMatches.isNotEmpty) {
        final match = diceMatches.first;
        final d = match.expression.singleDieGroup;
        if (d != null) {
          final after = formulaAndType.substring(match.end).trim();
          final dmgType = after.isNotEmpty ? after : 'untyped';
          riders.add(PeriodicDamageRider(
            diceCount: d.count,
            diceSides: d.sides,
            flatBonus: match.expression.constantSum,
            damageType: dmgType,
            onTurnStart: isStart,
          ));
        }
      }
    }

    // 7. Condition Saving Throw Riders (e.g. Wolf prone save or poison save)
    final saveMatch = _saveConditionPattern.firstMatch(text);
    if (saveMatch != null) {
      final dcVal = int.tryParse(saveMatch.group(1) ?? '') ?? defaultDc;
      final abilityStr = saveMatch.group(2);
      final ability = abilityStr != null
          ? AbilityType.fromLooseString(abilityStr)
          : defaultAbility;
      final condStr = (saveMatch.group(3) ?? '').toLowerCase();

      final condition = switch (condStr) {
        'knocked prone' || 'prone' || 'fall prone' => ArenaCondition.prone,
        'poisoned' => ArenaCondition.poisoned,
        'paralyzed' => ArenaCondition.paralyzed,
        'stunned' => ArenaCondition.stunned,
        'blinded' => ArenaCondition.blinded,
        'deafened' => ArenaCondition.deafened,
        'frightened' => ArenaCondition.frightened,
        'charmed' => ArenaCondition.charmed,
        'unconscious' => ArenaCondition.unconscious,
        'restrained' => ArenaCondition.restrained,
        _ => null,
      };

      if (condition != null &&
          !riders.any((r) => r is ConditionRider && r.condition == condition)) {
        riders.add(ConditionRider(
          condition: condition,
          requiresSave: true,
          saveDc: dcVal,
          saveAttributeKey: ability?.name,
        ));
      }
    } else {
      final proneMatch = _knockedPronePattern.firstMatch(text);
      if (proneMatch != null &&
          !riders.any((r) =>
              r is ConditionRider && r.condition == ArenaCondition.prone)) {
        riders.add(ConditionRider(
          condition: ArenaCondition.prone,
          requiresSave: defaultDc != null || defaultAbility != null,
          saveDc: defaultDc,
          saveAttributeKey: defaultAbility?.name,
        ));
      }
    }

    return riders;
  }

  /// Parses an unstructured monster feature or trait text, returning pre-calculated
  /// mechanical metrics, action riders, and mobility tags.
  static ({
    List<CombatEffectRider> riders,
    bool canFly,
    bool hasHover,
    bool canSwim,
    bool canBurrow,
    bool canClimb,
    bool hasEvasion,
    bool hasFlyby,
    bool hasNimbleEscape,
    bool hasPackTactics,
    int maxReachFt,
    int? spellSaveDc,
    int? spellAttackBonus,
  }) parseMonsterFeature(String name, String description) {
    final text = '$name $description'.toLowerCase();
    final riders = extractRiders(description);

    final canFly = text.contains('fly') && !text.contains('fly 0');
    final hasHover = text.contains('hover');
    final canSwim = text.contains('swim') ||
        text.contains('amphibious') ||
        text.contains('water breathing') ||
        text.contains('breathe air and water') ||
        text.contains('breathe water') ||
        text.contains('breathes underwater');
    final canBurrow = text.contains('burrow');
    final canClimb = text.contains('climb');
    final hasEvasion = text.contains('evasion');
    final hasFlyby = text.contains('flyby');
    final hasNimbleEscape = text.contains('nimble escape');
    final hasPackTactics = text.contains('pack tactics');

    int maxReach = 5;
    final match = _reachPattern.firstMatch(description);
    if (match != null) {
      final r = int.tryParse(match.group(1) ?? '') ?? 5;
      if (r > maxReach) maxReach = r;
    }

    int? dc;
    final dcMatch = _spellSaveDcPattern.firstMatch(text);
    if (dcMatch != null) {
      dc = int.tryParse(dcMatch.group(1) ?? '');
    }

    int? attackBonus;
    final atkMatch = _spellAttackPattern.firstMatch(text);
    if (atkMatch != null) {
      final clean = atkMatch.group(1)!.replaceAll('+', '').replaceAll(' ', '');
      attackBonus = int.tryParse(clean);
    }

    return (
      riders: riders,
      canFly: canFly,
      hasHover: hasHover,
      canSwim: canSwim,
      canBurrow: canBurrow,
      canClimb: canClimb,
      hasEvasion: hasEvasion,
      hasFlyby: hasFlyby,
      hasNimbleEscape: hasNimbleEscape,
      hasPackTactics: hasPackTactics,
      maxReachFt: maxReach,
      spellSaveDc: dc,
      spellAttackBonus: attackBonus,
    );
  }
}
