import '../spellbook_data.dart';

const List<Spell> srdLevel3Spells = [
  Spell(
    id: EntityId(slug: 'spell_counterspell', ruleset: RulesetVersion.v2024), name: 'Counterspell',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.reaction), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: '60 feet', components: SpellComponents(v: false, s: true, m: false),
    descriptionMarkdown: 'You attempt to interrupt a creature in the process of casting a spell.\n\nThe creature must make a Constitution saving throw against your Spell Save DC. On a failed save, the spell is interrupted and has no effect, and the creature’s action or reaction used to cast the spell is wasted along with any spell slot expended.', higherLevelsMarkdown: 'Casting with higher slots does not alter the saving throw DC.',
    isChangedIn2024: true, diffSummary: 'Major redesign: Instead of an ability check vs DC (10 + level), the opposing caster makes a Constitution saving throw. On failure, the spell is wasted.', diffHighlights: [
      '2014: Automatic success against 3rd level or lower. For 4th+ level spells, roll an ability check using your spellcasting modifier (DC = 10 + spell’s level).',
      '2024: Target caster makes a Constitution saving throw against your Spell Save DC. On a failure, the spell is interrupted and has no effect, and the spell slot is consumed.',
      'Affects all spell levels equally through the save DC, making High-Constitution enemy bosses harder to counterspell.',
    ], tags: [
      'abjuration',
      'reaction',
      'counter',
      'con-save',
      'major-rebalance',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime:
          '1 Reaction, which you take when you see a creature within 60 feet of you casting a spell',
      reactionTrigger: 'You see a creature within 60 feet casting a spell',
      range: '60 feet',
      components: 'S',
      duration: 'Instantaneous',
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      description: [
        'You attempt to interrupt a creature in the process of casting a spell. If the creature is casting a spell of 3rd level or lower, its spell fails and has no effect.',
        'If it is casting a spell of 4th level or higher, make an ability check using your spellcasting ability. The DC equals 10 + the spell’s level. On a success, the creature’s spell fails and has no effect.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the interrupted spell has no effect if its level is less than or equal to the level of the spell slot you used.',
    ),
    rules2024: SpellEditionDetails(
      castingTime:
          '1 Reaction, which you take when you see a creature within 60 feet of you casting a spell',
      reactionTrigger: 'You see a creature within 60 feet casting a spell',
      range: '60 feet',
      components: 'S',
      duration: 'Instantaneous',
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      savingThrow: 'Constitution',
      description: [
        'You attempt to interrupt a creature in the process of casting a spell.',
        'The creature must make a Constitution saving throw against your Spell Save DC. On a failed save, the spell is interrupted and has no effect, and the creature’s action or reaction used to cast the spell is wasted along with any spell slot expended.',
      ],
      higherLevels:
          'Casting with higher slots does not alter the saving throw DC.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_spirit_guardians', ruleset: RulesetVersion.v2024), name: 'Spirit Guardians',
    level: 3, school: 'conjuration', schoolEnum: SpellSchool.conjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: true, rawText: 'Concentration, up to 10 minutes'),
    range: 'Self (15-foot emanation)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a holy symbol'),
    descriptionMarkdown: 'Spirits flit around you in a 15-foot Emanation. You designate creatures to be unaffected. An affected creature’s speed is halved within the emanation.\n\nWhen a creature enters the emanation for the first time on a turn or ends its turn there, it must make a Wisdom saving throw, taking 3d8 Radiant or Necrotic damage on a failure, or half as much on a success (a creature can take this damage only once per turn).', higherLevelsMarkdown: 'Damage increases by 1d8 for each slot level above 3rd.',
    isChangedIn2024: true, diffSummary: 'Harmonized damage trigger: Damage triggers once per turn when a creature enters or ends its turn in the area, resolving "double-dipping" movement exploits.', diffHighlights: [
      '2014: 15 ft emanation, deals 3d8 Radiant/Necrotic on Wisdom save when target enters area or starts turn there.',
      '2024: 15 ft emanation, clarifies once per turn trigger upon entry or end of turn, dealing 3d8 Radiant/Necrotic damage.',
    ], tags: ['cleric', 'aoe', 'radiant', 'necrotic', 'concentration', 'level 3'],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (15-foot radius)',
      components: 'V, S, M (a holy symbol)',
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.cleric],
      rollFormula: '3d8',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 8, dicePerSlotLevel: 1),
      damageOrHealType: 'Radiant or Necrotic',
      savingThrow: 'Wisdom',
      description: [
        'You call forth spirits to protect you. They flit around you to a distance of 15 feet for the duration. When you cast this spell, you can designate any number of creatures you can see to be unaffected by it.',
        'An affected creature’s speed is halved in the area, and when the creature enters the area for the first time on a turn or starts its turn there, it must make a Wisdom saving throw. On a failed save, it takes 3d8 radiant damage (if good or neutral) or 3d8 necrotic damage (if evil). Half damage on success.',
      ],
      higherLevels:
          'Slot 4th+: Damage increases by 1d8 for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (15-foot emanation)',
      components: 'V, S, M (a holy symbol)',
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.cleric],
      rollFormula: '3d8',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 8, dicePerSlotLevel: 1),
      damageOrHealType: 'Radiant or Necrotic',
      savingThrow: 'Wisdom',
      description: [
        'Spirits flit around you in a 15-foot Emanation. You designate creatures to be unaffected. An affected creature’s speed is halved within the emanation.',
        'When a creature enters the emanation for the first time on a turn or ends its turn there, it must make a Wisdom saving throw, taking 3d8 Radiant or Necrotic damage on a failure, or half as much on a success (a creature can take this damage only once per turn).',
      ],
      higherLevels: 'Damage increases by 1d8 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_fireball', ruleset: RulesetVersion.v2024), name: "Zorvax's Glimmering Ward",
    level: 3, school: 'evocation', schoolEnum: SpellSchool.evocation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: '150 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a ball of bat guano and pitch'),
    descriptionMarkdown: 'A bright streak flashes from you to a point you choose within range and blossoms into an explosion of flame.\n\nEach creature in a 20-foot-radius Sphere centered on that point must make a Dexterity saving throw. A target takes 8d6 Fire damage on a failed save, or half as much on a successful one.\n\nThe fire spreads around corners and ignites flammable objects in the area that aren’t being worn or carried.', higherLevelsMarkdown: 'Damage increases by 1d6 for each slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'The iconic 8d6 fire AOE remains mechanically identical in 2024 with modernized wording.', tags: ['fire', 'aoe', 'damage', 'evocation', 'level 3'],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '150 feet',
      components: 'V, S, M (a tiny ball of bat guano and pitch)',
      materialDetails: SpellMaterialComponent(
          description: 'a tiny ball of bat guano and pitch'),
      duration: 'Instantaneous',
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      rollFormula: '8d6',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 8, diceSides: 6, dicePerSlotLevel: 1),
      damageOrHealType: 'Fire',
      savingThrow: 'Dexterity',
      description: [
        'A bright streak flashes from your pointing finger to a point you choose within range and then blossoms with a low roar into an explosion of flame.',
        'Each creature in a 20-foot-radius sphere centered on that point must make a Dexterity saving throw. A target takes 8d6 fire damage on a failed save, or half as much damage on a successful one.',
        'The fire spreads around corners. It ignites flammable objects in the area that aren’t being worn or carried.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d6 for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '150 feet',
      components: 'V, S, M (a ball of bat guano and pitch)',
      materialDetails:
          SpellMaterialComponent(description: 'a ball of bat guano and pitch'),
      duration: 'Instantaneous',
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      rollFormula: '8d6',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 8, diceSides: 6, dicePerSlotLevel: 1),
      damageOrHealType: 'Fire',
      savingThrow: 'Dexterity',
      description: [
        'A bright streak flashes from you to a point you choose within range and blossoms into an explosion of flame.',
        'Each creature in a 20-foot-radius Sphere centered on that point must make a Dexterity saving throw. A target takes 8d6 Fire damage on a failed save, or half as much on a successful one.',
        'The fire spreads around corners and ignites flammable objects in the area that aren’t being worn or carried.',
      ],
      higherLevels: 'Damage increases by 1d6 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_lightning_bolt', ruleset: RulesetVersion.v2024), name: 'Lightning Bolt',
    level: 3, school: 'evocation', schoolEnum: SpellSchool.evocation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: 'Self (100-foot line)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'fur and a rod of amber or crystal'),
    descriptionMarkdown: 'A stroke of lightning forming a 100-foot line 5 feet wide deals 8d6 Lightning damage on failed Dexterity save (half on success).', higherLevelsMarkdown: 'Damage increases by 1d6 for each slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'A stroke of lightning forming a line 100 feet long and 5 feet wide blasts out dealing 8d6 lightning damage on Dexterity save.', tags: ['lightning', 'aoe', 'line', 'damage', 'evocation', 'level 3'],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (100-foot line)',
      components:
          'V, S, M (a bit of fur and a rod of amber, crystal, or glass)',
      materialDetails: SpellMaterialComponent(
          description: 'a bit of fur and a rod of amber, crystal, or glass'),
      duration: 'Instantaneous',
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      rollFormula: '8d6',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 8, diceSides: 6, dicePerSlotLevel: 1),
      damageOrHealType: 'Lightning',
      savingThrow: 'Dexterity',
      description: [
        'A stroke of lightning forming a line 100 feet long and 5 feet wide blasts out from you in a direction you choose.',
        'Each creature in the line must make a Dexterity saving throw. A creature takes 8d6 lightning damage on a failed save, or half as much damage on a successful one.',
        'The lightning ignites flammable objects in the area that aren’t being worn or carried.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d6 for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (100-foot line)',
      components: 'V, S, M (fur and a rod of amber or crystal)',
      materialDetails: SpellMaterialComponent(
          description: 'fur and a rod of amber or crystal'),
      duration: 'Instantaneous',
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      rollFormula: '8d6',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 8, diceSides: 6, dicePerSlotLevel: 1),
      damageOrHealType: 'Lightning',
      savingThrow: 'Dexterity',
      description: [
        'A stroke of lightning forming a 100-foot line 5 feet wide deals 8d6 Lightning damage on failed Dexterity save (half on success).',
      ],
      higherLevels: 'Damage increases by 1d6 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_fly', ruleset: RulesetVersion.v2024), name: 'Fly',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: true, rawText: 'Concentration, up to 10 minutes'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a wing feather'),
    descriptionMarkdown: 'You touch a willing creature. The target gains a flying speed of 60 feet for the duration.', higherLevelsMarkdown: 'Target one additional creature for each slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'Grants a creature a flying speed of 60 feet for the duration (+1 creature per higher slot).', tags: [
      'flight',
      'mobility',
      'buff',
      'concentration',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (a wing feather from any bird)',
      materialDetails:
          SpellMaterialComponent(description: 'a wing feather from any bird'),
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      description: [
        'You touch a willing creature. The target gains a flying speed of 60 feet for the duration.',
        'When the spell ends, the target falls if it is still aloft, unless it can stop the fall.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, you can target one additional creature for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (a wing feather)',
      materialDetails: SpellMaterialComponent(description: 'a wing feather'),
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      description: [
        'You touch a willing creature. The target gains a flying speed of 60 feet for the duration.',
      ],
      higherLevels:
          'Target one additional creature for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_haste', ruleset: RulesetVersion.v2024), name: 'Haste',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '30 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a shaving of licorice root'),
    descriptionMarkdown: 'Target willing creature doubles speed, gains +2 AC, Advantage on Dexterity saves, and gains an extra action each turn (Attack with 1 strike, Dash, Disengage, Hide, or Utilize). Lethargy triggers when it ends.',
    isChangedIn2024: false, diffSummary: 'Doubles target speed, +2 AC, advantage on Dex saves, and gives an additional action each turn (with 1 round lethargy when it ends).', tags: ['speed', 'extra-action', 'ac', 'buff', 'concentration', 'level 3'],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S, M (a shaving of licorice root)',
      materialDetails:
          SpellMaterialComponent(description: 'a shaving of licorice root'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      description: [
        'Choose a willing creature that you can see within range. Until the spell ends, the target’s speed is doubled, it gains a +2 bonus to AC, it has advantage on Dexterity saving throws, and it gains an additional action on each of its turns.',
        'That action can be used only to take the Attack (one weapon attack only), Dash, Disengage, Hide, or Use an Object action.',
        'When the spell ends, the target can’t move or take actions until after its next turn, as a wave of lethargy sweeps over it.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S, M (a shaving of licorice root)',
      materialDetails:
          SpellMaterialComponent(description: 'a shaving of licorice root'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      description: [
        'Target willing creature doubles speed, gains +2 AC, Advantage on Dexterity saves, and gains an extra action each turn (Attack with 1 strike, Dash, Disengage, Hide, or Utilize). Lethargy triggers when it ends.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_revivify', ruleset: RulesetVersion.v2024), name: 'Revivify',
    level: 3, school: 'necromancy', schoolEnum: SpellSchool.necromancy,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'diamonds worth 300+ gp, which the spell consumes'),
    descriptionMarkdown: 'You touch a creature that died within the last minute. It returns to life with 1 Hit Point. Missing body parts are not restored.',
    isChangedIn2024: false, diffSummary: 'Restores life with 1 HP to a creature that died within the last minute (costs 300 gp diamonds).', tags: [
      'revive',
      'resurrection',
      'life',
      'healing',
      'costly-component',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (diamonds worth 300 gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'diamonds worth 300 gp, consumed by the spell',
        hasCost: true,
        costInGp: 300,
        isConsumed: true,
      ),
      duration: 'Instantaneous',
      classes: [SpellClass.cleric, SpellClass.paladin, SpellClass.ranger],
      description: [
        'You touch a creature that has died within the last minute. That creature returns to life with 1 hit point.',
        'This spell can’t return to life a creature that has died of old age, nor can it restore any missing body parts.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (diamonds worth 300+ gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'diamonds worth 300+ gp, consumed by the spell',
        hasCost: true,
        costInGp: 300,
        isConsumed: true,
      ),
      duration: 'Instantaneous',
      classes: [SpellClass.cleric, SpellClass.paladin, SpellClass.ranger],
      description: [
        'You touch a creature that died within the last minute. It returns to life with 1 Hit Point. Missing body parts are not restored.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_dispel_magic', ruleset: RulesetVersion.v2024), name: 'Dispel Magic',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: '120 feet', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'Choose one creature, object, or magical effect within range. Any spell of 3rd level or lower on the target ends. For higher level spells, make an ability check against DC (10 + spell’s level).', higherLevelsMarkdown: 'Automatically dispels spells of equal or lower level to the slot expended.',
    isChangedIn2024: false, diffSummary: 'Ends any spell of 3rd level or lower on the target, or requires an ability check vs DC (10 + level) for higher spells.', tags: ['dispel', 'anti-magic', 'abjuration', 'level 3'],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.paladin,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'Choose one creature, object, or magical effect within range. Any spell of 3rd level or lower on the target ends.',
        'For each spell of 4th level or higher on the target, make an ability check using your spellcasting ability. The DC equals 10 + the spell’s level. On a successful check, the spell ends.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, you automatically end the effects of a spell on the target if the spell’s level is equal to or less than the level of the spell slot you used.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.paladin,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'Choose one creature, object, or magical effect within range. Any spell of 3rd level or lower on the target ends. For higher level spells, make an ability check against DC (10 + spell’s level).',
      ],
      higherLevels:
          'Automatically dispels spells of equal or lower level to the slot expended.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_conjure_animals', ruleset: RulesetVersion.v2024), name: 'Conjure Animals',
    level: 3, school: 'conjuration', schoolEnum: SpellSchool.conjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: true, rawText: 'Concentration, up to 10 minutes'),
    range: '60 feet (10-foot emanation)', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'You summon spirits of nature that take the form of a pack of spectral animals in a 10-foot-radius Emanation centered on a point you choose within range.\n\nWhen the emanation appears and whenever a creature hostile to you enters the area for the first time on a turn or ends its turn there, it must make a Dexterity saving throw, taking 3d10 Radiant damage on a failure, or half as much on a success.\n\nOnce on your turn, you can move the spirits up to 30 feet to an unoccupied space within range as a Bonus Action.', higherLevelsMarkdown: 'When cast using a 4th-level slot or higher, damage increases by 1d10 for each slot level above 3rd.',
    isChangedIn2024: true, diffSummary: 'Complete redesign: No longer summons 1-8 individual creature tokens that flood combat initiative. Now creates a 10-ft spiritual pack emanation that deals 3d10 radiant damage on Dexterity save and grants advantage on Opportunity Attacks.', diffHighlights: [
      '2014: 1 Action, 60 ft, Concentration (1 hr). Summons 1-8 physical beast stat blocks (e.g. 8 wolves/velociraptors with Pack Tactics) rolling separate initiatives.',
      '2024: 1 Action, 60 ft (10-ft emanation), Concentration (10 min). Summons spectral nature spirits that move with you or to a point. Deals 3d10 Radiant damage on failed Dex save (+1d10 per slot above 3rd). Prevents initiative clutter.',
    ], tags: [
      'summon',
      'beasts',
      'druid',
      'ranger',
      'emanation',
      'redesign',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '60 feet',
      components: 'V, S',
      duration: 'Concentration, up to 1 hour',
      concentration: true,
      classes: [SpellClass.druid, SpellClass.ranger],
      rollFormula: '2d4',
      damageOrHealType: 'Beast Minions',
      description: [
        'You summon fey spirits that take the form of beasts and appear in unoccupied spaces that you can see within range.',
        'Choose one of the following options: One beast of CR 2 or lower, Two beasts of CR 1 or lower, Four beasts of CR 1/2 or lower, or Eight beasts of CR 1/4 or lower.',
        'Each beast is considered fey, and it disappears when it drops to 0 hit points or when the spell ends. The summoned creatures are friendly to you and your companions, roll initiative as a group, and obey verbal commands.',
      ],
      higherLevels:
          'Slot 5th: twice the creatures. Slot 7th: three times the creatures. Slot 9th: four times the creatures.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '60 feet (10-foot emanation)',
      components: 'V, S',
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.druid, SpellClass.ranger],
      rollFormula: '3d10',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 10, dicePerSlotLevel: 1),
      damageOrHealType: 'Radiant',
      savingThrow: 'Dexterity',
      description: [
        'You summon spirits of nature that take the form of a pack of spectral animals in a 10-foot-radius Emanation centered on a point you choose within range.',
        'When the emanation appears and whenever a creature hostile to you enters the area for the first time on a turn or ends its turn there, it must make a Dexterity saving throw, taking 3d10 Radiant damage on a failure, or half as much on a success.',
        'Once on your turn, you can move the spirits up to 30 feet to an unoccupied space within range as a Bonus Action.',
      ],
      higherLevels:
          'When cast using a 4th-level slot or higher, damage increases by 1d10 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_animate_dead', ruleset: RulesetVersion.v2024), name: 'Animate Dead',
    level: 3, school: 'necromancy', schoolEnum: SpellSchool.necromancy,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous (24 hours control)'),
    range: '10 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a drop of blood, flesh, and bone dust'),
    descriptionMarkdown: 'This spell creates an undead servant. Choose a pile of bones or a corpse of a Medium or Small humanoid within range.\n\nThe spell raises it as a Skeleton (from bones) or Zombie (from corpse).\n\nYou can use a Bonus Action to mentally command the creature if it is within 60 feet. Control lasts 24 hours before reassertion is required.', higherLevelsMarkdown: 'Cast with a 4th-level slot or higher to animate or reassert control over two additional undead per slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'Classic necromancy spell that creates a Skeleton or Zombie servant from a pile of bones or corpse for 24 hours.', tags: ['undead', 'skeleton', 'zombie', 'necromancy', 'minion', 'level 3'],
    rules2014: SpellEditionDetails(
      castingTime: '1 minute',
      range: '10 feet',
      components:
          'V, S, M (a drop of blood, a piece of flesh, and a pinch of bone dust)',
      materialDetails: SpellMaterialComponent(
          description:
              'a drop of blood, a piece of flesh, and a pinch of bone dust'),
      duration: 'Instantaneous (24 hours control)',
      classes: [SpellClass.cleric, SpellClass.wizard],
      description: [
        'This spell creates an undead servant. Choose a pile of bones or a corpse of a Medium or Small humanoid within range.',
        'Your spell imbues the target with a foul mimicry of life, raising it as an undead creature (a skeleton if bones, or a zombie if corpse).',
        'On each of your turns, you can use a bonus action to mentally command any creature you made with this spell if the creature is within 60 feet of you. The creature is under your control for 24 hours, after which you must cast this spell again to reassert control.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, you animate or assert control over two additional undead creatures for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 minute',
      range: '10 feet',
      components: 'V, S, M (a drop of blood, flesh, and bone dust)',
      materialDetails: SpellMaterialComponent(
          description: 'a drop of blood, flesh, and bone dust'),
      duration: 'Instantaneous (24 hours control)',
      classes: [SpellClass.cleric, SpellClass.wizard],
      description: [
        'This spell creates an undead servant. Choose a pile of bones or a corpse of a Medium or Small humanoid within range.',
        'The spell raises it as a Skeleton (from bones) or Zombie (from corpse).',
        'You can use a Bonus Action to mentally command the creature if it is within 60 feet. Control lasts 24 hours before reassertion is required.',
      ],
      higherLevels:
          'Cast with a 4th-level slot or higher to animate or reassert control over two additional undead per slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_beacon_of_hope', ruleset: RulesetVersion.v2024), name: 'Beacon of Hope',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '30 feet', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'Grants Advantage on Wisdom & Death saving throws, and maximizes all incoming healing dice for chosen allies.',
    isChangedIn2024: false, diffSummary: 'Grants advantage on Wisdom saves and death saving throws to chosen creatures within 30 feet, and maximizes all healing received.', tags: [
      'buff',
      'max-healing',
      'death-save-advantage',
      'concentration',
      'cleric',
      'level 3',
      'abjuration'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S',
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.cleric],
      description: [
        'This spell bestows hope and vitality. Choose any number of creatures within range. For the duration, each target has advantage on Wisdom saving throws and death saving throws, and regains the maximum number of hit points possible from any healing.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S',
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.cleric],
      description: [
        'Grants Advantage on Wisdom & Death saving throws, and maximizes all incoming healing dice for chosen allies.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_bestow_curse', ruleset: RulesetVersion.v2024), name: 'Bestow Curse',
    level: 3, school: 'necromancy', schoolEnum: SpellSchool.necromancy,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'Curses target with stat disadvantage, turn skipping, or +1d8 Necrotic damage on attacks on failed Wisdom save.', higherLevelsMarkdown: 'Removes concentration at 5th level or higher and scales duration up to permanent at 9th level.',
    isChangedIn2024: false, diffSummary: 'Places a curse on a creature (disadvantage on ability checks/saves of one stat, disadvantage on attacks against you, wasted turns on Wisdom save, or extra 1d8 necrotic damage).', tags: [
      'curse',
      'debuff',
      'concentration',
      'cleric',
      'bard',
      'wizard',
      'level 3',
      'necromancy'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.bard, SpellClass.cleric, SpellClass.wizard],
      savingThrow: 'Wisdom',
      description: [
        'You touch a creature, and that creature must succeed on a Wisdom saving throw or become cursed for the duration of the spell.',
        'Choose the nature of the curse: disadvantage on ability checks and saving throws of one ability score; disadvantage on attack rolls against you; DC save each turn or do nothing; or attacks against target deal extra 1d8 necrotic damage.',
      ],
      higherLevels:
          '5th/6th level slot: 8 hours (no concentration). 7th/8th: 24 hours (no conc). 9th: until dispelled (no conc).',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.bard, SpellClass.cleric, SpellClass.wizard],
      savingThrow: 'Wisdom',
      description: [
        'Curses target with stat disadvantage, turn skipping, or +1d8 Necrotic damage on attacks on failed Wisdom save.',
      ],
      higherLevels:
          'Removes concentration at 5th level or higher and scales duration up to permanent at 9th level.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_daylight', ruleset: RulesetVersion.v2024), name: 'Daylight',
    level: 3, school: 'evocation', schoolEnum: SpellSchool.evocation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: false, rawText: '1 hour'),
    range: '60 feet', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'Creates a 60-foot radius sphere of bright daylight that dispels magical darkness of level 3 or lower.',
    isChangedIn2024: false, diffSummary: 'Sheds bright daylight in a 60-foot radius sphere and dispels any magical darkness created by a spell of 3rd level or lower.', tags: [
      'light',
      'darkness-counter',
      'evocation',
      'cleric',
      'druid',
      'paladin',
      'ranger',
      'sorcerer',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '60 feet',
      components: 'V, S',
      duration: '1 hour',
      classes: [
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.paladin,
        SpellClass.ranger,
        SpellClass.sorcerer
      ],
      description: [
        'A 60-foot-radius sphere of light spreads out from a point you choose within range. The sphere is bright light and sheds dim light for an additional 60 feet.',
        'If any of this spell’s area overlaps with an area of darkness created by a spell of 3rd level or lower, the spell that created the darkness is dispelled.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '60 feet',
      components: 'V, S',
      duration: '1 hour',
      classes: [
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.paladin,
        SpellClass.ranger,
        SpellClass.sorcerer
      ],
      description: [
        'Creates a 60-foot radius sphere of bright daylight that dispels magical darkness of level 3 or lower.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_mass_healing_word', ruleset: RulesetVersion.v2024), name: 'Mass Healing Word',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.bonusAction), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: '60 feet', components: SpellComponents(v: true, s: false, m: false),
    descriptionMarkdown: 'Up to six creatures of your choice within 60 feet regain 2d4 + spellcasting ability modifier Hit Points.', higherLevelsMarkdown: 'Healing increases by 2d4 for each slot level above 3rd.',
    isChangedIn2024: true, diffSummary: 'Bonus Action healing spell restoring 2d4 + mod to up to 6 creatures within 60 feet (dice doubled in 2024, Abjuration).', diffHighlights: [
      '2014: 1 Bonus Action, Evocation. Restores 1d4 + spellcasting ability modifier.',
      '2024: 1 Bonus Action, Abjuration. Restores 2d4 + spellcasting ability modifier.',
    ], tags: [
      'healing',
      'bonus-action',
      'group-heal',
      'cleric',
      'bard',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      schoolOverride: SpellSchool.evocation,
      castingTime: '1 Bonus Action',
      range: '60 feet',
      components: 'V',
      duration: 'Instantaneous',
      classes: [SpellClass.bard, SpellClass.cleric],
      rollFormula: '1d4 + mod',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 1, diceSides: 4, dicePerSlotLevel: 1),
      damageOrHealType: 'Healing',
      description: [
        'As you call out words of restoration, up to six creatures of your choice that you can see within range regain hit points equal to 1d4 + your spellcasting ability modifier. This spell has no effect on undead or constructs.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the healing increases by 1d4 for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      schoolOverride: SpellSchool.abjuration,
      castingTime: '1 Bonus Action',
      range: '60 feet',
      components: 'V',
      duration: 'Instantaneous',
      classes: [SpellClass.bard, SpellClass.cleric],
      rollFormula: '2d4 + mod',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 2, diceSides: 4, dicePerSlotLevel: 2),
      damageOrHealType: 'Healing',
      description: [
        'Up to six creatures of your choice within 60 feet regain 2d4 + spellcasting ability modifier Hit Points.',
      ],
      higherLevels: 'Healing increases by 2d4 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_remove_curse', ruleset: RulesetVersion.v2024), name: 'Remove Curse',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'Lifts all curses from touched creature or object and breaks attunement to cursed items.',
    isChangedIn2024: false, diffSummary: 'Instantly ends all curses affecting one creature or object you touch, and breaks attunement to cursed items.', tags: [
      'curse-removal',
      'utility',
      'cleric',
      'paladin',
      'warlock',
      'wizard',
      'abjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [
        SpellClass.cleric,
        SpellClass.paladin,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'At your touch, all curses affecting one creature or object end. If the object is a cursed magic item, its curse remains, but the spell breaks its owner’s attunement to the object so it can be removed or discarded.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [
        SpellClass.cleric,
        SpellClass.paladin,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'Lifts all curses from touched creature or object and breaks attunement to cursed items.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_sending', ruleset: RulesetVersion.v2024), name: 'Sending',
    level: 3, school: 'evocation', schoolEnum: SpellSchool.evocation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 6, requiresConcentration: false, rawText: '1 round'),
    range: 'Unlimited', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'fine copper wire'),
    descriptionMarkdown: 'Sends 25-word mental message across any distance with an immediate 25-word mental response.',
    isChangedIn2024: false, diffSummary: 'Sends a short mental message of 25 words or fewer to any creature with whom you are familiar, across any distance or plane (5% chance of failure across planes).', tags: [
      'communication',
      'telepathy',
      'cross-plane',
      'cleric',
      'bard',
      'wizard',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Unlimited',
      components: 'V, S, M (a short piece of fine copper wire)',
      materialDetails: SpellMaterialComponent(
          description: 'a short piece of fine copper wire'),
      duration: '1 round',
      classes: [SpellClass.bard, SpellClass.cleric, SpellClass.wizard],
      description: [
        'You send a short message of twenty-five words or fewer to a creature with which you are familiar. The creature hears the message in its mind, recognizes you as the sender if it knows you, and can answer in a like manner immediately.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Unlimited',
      components: 'V, S, M (fine copper wire)',
      materialDetails: SpellMaterialComponent(description: 'fine copper wire'),
      duration: '1 round',
      classes: [SpellClass.bard, SpellClass.cleric, SpellClass.wizard],
      description: [
        'Sends 25-word mental message across any distance with an immediate 25-word mental response.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_speak_with_dead', ruleset: RulesetVersion.v2024), name: 'Speak with Dead',
    level: 3, school: 'necromancy', schoolEnum: SpellSchool.necromancy,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: false, rawText: '10 minutes'),
    range: '10 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'burning incense'),
    descriptionMarkdown: 'Allows you to ask up to five questions to a deceased corpse.',
    isChangedIn2024: false, diffSummary: 'Grants the semblance of life to a corpse, allowing you to ask it up to 5 questions.', tags: [
      'interrogation',
      'corpse',
      'divination',
      'cleric',
      'bard',
      'necromancy',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '10 feet',
      components: 'V, S, M (burning incense)',
      materialDetails: SpellMaterialComponent(description: 'burning incense'),
      duration: '10 minutes',
      classes: [SpellClass.bard, SpellClass.cleric],
      description: [
        'You grant the semblance of life and intelligence to a corpse of your choice within range, allowing it to answer the questions you pose. You can ask the corpse up to five questions.',
        'The corpse knows only what it knew in life, including the languages it knew. Answers are usually brief, cryptic, or repetitive.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '10 feet',
      components: 'V, S, M (burning incense)',
      materialDetails: SpellMaterialComponent(description: 'burning incense'),
      duration: '10 minutes',
      classes: [SpellClass.bard, SpellClass.cleric],
      description: [
        'Allows you to ask up to five questions to a deceased corpse.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_glyph_of_warding', ruleset: RulesetVersion.v2024), name: 'Glyph of Warding',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.permanent, durationSeconds: 0, requiresConcentration: false, rawText: 'Until dispelled or triggered'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'powdered diamond worth 200 gp, consumed'),
    descriptionMarkdown: 'Magical trap dealing 5d8 elemental damage or releasing a stored spell when triggered.', higherLevelsMarkdown: 'Damage increases by 1d8 per slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'Inscribes an explosive rune (5d8 damage) or spell glyph storing a spell of 3rd level or lower that triggers upon a condition.', tags: [
      'trap',
      'prep',
      'store-spell',
      'abjuration',
      'costly-component',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 hour',
      range: 'Touch',
      components:
          'V, S, M (incense and powdered diamond worth at least 200 gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'incense and powdered diamond worth 200 gp',
        hasCost: true,
        costInGp: 200,
        isConsumed: true,
      ),
      duration: 'Until dispelled or triggered',
      classes: [SpellClass.bard, SpellClass.cleric, SpellClass.wizard],
      rollFormula: '5d8',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 5, diceSides: 8, dicePerSlotLevel: 1),
      damageOrHealType: 'Acid, Cold, Fire, Lightning, or Thunder',
      savingThrow: 'Dexterity',
      description: [
        'When you cast this spell, you inscribe a glyph that harms other creatures, either upon a surface or within an object.',
        'Explosive Runes deal 5d8 damage in a 20-foot sphere on failed Dexterity save. Spell Glyph stores a spell of 3rd level or lower that activates on trigger.',
      ],
      higherLevels:
          'Damage increases by 1d8, or stores spell 1 level higher, per slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 hour',
      range: 'Touch',
      components: 'V, S, M (powdered diamond worth 200 gp, consumed)',
      materialDetails: SpellMaterialComponent(
        description: 'powdered diamond worth 200 gp',
        hasCost: true,
        costInGp: 200,
        isConsumed: true,
      ),
      duration: 'Until dispelled or triggered',
      classes: [SpellClass.bard, SpellClass.cleric, SpellClass.wizard],
      rollFormula: '5d8',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 5, diceSides: 8, dicePerSlotLevel: 1),
      damageOrHealType: 'Elemental / Stored Spell',
      savingThrow: 'Dexterity',
      description: [
        'Magical trap dealing 5d8 elemental damage or releasing a stored spell when triggered.',
      ],
      higherLevels: 'Damage increases by 1d8 per slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_slow', ruleset: RulesetVersion.v2024), name: 'Slow',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '120 feet (40-foot cube)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'molasses'),
    descriptionMarkdown: 'You alter time around up to six creatures in a 40-foot cube. On a failed Wisdom save: speed is halved, takes -2 penalty to AC and DEX saves, can’t use reactions, and can take either an action or a bonus action on its turn, not both. Spells with 1 action casting time have a 50% chance of being delayed.',
    isChangedIn2024: false, diffSummary: 'Alters time around up to six creatures in a 40-foot cube: halves speed, -2 AC and DEX saves, prevents reactions, and limits actions on failed Wisdom save.', tags: [
      'debuff',
      'action-denial',
      'aoe',
      'concentration',
      'sorcerer',
      'wizard',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (40-foot cube)',
      components: 'V, S, M (a drop of molasses)',
      materialDetails:
          SpellMaterialComponent(description: 'a drop of molasses'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      savingThrow: 'Wisdom',
      description: [
        'You alter time around up to six creatures in a 40-foot cube. On a failed Wisdom save: speed is halved, takes -2 penalty to AC and DEX saves, can’t use reactions, and can take either an action or a bonus action on its turn, not both. Spells with 1 action casting time have a 50% chance of being delayed.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (40-foot cube)',
      components: 'V, S, M (molasses)',
      materialDetails: SpellMaterialComponent(description: 'molasses'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      savingThrow: 'Wisdom',
      description: [
        'You alter time around up to six creatures in a 40-foot cube. On a failed Wisdom save: speed is halved, takes -2 penalty to AC and DEX saves, can’t use reactions, and can take either an action or a bonus action on its turn, not both. Spells with 1 action casting time have a 50% chance of being delayed.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_blink', ruleset: RulesetVersion.v2024), name: 'Blink',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: false, rawText: '1 minute'),
    range: 'Self', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'Roll a d20 at the end of each of your turns for the duration of the spell. On a roll of 11 or higher, you vanish from your current plane of existence and appear in the Ethereal Plane (the border regions between the Ethereal Plane and your current plane).\n\nAt the start of your next turn, you return to an unoccupied space of your choice that you can see within 10 feet of the space you vanished from. While on the Ethereal Plane, you can see and hear the plane you originated from, but everything looks ghostly and gray, and you can’t see anything more than 60 feet away.',
    isChangedIn2024: false, diffSummary: 'At the end of each turn, roll a d20: on 11+, vanish into the Ethereal Plane until the start of your next turn (cannot be targeted or affected while on the Ethereal Plane). Non-concentration.', tags: [
      'ethereal',
      'defense',
      'mobility',
      'non-concentration',
      'sorcerer',
      'wizard',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self',
      components: 'V, S',
      duration: '1 minute',
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      description: [
        'Roll a d20 at the end of each of your turns for the duration of the spell. On a roll of 11 or higher, you vanish from your current plane of existence and appear in the Ethereal Plane (the border regions between the Ethereal Plane and your current plane).',
        'At the start of your next turn, you return to an unoccupied space of your choice that you can see within 10 feet of the space you vanished from. While on the Ethereal Plane, you can see and hear the plane you originated from, but everything looks ghostly and gray, and you can’t see anything more than 60 feet away.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self',
      components: 'V, S',
      duration: '1 minute',
      classes: [SpellClass.sorcerer, SpellClass.wizard],
      description: [
        'Roll a d20 at the end of each of your turns for the duration of the spell. On a roll of 11 or higher, you vanish from your current plane of existence and appear in the Ethereal Plane (the border regions between the Ethereal Plane and your current plane).',
        'At the start of your next turn, you return to an unoccupied space of your choice that you can see within 10 feet of the space you vanished from. While on the Ethereal Plane, you can see and hear the plane you originated from, but everything looks ghostly and gray, and you can’t see anything more than 60 feet away.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_call_lightning', ruleset: RulesetVersion.v2024), name: 'Call Lightning',
    level: 3, school: 'conjuration', schoolEnum: SpellSchool.conjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: true, rawText: 'Concentration, up to 10 minutes'),
    range: '120 feet (60-foot-radius storm cloud)', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'A storm cloud appears in the shape of a cylinder that is 10 feet tall with a 60-foot radius. When you cast the spell, choose a point you can see within range. A bolt of lightning flashes down dealing 3d10 lightning damage on a failed Dexterity save (half on success).\n\nOn each of your turns, you can use your action to call down another bolt of lightning. If you are outdoors in stormy conditions, the damage increases by 1d10.', higherLevelsMarkdown: 'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d10 for each slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'Creates a 60-foot storm cloud. Call down a bolt of lightning as an Action on your turn dealing 3d10 lightning damage (4d10 if in stormy conditions) on Dexterity save.', tags: [
      'lightning',
      'storm',
      'aoe',
      'concentration',
      'druid',
      'conjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (60-foot-radius storm cloud)',
      components: 'V, S',
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.druid],
      rollFormula: '3d10',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 10, dicePerSlotLevel: 1),
      damageOrHealType: 'Lightning',
      savingThrow: 'Dexterity',
      description: [
        'A storm cloud appears in the shape of a cylinder that is 10 feet tall with a 60-foot radius. When you cast the spell, choose a point you can see within range. A bolt of lightning flashes down dealing 3d10 lightning damage on a failed Dexterity save (half on success).',
        'On each of your turns, you can use your action to call down another bolt of lightning. If you are outdoors in stormy conditions, the damage increases by 1d10.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d10 for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (60-foot-radius storm cloud)',
      components: 'V, S',
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [SpellClass.druid],
      rollFormula: '3d10',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 10, dicePerSlotLevel: 1),
      damageOrHealType: 'Lightning',
      savingThrow: 'Dexterity',
      description: [
        'A storm cloud appears in the shape of a cylinder that is 10 feet tall with a 60-foot radius. When you cast the spell, choose a point you can see within range. A bolt of lightning flashes down dealing 3d10 lightning damage on a failed Dexterity save (half on success).',
        'On each of your turns, you can use your action to call down another bolt of lightning. If you are outdoors in stormy conditions, the damage increases by 1d10.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d10 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_fear', ruleset: RulesetVersion.v2024), name: 'Fear',
    level: 3, school: 'illusion', schoolEnum: SpellSchool.illusion,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: 'Self (30-foot cone)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a white feather or the heart of a hen'),
    descriptionMarkdown: 'You project a phantasmal image of a creature’s worst fears. Each creature in a 30-foot cone must succeed on a Wisdom saving throw or drop whatever it is holding and become frightened for the duration.\n\nWhile frightened by this spell, a creature must take the Dash action and move away from you by the safest available route on each of its turns, unless there is nowhere to move.',
    isChangedIn2024: false, diffSummary: 'Projects a phantasmal image in a 30-foot cone: creatures that fail a Wisdom save drop what they are holding and become frightened, taking the Dash action to flee each turn.', tags: [
      'fear',
      'frightened',
      'flee',
      'aoe',
      'concentration',
      'bard',
      'sorcerer',
      'warlock',
      'wizard',
      'illusion',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (30-foot cone)',
      components: 'V, S, M (a white feather or the heart of a hen)',
      materialDetails:
          SpellMaterialComponent(description: 'white feather or hen heart'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      savingThrow: 'Wisdom',
      description: [
        'You project a phantasmal image of a creature’s worst fears. Each creature in a 30-foot cone must succeed on a Wisdom saving throw or drop whatever it is holding and become frightened for the duration.',
        'While frightened by this spell, a creature must take the Dash action and move away from you by the safest available route on each of its turns, unless there is nowhere to move.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (30-foot cone)',
      components: 'V, S, M (a white feather or the heart of a hen)',
      materialDetails:
          SpellMaterialComponent(description: 'white feather or hen heart'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      savingThrow: 'Wisdom',
      description: [
        'You project a phantasmal image of a creature’s worst fears. Each creature in a 30-foot cone must succeed on a Wisdom saving throw or drop whatever it is holding and become frightened for the duration.',
        'While frightened by this spell, a creature must take the Dash action and move away from you by the safest available route on each of its turns, unless there is nowhere to move.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_gaseous_form', ruleset: RulesetVersion.v2024), name: 'Gaseous Form',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: true, rawText: 'Concentration, up to 1 hour'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a bit of gauze and a wisp of smoke'),
    descriptionMarkdown: 'You transform a willing creature you touch, along with everything it’s wearing and carrying, into a misty cloud for the duration. The target has a flying speed of 10 feet and can enter and occupy the space of another creature.\n\nThe target has resistance to nonmagical damage, advantage on Strength, Dexterity, and Constitution saving throws, and can pass through small holes and narrow cracks.',
    isChangedIn2024: false, diffSummary: 'Transforms a willing creature into a misty cloud: grants flying speed 10 ft, resistance to nonmagical damage, Advantage on STR/DEX/CON saves, and can pass through small holes/cracks.', tags: [
      'mist',
      'intangible',
      'flight',
      'resistance',
      'concentration',
      'sorcerer',
      'warlock',
      'wizard',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (a bit of gauze and a wisp of smoke)',
      materialDetails:
          SpellMaterialComponent(description: 'gauze and wisp of smoke'),
      duration: 'Concentration, up to 1 hour',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      description: [
        'You transform a willing creature you touch, along with everything it’s wearing and carrying, into a misty cloud for the duration. The target has a flying speed of 10 feet and can enter and occupy the space of another creature.',
        'The target has resistance to nonmagical damage, advantage on Strength, Dexterity, and Constitution saving throws, and can pass through small holes and narrow cracks.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (a bit of gauze and a wisp of smoke)',
      materialDetails:
          SpellMaterialComponent(description: 'gauze and wisp of smoke'),
      duration: 'Concentration, up to 1 hour',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      description: [
        'You transform a willing creature you touch, along with everything it’s wearing and carrying, into a misty cloud for the duration. The target has a flying speed of 10 feet and can enter and occupy the space of another creature.',
        'The target has resistance to nonmagical damage, advantage on Strength, Dexterity, and Constitution saving throws, and can pass through small holes and narrow cracks.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_tiny_hut', ruleset: RulesetVersion.v2024), name: 'Tiny Hut',
    level: 3, school: 'evocation', schoolEnum: SpellSchool.evocation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 28800, requiresConcentration: false, rawText: '8 hours'),
    range: 'Self (10-foot-radius hemisphere)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a small crystal bead'),
    descriptionMarkdown: 'A 10-foot-radius immobile dome of force springs into existence around and above you and remains stationary for the duration. The spell fails if you leave the area.\n\nNine creatures of Medium size or smaller can fit inside with you. Creatures and objects within the dome when you cast this spell can pass through it freely. All other creatures and objects are barred from passing through it. The atmosphere inside is comfortable and dry, regardless of the weather outside.',
    isChangedIn2024: false, diffSummary: 'A 10-foot-radius immobile dome of force springs into existence around up to nine creatures for 8 hours, maintaining comfortable temperature and barring entry from outside.', tags: [
      'shelter',
      'safe-rest',
      'dome',
      'ritual',
      'bard',
      'wizard',
      'evocation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 minute',
      range: 'Self (10-foot-radius hemisphere)',
      components: 'V, S, M (a small crystal bead)',
      materialDetails:
          SpellMaterialComponent(description: 'a small crystal bead'),
      duration: '8 hours',
      ritual: true,
      classes: [SpellClass.bard, SpellClass.wizard],
      description: [
        'A 10-foot-radius immobile dome of force springs into existence around and above you and remains stationary for the duration. The spell fails if you leave the area.',
        'Nine creatures of Medium size or smaller can fit inside with you. Creatures and objects within the dome when you cast this spell can pass through it freely. All other creatures and objects are barred from passing through it. The atmosphere inside is comfortable and dry, regardless of the weather outside.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 minute',
      range: 'Self (10-foot-radius hemisphere)',
      components: 'V, S, M (a small crystal bead)',
      materialDetails:
          SpellMaterialComponent(description: 'a small crystal bead'),
      duration: '8 hours',
      ritual: true,
      classes: [SpellClass.bard, SpellClass.wizard],
      description: [
        'A 10-foot-radius immobile dome of force springs into existence around and above you and remains stationary for the duration. The spell fails if you leave the area.',
        'Nine creatures of Medium size or smaller can fit inside with you. Creatures and objects within the dome when you cast this spell can pass through it freely. All other creatures and objects are barred from passing through it. The atmosphere inside is comfortable and dry, regardless of the weather outside.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_protection_from_energy', ruleset: RulesetVersion.v2024), name: 'Protection from Energy',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: true, rawText: 'Concentration, up to 1 hour'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'For the duration, the willing creature you touch has resistance to one damage type of your choice: acid, cold, fire, lightning, or thunder.',
    isChangedIn2024: false, diffSummary: 'Touch a willing creature to grant it Resistance to one chosen damage type (Acid, Cold, Fire, Lightning, or Thunder) for 1 hour.', tags: [
      'resistance',
      'elemental-defense',
      'concentration',
      'cleric',
      'druid',
      'ranger',
      'sorcerer',
      'wizard',
      'abjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: 'Concentration, up to 1 hour',
      concentration: true,
      classes: [
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.ranger,
        SpellClass.sorcerer,
        SpellClass.wizard
      ],
      description: [
        'For the duration, the willing creature you touch has resistance to one damage type of your choice: acid, cold, fire, lightning, or thunder.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: 'Concentration, up to 1 hour',
      concentration: true,
      classes: [
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.ranger,
        SpellClass.sorcerer,
        SpellClass.wizard
      ],
      description: [
        'For the duration, the willing creature you touch has resistance to one damage type of your choice: acid, cold, fire, lightning, or thunder.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_stinking_cloud', ruleset: RulesetVersion.v2024), name: 'Stinking Cloud',
    level: 3, school: 'conjuration', schoolEnum: SpellSchool.conjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '90 feet (20-foot-radius sphere)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a rotten egg or several skunk cabbage leaves'),
    descriptionMarkdown: 'You create a 20-foot-radius sphere of yellow, nauseating gas centered on a point within range. The cloud spreads around corners, and its area is heavily obscured. The cloud lingers in the air for the duration.\n\nEach creature that is completely within the cloud at the start of its turn must make a Constitution saving throw against poison. On a failed save, the creature spends its action that turn retching and reeling.',
    isChangedIn2024: false, diffSummary: 'Creates a 20-foot-radius sphere of yellow, nauseating gas. Creatures entering or starting turn in cloud must succeed on Constitution save or spend their action retching and reeling.', tags: [
      'nausea',
      'incapacitated',
      'aoe',
      'concentration',
      'bard',
      'sorcerer',
      'wizard',
      'conjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '90 feet (20-foot-radius sphere)',
      components: 'V, S, M (a rotten egg or several skunk cabbage leaves)',
      materialDetails:
          SpellMaterialComponent(description: 'rotten egg or skunk cabbage'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.bard, SpellClass.sorcerer, SpellClass.wizard],
      savingThrow: 'Constitution',
      description: [
        'You create a 20-foot-radius sphere of yellow, nauseating gas centered on a point within range. The cloud spreads around corners, and its area is heavily obscured. The cloud lingers in the air for the duration.',
        'Each creature that is completely within the cloud at the start of its turn must make a Constitution saving throw against poison. On a failed save, the creature spends its action that turn retching and reeling.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '90 feet (20-foot-radius sphere)',
      components: 'V, S, M (a rotten egg or several skunk cabbage leaves)',
      materialDetails:
          SpellMaterialComponent(description: 'rotten egg or skunk cabbage'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.bard, SpellClass.sorcerer, SpellClass.wizard],
      savingThrow: 'Constitution',
      description: [
        'You create a 20-foot-radius sphere of yellow, nauseating gas centered on a point within range. The cloud spreads around corners, and its area is heavily obscured. The cloud lingers in the air for the duration.',
        'Each creature that is completely within the cloud at the start of its turn must make a Constitution saving throw against poison. On a failed save, the creature spends its action that turn retching and reeling.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_vampiric_touch', ruleset: RulesetVersion.v2024), name: 'Vampiric Touch',
    level: 3, school: 'necromancy', schoolEnum: SpellSchool.necromancy,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: 'Self', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'The touch of your shadow-wreathed hand can siphon life force from others to heal your wounds. Make a melee spell attack against a creature within your reach.\n\nOn a hit, the target takes 3d6 necrotic damage, and you regain hit points equal to half the amount of necrotic damage dealt. Until the spell ends, you can make the attack again on each of your turns as an action.', higherLevelsMarkdown: 'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d6 for each slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'Melee spell attack dealing 3d6 necrotic damage; you regain Hit Points equal to half the necrotic damage dealt.', tags: [
      'lifesteal',
      'necrotic',
      'melee-spell',
      'concentration',
      'sorcerer',
      'warlock',
      'wizard',
      'necromancy',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self',
      components: 'V, S',
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      rollFormula: '3d6',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 6, dicePerSlotLevel: 1),
      damageOrHealType: 'Necrotic (heals half damage)',
      description: [
        'The touch of your shadow-wreathed hand can siphon life force from others to heal your wounds. Make a melee spell attack against a creature within your reach.',
        'On a hit, the target takes 3d6 necrotic damage, and you regain hit points equal to half the amount of necrotic damage dealt. Until the spell ends, you can make the attack again on each of your turns as an action.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d6 for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self',
      components: 'V, S',
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.sorcerer, SpellClass.warlock, SpellClass.wizard],
      rollFormula: '3d6',
      scalingFormula: SpellScalingFormula(
          baseDiceCount: 3, diceSides: 6, dicePerSlotLevel: 1),
      damageOrHealType: 'Necrotic (heals half damage)',
      description: [
        'The touch of your shadow-wreathed hand can siphon life force from others to heal your wounds. Make a melee spell attack against a creature within your reach.',
        'On a hit, the target takes 3d6 necrotic damage, and you regain hit points equal to half the amount of necrotic damage dealt. Until the spell ends, you can make the attack again on each of your turns as an action.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the damage increases by 1d6 for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_water_breathing', ruleset: RulesetVersion.v2024), name: 'Water Breathing',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 86400, requiresConcentration: false, rawText: '24 hours'),
    range: '30 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a short reed or piece of straw'),
    descriptionMarkdown: 'This spell grants up to ten willing creatures you can see within range the ability to breathe underwater until the spell ends. Affected creatures also retain their normal mode of respiration.',
    isChangedIn2024: false, diffSummary: 'Grants up to ten willing creatures the ability to breathe underwater for 24 hours. Non-concentration ritual.', tags: [
      'aquatic',
      'utility',
      'ritual',
      'druid',
      'ranger',
      'sorcerer',
      'wizard',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S, M (a short reed or piece of straw)',
      materialDetails:
          SpellMaterialComponent(description: 'reed or piece of straw'),
      duration: '24 hours',
      ritual: true,
      classes: [
        SpellClass.druid,
        SpellClass.ranger,
        SpellClass.sorcerer,
        SpellClass.wizard
      ],
      description: [
        'This spell grants up to ten willing creatures you can see within range the ability to breathe underwater until the spell ends. Affected creatures also retain their normal mode of respiration.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S, M (a short reed or piece of straw)',
      materialDetails:
          SpellMaterialComponent(description: 'reed or piece of straw'),
      duration: '24 hours',
      ritual: true,
      classes: [
        SpellClass.druid,
        SpellClass.ranger,
        SpellClass.sorcerer,
        SpellClass.wizard
      ],
      description: [
        'This spell grants up to ten willing creatures you can see within range the ability to breathe underwater until the spell ends. Affected creatures also retain their normal mode of respiration.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_clairvoyance', ruleset: RulesetVersion.v2024), name: 'Clairvoyance',
    level: 3, school: 'divination', schoolEnum: SpellSchool.divination,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: true, rawText: 'Concentration, up to 10 minutes'),
    range: '1 mile', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a focus worth at least 100 gp, either a jeweled horn for hearing or a glass eye for seeing'),
    descriptionMarkdown: 'You create an invisible sensor within range in a location familiar to you. The sensor remains in place for the duration, and it can’t be attacked or otherwise interacted with.\n\nWhen you cast the spell, you choose seeing or hearing. You can use the chosen sense through the sensor as if you were in its space. As your action, you can switch between seeing and hearing.',
    isChangedIn2024: false, diffSummary: 'Creates an invisible magical sensor at a familiar location within 1 mile: choose to see through it or hear through it for 10 minutes as if you were in its space.', tags: [
      'scrying',
      'sensor',
      'espionage',
      'concentration',
      'bard',
      'cleric',
      'sorcerer',
      'wizard',
      'divination',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '10 minutes',
      range: '1 mile',
      components:
          'V, S, M (a focus worth at least 100 gp, either a jeweled horn for hearing or a glass eye for seeing)',
      materialDetails: SpellMaterialComponent(
        description: 'jeweled horn or glass eye worth 100 gp',
        hasCost: true,
        costInGp: 100,
        isConsumed: false,
      ),
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.sorcerer,
        SpellClass.wizard
      ],
      description: [
        'You create an invisible sensor within range in a location familiar to you. The sensor remains in place for the duration, and it can’t be attacked or otherwise interacted with.',
        'When you cast the spell, you choose seeing or hearing. You can use the chosen sense through the sensor as if you were in its space. As your action, you can switch between seeing and hearing.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '10 minutes',
      range: '1 mile',
      components:
          'V, S, M (a focus worth at least 100 gp, either a jeweled horn for hearing or a glass eye for seeing)',
      materialDetails: SpellMaterialComponent(
        description: 'jeweled horn or glass eye worth 100 gp',
        hasCost: true,
        costInGp: 100,
        isConsumed: false,
      ),
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.sorcerer,
        SpellClass.wizard
      ],
      description: [
        'You create an invisible sensor within range in a location familiar to you. The sensor remains in place for the duration, and it can’t be attacked or otherwise interacted with.',
        'When you cast the spell, you choose seeing or hearing. You can use the chosen sense through the sensor as if you were in its space. As your action, you can switch between seeing and hearing.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_magic_circle', ruleset: RulesetVersion.v2024), name: 'Magic Circle',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: false, rawText: '1 hour'),
    range: '10 feet (10-foot-radius cylinder)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'holy water or powdered silver and iron worth at least 100 gp, which the spell consumes'),
    descriptionMarkdown: 'You create a 10-foot-radius, 20-foot-tall cylinder of magical energy on the ground. Choose one or more of the following types of creatures: celestials, elementals, fey, fiends, or undead.\n\nThe creature can’t willingly enter or leave the cylinder by nonmagical means, has disadvantage on attack rolls against targets inside/outside, and cannot charm, frighten, or possess targets across the boundary.', higherLevelsMarkdown: 'When you cast this spell using a spell slot of 4th level or higher, the duration increases by 1 hour for each slot level above 3rd.',
    isChangedIn2024: false, diffSummary: 'Creates a 10-foot-radius cylinder of magical energy: traps or excludes celestials, elementals, fey, fiends, or undead (disadvantage on attacks, cannot charm/frighten/possess, cannot cross boundary) for 1 hour.', tags: [
      'trap',
      'ward',
      'celestial-fiend-containment',
      'costly-component',
      'cleric',
      'paladin',
      'warlock',
      'wizard',
      'abjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 minute',
      range: '10 feet (10-foot-radius cylinder)',
      components:
          'V, S, M (holy water or powdered silver and iron worth at least 100 gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'silver and iron powder worth 100 gp',
        hasCost: true,
        costInGp: 100,
        isConsumed: true,
      ),
      duration: '1 hour',
      classes: [
        SpellClass.cleric,
        SpellClass.paladin,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'You create a 10-foot-radius, 20-foot-tall cylinder of magical energy on the ground. Choose one or more of the following types of creatures: celestials, elementals, fey, fiends, or undead.',
        'The creature can’t willingly enter or leave the cylinder by nonmagical means, has disadvantage on attack rolls against targets inside/outside, and cannot charm, frighten, or possess targets across the boundary.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the duration increases by 1 hour for each slot level above 3rd.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 minute',
      range: '10 feet (10-foot-radius cylinder)',
      components:
          'V, S, M (holy water or powdered silver and iron worth at least 100 gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'silver and iron powder worth 100 gp',
        hasCost: true,
        costInGp: 100,
        isConsumed: true,
      ),
      duration: '1 hour',
      classes: [
        SpellClass.cleric,
        SpellClass.paladin,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'You create a 10-foot-radius, 20-foot-tall cylinder of magical energy on the ground. Choose one or more of the following types of creatures: celestials, elementals, fey, fiends, or undead.',
        'The creature can’t willingly enter or leave the cylinder by nonmagical means, has disadvantage on attack rolls against targets inside/outside, and cannot charm, frighten, or possess targets across the boundary.',
      ],
      higherLevels:
          'When you cast this spell using a spell slot of 4th level or higher, the duration increases by 1 hour for each slot level above 3rd.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_major_image', ruleset: RulesetVersion.v2024), name: 'Major Image',
    level: 3, school: 'illusion', schoolEnum: SpellSchool.illusion,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: true, rawText: 'Concentration, up to 10 minutes'),
    range: '120 feet (20-foot cube)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a bit of fleece'),
    descriptionMarkdown: 'You create the image of an object, a creature, or some other visible phenomenon that is no larger than a 20-foot cube. The image seems completely real, including sounds, smells, and temperature appropriate to the thing depicted.\n\nAs an action, you can cause the image to move to any other spot within range. Physical interaction with the image reveals it to be an illusion. A creature can examine the image by making an Investigation check against your spell save DC.', higherLevelsMarkdown: 'When cast with a 6th level or higher slot, the spell lasts until dispelled without requiring concentration.',
    isChangedIn2024: false, diffSummary: 'Creates an image of an object, creature, or phenomenon in a 20-foot cube complete with visual, sound, smell, and temperature cues. Concentration up to 10 minutes (permanent non-concentration with 6th+ slot).', tags: [
      'illusion',
      'sensory',
      'versatile',
      'concentration',
      'bard',
      'sorcerer',
      'warlock',
      'wizard',
      'illusion',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (20-foot cube)',
      components: 'V, S, M (a bit of fleece)',
      materialDetails: SpellMaterialComponent(description: 'a bit of fleece'),
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'You create the image of an object, a creature, or some other visible phenomenon that is no larger than a 20-foot cube. The image seems completely real, including sounds, smells, and temperature appropriate to the thing depicted.',
        'As an action, you can cause the image to move to any other spot within range. Physical interaction with the image reveals it to be an illusion. A creature can examine the image by making an Investigation check against your spell save DC.',
      ],
      higherLevels:
          'When cast with a 6th level or higher slot, the spell lasts until dispelled without requiring concentration.',
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (20-foot cube)',
      components: 'V, S, M (a bit of fleece)',
      materialDetails: SpellMaterialComponent(description: 'a bit of fleece'),
      duration: 'Concentration, up to 10 minutes',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'You create the image of an object, a creature, or some other visible phenomenon that is no larger than a 20-foot cube. The image seems completely real, including sounds, smells, and temperature appropriate to the thing depicted.',
        'As an action, you can cause the image to move to any other spot within range. Physical interaction with the image reveals it to be an illusion. A creature can examine the image by making an Investigation check against your spell save DC.',
      ],
      higherLevels:
          'When cast with a 6th level or higher slot, the spell lasts until dispelled without requiring concentration.',
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_plant_growth', ruleset: RulesetVersion.v2024), name: 'Plant Growth',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: '150 feet (100-foot radius)', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'This spell channels vitality into plants within a specific area.\n\n1 Action: All normal plants in a 100-foot radius become thick and overgrown. A creature moving through the area must spend 4 feet of movement for every 1 foot it moves.\n\n8 Hours: You enrich the land. All plants in a half-mile radius centered on a point within range become enriched for 1 year, yielding twice the normal amount of food when harvested.',
    isChangedIn2024: false, diffSummary: 'Instantly overgrows plants in a 100-foot radius causing movement to cost 4 feet per 1 foot moved, or enriches land over 8 hours to double crop yields for 1 year.', tags: [
      'plants',
      'difficult-terrain',
      'crop-yield',
      'bard',
      'druid',
      'ranger',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action or 8 hours',
      range: '150 feet (100-foot radius)',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [SpellClass.bard, SpellClass.druid, SpellClass.ranger],
      description: [
        'This spell channels vitality into plants within a specific area.',
        '1 Action: All normal plants in a 100-foot radius become thick and overgrown. A creature moving through the area must spend 4 feet of movement for every 1 foot it moves.',
        '8 Hours: You enrich the land. All plants in a half-mile radius centered on a point within range become enriched for 1 year, yielding twice the normal amount of food when harvested.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action or 8 hours',
      range: '150 feet (100-foot radius)',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [SpellClass.bard, SpellClass.druid, SpellClass.ranger],
      description: [
        'This spell channels vitality into plants within a specific area.',
        '1 Action: All normal plants in a 100-foot radius become thick and overgrown. A creature moving through the area must spend 4 feet of movement for every 1 foot it moves.',
        '8 Hours: You enrich the land. All plants in a half-mile radius centered on a point within range become enriched for 1 year, yielding twice the normal amount of food when harvested.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_sleet_storm', ruleset: RulesetVersion.v2024), name: 'Sleet Storm',
    level: 3, school: 'conjuration', schoolEnum: SpellSchool.conjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '150 feet (40-foot-radius cylinder)', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a pinch of dust and a few drops of water'),
    descriptionMarkdown: 'Until the spell ends, freezing rain and sleet fall in a 40-foot-radius, 20-foot-tall cylinder centered on a point within range. The area is heavily obscured, and exposed flames in the area are doused.\n\nThe ground in the area is covered with slick ice, making it difficult terrain. When a creature enters the area or starts its turn there, it must make a Dexterity saving throw or fall prone.\n\nIf a creature is concentrating in the area, the creature must make a successful Constitution saving throw against your spell save DC or lose concentration.',
    isChangedIn2024: false, diffSummary: 'Freezing rain and sleet fall in a 40-foot-radius cylinder: heavily obscures area, douses open flames, turns ground to slick ice (Dexterity save or fall prone), and forces Concentration saves vs spell save DC.', tags: [
      'storm',
      'ice',
      'concentration-breaker',
      'prone',
      'concentration',
      'druid',
      'sorcerer',
      'wizard',
      'conjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '150 feet (40-foot-radius cylinder)',
      components: 'V, S, M (a pinch of dust and a few drops of water)',
      materialDetails:
          SpellMaterialComponent(description: 'dust and water drops'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.druid, SpellClass.sorcerer, SpellClass.wizard],
      savingThrow: 'Dexterity',
      description: [
        'Until the spell ends, freezing rain and sleet fall in a 40-foot-radius, 20-foot-tall cylinder centered on a point within range. The area is heavily obscured, and exposed flames in the area are doused.',
        'The ground in the area is covered with slick ice, making it difficult terrain. When a creature enters the area or starts its turn there, it must make a Dexterity saving throw or fall prone.',
        'If a creature is concentrating in the area, the creature must make a successful Constitution saving throw against your spell save DC or lose concentration.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '150 feet (40-foot-radius cylinder)',
      components: 'V, S, M (a pinch of dust and a few drops of water)',
      materialDetails:
          SpellMaterialComponent(description: 'dust and water drops'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.druid, SpellClass.sorcerer, SpellClass.wizard],
      savingThrow: 'Dexterity',
      description: [
        'Until the spell ends, freezing rain and sleet fall in a 40-foot-radius, 20-foot-tall cylinder centered on a point within range. The area is heavily obscured, and exposed flames in the area are doused.',
        'The ground in the area is covered with slick ice, making it difficult terrain. When a creature enters the area or starts its turn there, it must make a Dexterity saving throw or fall prone.',
        'If a creature is concentrating in the area, the creature must make a successful Constitution saving throw against your spell save DC or lose concentration.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_tongues', ruleset: RulesetVersion.v2024), name: 'Tongues',
    level: 3, school: 'divination', schoolEnum: SpellSchool.divination,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: false, rawText: '1 hour'),
    range: 'Touch', components: SpellComponents(v: true, s: false, m: true, materialDescription: 'a small clay model of a ziggurat'),
    descriptionMarkdown: 'This spell grants the creature you touch the ability to understand any spoken language it hears. Moreover, when the target speaks, any creature that knows at least one language and can hear the target understands what it says.',
    isChangedIn2024: false, diffSummary: 'Touch a creature to grant it the ability to understand any spoken language it hears, and any creature that knows at least one language can understand what it says for 1 hour.', tags: [
      'language',
      'communication',
      'universal-translator',
      'bard',
      'cleric',
      'sorcerer',
      'warlock',
      'wizard',
      'divination',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, M (a small clay model of a ziggurat)',
      materialDetails:
          SpellMaterialComponent(description: 'clay model of a ziggurat'),
      duration: '1 hour',
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'This spell grants the creature you touch the ability to understand any spoken language it hears. Moreover, when the target speaks, any creature that knows at least one language and can hear the target understands what it says.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, M (a small clay model of a ziggurat)',
      materialDetails:
          SpellMaterialComponent(description: 'clay model of a ziggurat'),
      duration: '1 hour',
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      description: [
        'This spell grants the creature you touch the ability to understand any spoken language it hears. Moreover, when the target speaks, any creature that knows at least one language and can hear the target understands what it says.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_wind_wall', ruleset: RulesetVersion.v2024), name: 'Wind Wall',
    level: 3, school: 'evocation', schoolEnum: SpellSchool.evocation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '120 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a tiny fan and a feather of exotic origin'),
    descriptionMarkdown: 'A wall of strong wind rises from the ground at a point you choose within range (up to 50 feet long, 15 feet high, and 1 foot thick). When the wall appears, each creature in its area must make a Strength saving throw, taking 3d8 bludgeoning damage on a failed save (half on success).\n\nThe strong wind keeps fog, smoke, and other gases at bay. Small or smaller flying creatures or objects can’t pass through the wall. Arrows, bolts, and other ordinary projectiles launched at targets behind the wall are deflected upward and automatically miss.',
    isChangedIn2024: false, diffSummary: 'Creates a 50-foot-long, 15-foot-high wall of strong wind dealing 3d8 bludgeoning damage on Strength save, deflecting ordinary ranged projectiles upward, and keeping fog/gas away.', tags: [
      'wall',
      'wind',
      'projectile-shield',
      'bludgeoning',
      'concentration',
      'druid',
      'ranger',
      'evocation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet',
      components: 'V, S, M (a tiny fan and a feather of exotic origin)',
      materialDetails:
          SpellMaterialComponent(description: 'tiny fan and exotic feather'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.druid, SpellClass.ranger],
      rollFormula: '3d8',
      damageOrHealType: 'Bludgeoning',
      savingThrow: 'Strength',
      description: [
        'A wall of strong wind rises from the ground at a point you choose within range (up to 50 feet long, 15 feet high, and 1 foot thick). When the wall appears, each creature in its area must make a Strength saving throw, taking 3d8 bludgeoning damage on a failed save (half on success).',
        'The strong wind keeps fog, smoke, and other gases at bay. Small or smaller flying creatures or objects can’t pass through the wall. Arrows, bolts, and other ordinary projectiles launched at targets behind the wall are deflected upward and automatically miss.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet',
      components: 'V, S, M (a tiny fan and a feather of exotic origin)',
      materialDetails:
          SpellMaterialComponent(description: 'tiny fan and exotic feather'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [SpellClass.druid, SpellClass.ranger],
      rollFormula: '3d8',
      damageOrHealType: 'Bludgeoning',
      savingThrow: 'Strength',
      description: [
        'A wall of strong wind rises from the ground at a point you choose within range (up to 50 feet long, 15 feet high, and 1 foot thick). When the wall appears, each creature in its area must make a Strength saving throw, taking 3d8 bludgeoning damage on a failed save (half on success).',
        'The strong wind keeps fog, smoke, and other gases at bay. Small or smaller flying creatures or objects can’t pass through the wall. Arrows, bolts, and other ordinary projectiles launched at targets behind the wall are deflected upward and automatically miss.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_create_food_and_water', ruleset: RulesetVersion.v2024), name: 'Create Food and Water',
    level: 3, school: 'conjuration', schoolEnum: SpellSchool.conjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.instantaneous, durationSeconds: 0, requiresConcentration: false, rawText: 'Instantaneous'),
    range: '30 feet', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'You create 45 pounds of food and 30 gallons of water on the ground or in containers within range, enough to sustain up to fifteen humanoids or five steeds for 24 hours. The food is bland but nourishing, and spoils if uneaten after 24 hours. The water is clean and doesn’t go bad.',
    isChangedIn2024: false, diffSummary: 'Creates 45 pounds of bland food and 30 gallons of clean water on the ground or in containers, enough to sustain up to 15 humanoids or 5 steeds for 24 hours.', tags: [
      'survival',
      'food',
      'water',
      'cleric',
      'paladin',
      'conjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [SpellClass.cleric, SpellClass.paladin],
      description: [
        'You create 45 pounds of food and 30 gallons of water on the ground or in containers within range, enough to sustain up to fifteen humanoids or five steeds for 24 hours. The food is bland but nourishing, and spoils if uneaten after 24 hours. The water is clean and doesn’t go bad.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S',
      duration: 'Instantaneous',
      classes: [SpellClass.cleric, SpellClass.paladin],
      description: [
        'You create 45 pounds of food and 30 gallons of water on the ground or in containers within range, enough to sustain up to fifteen humanoids or five steeds for 24 hours. The food is bland but nourishing, and spoils if uneaten after 24 hours. The water is clean and doesn’t go bad.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_feign_death', ruleset: RulesetVersion.v2024), name: 'Feign Death',
    level: 3, school: 'necromancy', schoolEnum: SpellSchool.necromancy,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: false, rawText: '1 hour'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a pinch of graveyard dirt'),
    descriptionMarkdown: 'You touch a willing creature and put it into a cataleptic state that is indistinguishable from death.\n\nFor the spell’s duration, or until you use an action to touch the target and dismiss the spell, the target appears dead to all outward inspection and to spells used to determine the target’s status. The target is blinded and incapacitated, and its speed drops to 0. The target has resistance to all damage except psychic damage.',
    isChangedIn2024: false, diffSummary: 'Touch a willing creature to put it into a cataleptic state indistinguishable from death for 1 hour: blinded, incapacitated, speed 0, resistance to all damage except psychic, and immune to poison/disease. Ritual spell.', tags: [
      'fake-death',
      'stealth',
      'resistance',
      'ritual',
      'bard',
      'cleric',
      'druid',
      'wizard',
      'necromancy',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (a pinch of graveyard dirt)',
      materialDetails:
          SpellMaterialComponent(description: 'a pinch of graveyard dirt'),
      duration: '1 hour',
      ritual: true,
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.wizard
      ],
      description: [
        'You touch a willing creature and put it into a cataleptic state that is indistinguishable from death.',
        'For the spell’s duration, or until you use an action to touch the target and dismiss the spell, the target appears dead to all outward inspection and to spells used to determine the target’s status. The target is blinded and incapacitated, and its speed drops to 0. The target has resistance to all damage except psychic damage.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S, M (a pinch of graveyard dirt)',
      materialDetails:
          SpellMaterialComponent(description: 'a pinch of graveyard dirt'),
      duration: '1 hour',
      ritual: true,
      classes: [
        SpellClass.bard,
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.wizard
      ],
      description: [
        'You touch a willing creature and put it into a cataleptic state that is indistinguishable from death.',
        'For the spell’s duration, or until you use an action to touch the target and dismiss the spell, the target appears dead to all outward inspection and to spells used to determine the target’s status. The target is blinded and incapacitated, and its speed drops to 0. The target has resistance to all damage except psychic damage.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_meld_into_stone', ruleset: RulesetVersion.v2024), name: 'Meld into Stone',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 28800, requiresConcentration: false, rawText: '8 hours'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'You step into a stone object or surface large enough to fully contain your body, melding yourself and all the equipment you carry with the stone for the duration. Using your movement, you step into the stone at a point you can touch.\n\nWhile merged with the stone, you can’t see what occurs outside it, and any Wisdom (Perception) checks you make to hear sounds outside the stone are made with disadvantage. You remain aware of the passage of time.',
    isChangedIn2024: false, diffSummary: 'Step into a stone object or surface large enough to contain your body for 8 hours. You cannot see what occurs outside, but can hear surface sounds. Ritual spell.', tags: [
      'hide',
      'stone-meld',
      'safe-rest',
      'ritual',
      'cleric',
      'druid',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: '8 hours',
      ritual: true,
      classes: [SpellClass.cleric, SpellClass.druid],
      description: [
        'You step into a stone object or surface large enough to fully contain your body, melding yourself and all the equipment you carry with the stone for the duration. Using your movement, you step into the stone at a point you can touch.',
        'While merged with the stone, you can’t see what occurs outside it, and any Wisdom (Perception) checks you make to hear sounds outside the stone are made with disadvantage. You remain aware of the passage of time.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components: 'V, S',
      duration: '8 hours',
      ritual: true,
      classes: [SpellClass.cleric, SpellClass.druid],
      description: [
        'You step into a stone object or surface large enough to fully contain your body, melding yourself and all the equipment you carry with the stone for the duration. Using your movement, you step into the stone at a point you can touch.',
        'While merged with the stone, you can’t see what occurs outside it, and any Wisdom (Perception) checks you make to hear sounds outside the stone are made with disadvantage. You remain aware of the passage of time.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_water_walk', ruleset: RulesetVersion.v2024), name: 'Water Walk',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: false, rawText: '1 hour'),
    range: '30 feet', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a piece of cork'),
    descriptionMarkdown: 'This spell grants the ability to move across any liquid surface—such as water, acid, mud, snow, quicksand, or lava—as if it were harmless solid ground (creatures crossing molten lava can still take damage from the heat).\n\nUp to ten willing creatures you can see within range gain this ability for the duration. If you target a creature submerged in a liquid, the spell carries the target to the surface at a rate of 60 feet per round.',
    isChangedIn2024: false, diffSummary: 'Grants up to ten willing creatures the ability to move across any liquid surface (water, acid, mud, snow, or lava) as if it were harmless solid ground for 1 hour. Non-concentration ritual.', tags: [
      'liquid-walking',
      'lava-crossing',
      'utility',
      'ritual',
      'cleric',
      'druid',
      'ranger',
      'sorcerer',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S, M (a piece of cork)',
      materialDetails: SpellMaterialComponent(description: 'a piece of cork'),
      duration: '1 hour',
      ritual: true,
      classes: [
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.ranger,
        SpellClass.sorcerer
      ],
      description: [
        'This spell grants the ability to move across any liquid surface—such as water, acid, mud, snow, quicksand, or lava—as if it were harmless solid ground (creatures crossing molten lava can still take damage from the heat).',
        'Up to ten willing creatures you can see within range gain this ability for the duration. If you target a creature submerged in a liquid, the spell carries the target to the surface at a rate of 60 feet per round.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '30 feet',
      components: 'V, S, M (a piece of cork)',
      materialDetails: SpellMaterialComponent(description: 'a piece of cork'),
      duration: '1 hour',
      ritual: true,
      classes: [
        SpellClass.cleric,
        SpellClass.druid,
        SpellClass.ranger,
        SpellClass.sorcerer
      ],
      description: [
        'This spell grants the ability to move across any liquid surface—such as water, acid, mud, snow, quicksand, or lava—as if it were harmless solid ground (creatures crossing molten lava can still take damage from the heat).',
        'Up to ten willing creatures you can see within range gain this ability for the duration. If you target a creature submerged in a liquid, the spell carries the target to the surface at a rate of 60 feet per round.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_hypnotic_pattern', ruleset: RulesetVersion.v2024), name: 'Hypnotic Pattern',
    level: 3, school: 'illusion', schoolEnum: SpellSchool.illusion,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 60, requiresConcentration: true, rawText: 'Concentration, up to 1 minute'),
    range: '120 feet (30-foot cube)', components: SpellComponents(v: false, s: true, m: true, materialDescription: 'a glowing stick of incense or a crystal vial filled with phosphorescent material'),
    descriptionMarkdown: 'You create a twisting pattern of colors that weaves through the air inside a 30-foot cube within range. The pattern appears for a moment and vanishes.\n\nEach creature in the area who sees the pattern must make a Wisdom saving throw. On a failed save, the creature becomes charmed for the duration. While charmed by this spell, the creature is incapacitated and has a speed of 0.\n\nThe spell ends for an affected creature if it takes any damage or if someone else uses an action to shake the creature out of its stupor.',
    isChangedIn2024: false, diffSummary: 'Creates a twisting pattern of colors in a 30-foot cube: creatures that see the pattern make a Wisdom save or become charmed, incapacitated, and have speed 0 for up to 1 minute.', tags: [
      'crowd-control',
      'charm',
      'incapacitate',
      'concentration',
      'bard',
      'sorcerer',
      'warlock',
      'wizard',
      'illusion',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (30-foot cube)',
      components:
          'S, M (a glowing stick of incense or a crystal vial filled with phosphorescent material)',
      materialDetails: SpellMaterialComponent(
          description: 'incense stick or phosphorescent vial'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      savingThrow: 'Wisdom',
      description: [
        'You create a twisting pattern of colors that weaves through the air inside a 30-foot cube within range. The pattern appears for a moment and vanishes.',
        'Each creature in the area who sees the pattern must make a Wisdom saving throw. On a failed save, the creature becomes charmed for the duration. While charmed by this spell, the creature is incapacitated and has a speed of 0.',
        'The spell ends for an affected creature if it takes any damage or if someone else uses an action to shake the creature out of its stupor.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: '120 feet (30-foot cube)',
      components:
          'S, M (a glowing stick of incense or a crystal vial filled with phosphorescent material)',
      materialDetails: SpellMaterialComponent(
          description: 'incense stick or phosphorescent vial'),
      duration: 'Concentration, up to 1 minute',
      concentration: true,
      classes: [
        SpellClass.bard,
        SpellClass.sorcerer,
        SpellClass.warlock,
        SpellClass.wizard
      ],
      savingThrow: 'Wisdom',
      description: [
        'You create a twisting pattern of colors that weaves through the air inside a 30-foot cube within range. The pattern appears for a moment and vanishes.',
        'Each creature in the area who sees the pattern must make a Wisdom saving throw. On a failed save, the creature becomes charmed for the duration. While charmed by this spell, the creature is incapacitated and has a speed of 0.',
        'The spell ends for an affected creature if it takes any damage or if someone else uses an action to shake the creature out of its stupor.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_nondetection', ruleset: RulesetVersion.v2024), name: 'Nondetection',
    level: 3, school: 'abjuration', schoolEnum: SpellSchool.abjuration,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 28800, requiresConcentration: false, rawText: '8 hours'),
    range: 'Touch', components: SpellComponents(v: true, s: true, m: true, materialDescription: 'a pinch of diamond dust worth 25 gp, which the spell consumes'),
    descriptionMarkdown: 'For the duration, you hide a target that you touch from divination magic. The target can be a willing creature, a place, or an object no larger than 10 feet in any dimension.\n\nThe target can’t be targeted by any divination magic or perceived through magical scrying sensors.',
    isChangedIn2024: false, diffSummary: 'Hides a target creature, object, or 10-foot place from divination magic and scrying sensors for 8 hours. Costly component.', tags: [
      'anti-scrying',
      'stealth',
      'anti-divination',
      'costly-component',
      'bard',
      'ranger',
      'wizard',
      'abjuration',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components:
          'V, S, M (a pinch of diamond dust worth 25 gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'diamond dust worth 25 gp',
        hasCost: true,
        costInGp: 25,
        isConsumed: true,
      ),
      duration: '8 hours',
      classes: [SpellClass.bard, SpellClass.ranger, SpellClass.wizard],
      description: [
        'For the duration, you hide a target that you touch from divination magic. The target can be a willing creature, a place, or an object no larger than 10 feet in any dimension.',
        'The target can’t be targeted by any divination magic or perceived through magical scrying sensors.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Touch',
      components:
          'V, S, M (a pinch of diamond dust worth 25 gp, which the spell consumes)',
      materialDetails: SpellMaterialComponent(
        description: 'diamond dust worth 25 gp',
        hasCost: true,
        costInGp: 25,
        isConsumed: true,
      ),
      duration: '8 hours',
      classes: [SpellClass.bard, SpellClass.ranger, SpellClass.wizard],
      description: [
        'For the duration, you hide a target that you touch from divination magic. The target can be a willing creature, a place, or an object no larger than 10 feet in any dimension.',
        'The target can’t be targeted by any divination magic or perceived through magical scrying sensors.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_phantom_steed', ruleset: RulesetVersion.v2024), name: 'Phantom Steed',
    level: 3, school: 'illusion', schoolEnum: SpellSchool.illusion,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 3600, requiresConcentration: false, rawText: '1 hour'),
    range: '30 feet', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'A Large quasi-real, horse-like creature appears on the ground in an unoccupied space of your choice within range. You decide the creature’s appearance.\n\nThe steed has a speed of 100 feet and can travel 10 miles in an hour, or 13 miles at a fast pace. When the spell ends, the steed gradually fades, giving the rider 1 minute to dismount. The spell ends if the steed takes any damage.',
    isChangedIn2024: false, diffSummary: 'Conjures a Large quasi-real horse-like creature with speed 100 feet for 1 hour. Ritual spell.', tags: [
      'mount',
      'speed-100',
      'horse',
      'travel',
      'ritual',
      'wizard',
      'illusion',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 minute',
      range: '30 feet',
      components: 'V, S',
      duration: '1 hour',
      ritual: true,
      classes: [SpellClass.wizard],
      description: [
        'A Large quasi-real, horse-like creature appears on the ground in an unoccupied space of your choice within range. You decide the creature’s appearance.',
        'The steed has a speed of 100 feet and can travel 10 miles in an hour, or 13 miles at a fast pace. When the spell ends, the steed gradually fades, giving the rider 1 minute to dismount. The spell ends if the steed takes any damage.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 minute',
      range: '30 feet',
      components: 'V, S',
      duration: '1 hour',
      ritual: true,
      classes: [SpellClass.wizard],
      description: [
        'A Large quasi-real, horse-like creature appears on the ground in an unoccupied space of your choice within range. You decide the creature’s appearance.',
        'The steed has a speed of 100 feet and can travel 10 miles in an hour, or 13 miles at a fast pace. When the spell ends, the steed gradually fades, giving the rider 1 minute to dismount. The spell ends if the steed takes any damage.',
      ],
    ),
  ),
  Spell(
    id: EntityId(slug: 'spell_speak_with_plants', ruleset: RulesetVersion.v2024), name: 'Speak with Plants',
    level: 3, school: 'transmutation', schoolEnum: SpellSchool.transmutation,
    castingTime: CastingTime(cost: 1, actionType: ActionType.action), duration: SpellDuration(type: DurationType.timed, durationSeconds: 600, requiresConcentration: false, rawText: '10 minutes'),
    range: 'Self (30-foot radius)', components: SpellComponents(v: true, s: true, m: false),
    descriptionMarkdown: 'You imbue plants within 30 feet of you with limited sentience and animation, giving them the ability to communicate with you and follow your simple commands.\n\nYou can question plants about events in the spell’s area within the past day. You can also turn difficult terrain caused by plant growth into ordinary terrain, or turn normal terrain into difficult terrain.',
    isChangedIn2024: false, diffSummary: 'Imbue plants with limited sentience for 10 minutes: converse with them, turn difficult terrain normal, or turn normal terrain into difficult terrain.', tags: [
      'nature',
      'communication',
      'terrain-manipulation',
      'bard',
      'druid',
      'ranger',
      'transmutation',
      'level 3'
    ],
    rules2014: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (30-foot radius)',
      components: 'V, S',
      duration: '10 minutes',
      classes: [SpellClass.bard, SpellClass.druid, SpellClass.ranger],
      description: [
        'You imbue plants within 30 feet of you with limited sentience and animation, giving them the ability to communicate with you and follow your simple commands.',
        'You can question plants about events in the spell’s area within the past day. You can also turn difficult terrain caused by plant growth into ordinary terrain, or turn normal terrain into difficult terrain.',
      ],
    ),
    rules2024: SpellEditionDetails(
      castingTime: '1 Action',
      range: 'Self (30-foot radius)',
      components: 'V, S',
      duration: '10 minutes',
      classes: [SpellClass.bard, SpellClass.druid, SpellClass.ranger],
      description: [
        'You imbue plants within 30 feet of you with limited sentience and animation, giving them the ability to communicate with you and follow your simple commands.',
        'You can question plants about events in the spell’s area within the past day. You can also turn difficult terrain caused by plant growth into ordinary terrain, or turn normal terrain into difficult terrain.',
      ],
    ),
  ),
];
