import 'package:dangerously_nerdy_5e_toolkit/models/characters/srd_backgrounds_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/characters/srd_classes_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/characters/srd_equipment_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/characters/srd_feats_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/characters/srd_species_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/models/domain/action_economy_models.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/domain/character_models.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/domain/core_types.dart';
import 'package:dangerously_nerdy_5e_toolkit/models/spellbook_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/providers/character_sheet_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/services/rules/character_actions_resolver.dart';
import 'package:dangerously_nerdy_5e_toolkit/services/rules/character_factory.dart';
import 'package:dangerously_nerdy_5e_toolkit/services/rules/skill_trait_resolver.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import 'seeded_character_rules_input_generator.dart';

SeededCatalogMeta loadSeededCatalogMeta() {
  final classes = SrdClassesLibrary.baseClasses
      .map((c) => SeededClassMeta(
            slug: c.id.slug,
            name: c.name,
            hitDie: c.hitDie,
            subclasses: c.subclasses
                .map((s) => (slug: s.id.slug, name: s.name))
                .toList(),
          ))
      .toList();

  final sp2014 = [
    for (final r in SrdSpeciesLibrary.getSpeciesForRuleset(RulesetVersion.v2014))
      SeededSpeciesMeta(
        slug: r.id.slug,
        name: r.name,
        subraces: [
          for (final s in r.subraces) (slug: s.id.slug, name: s.name),
        ],
      ),
  ];
  final sp2024 = [
    for (final r in SrdSpeciesLibrary.getSpeciesForRuleset(RulesetVersion.v2024))
      SeededSpeciesMeta(
        slug: r.id.slug,
        name: r.name,
        subraces: [
          for (final s in r.subraces) (slug: s.id.slug, name: s.name),
        ],
      ),
  ];

  final bgs2014 = SrdBackgroundsLibrary.allBackgrounds
      .map((b) => (slug: b.id.slug, name: b.name))
      .toList();
  final bgs2024 = SrdBackgroundsLibrary.allBackgrounds
      .map((b) => (slug: b.id.slug, name: b.name))
      .toList();

  final featSlugs = SrdFeatsLibrary.allFeats.map((f) => f.id.slug).toList();
  final allSpells = SpellbookLibrary.allSpells;
  final cantrips =
      allSpells.where((s) => s.level == 0).map((s) => s.id.slug).toList();
  final leveled =
      allSpells.where((s) => s.level > 0).map((s) => s.id.slug).toList();

  final allItems = SrdEquipmentLibrary.allEquipmentItems;
  final weapons = allItems
      .where((i) => i.category == ItemCategory.weapon)
      .map((i) => i.id.slug)
      .toList();
  final magicItems = allItems
      .where((i) => i.category != ItemCategory.weapon && i.rarity != ItemRarity.common)
      .take(40)
      .map((i) => i.id.slug)
      .toList();

  final optsByClass = <String, List<String>>{};
  for (final opt in SrdFeatureOptions.allOptions) {
    optsByClass.putIfAbsent('all', () => []).add(opt.id);
  }

  return SeededCatalogMeta(
    classes: classes,
    species2014: sp2014,
    species2024: sp2024,
    backgrounds2014: bgs2014,
    backgrounds2024: bgs2024,
    featSlugs: featSlugs,
    cantripSlugs: cantrips,
    leveledSpellSlugs: leveled,
    weaponSlugs: weapons,
    magicItemSlugs: magicItems,
    featureOptionChoicesByClass: optsByClass,
  );
}

AbilityScores _toAbilityScores(List<int> v) => AbilityScores(
      strength: v[0],
      dexterity: v[1],
      constitution: v[2],
      intelligence: v[3],
      wisdom: v[4],
      charisma: v[5],
    );

SkillType _skillFromName(String name) =>
    SkillType.values.firstWhere((s) => s.name == name);

AbilityType _abilityFromName(String name) =>
    AbilityType.values.firstWhere((a) => a.name == name);

CharacterDraft toCharacterDraft(SeededDraftInput input) {
  final edition = input.edition == '2014'
      ? DmRulesEdition.v2014
      : DmRulesEdition.v2024;
  return CharacterDraft(
    characterName: input.characterName,
    rulesEdition: edition,
    speciesRef: EntityReference<DomainEntity>(
      refType: EntityType.species,
      slug: input.speciesSlug,
      displayName: input.speciesName,
      customProperties: input.speciesCustomProperties,
    ),
    subraceRef: input.subraceSlug != null
        ? EntityReference<DomainEntity>(
            refType: EntityType.species,
            slug: input.subraceSlug!,
            displayName: input.subraceName ?? input.subraceSlug!,
          )
        : null,
    backgroundRef: EntityReference<DomainEntity>(
      refType: EntityType.background,
      slug: input.backgroundSlug,
      displayName: input.backgroundName,
      grantedSkills: input.backgroundGrantedSkills
          .map(_skillFromName)
          .toList(),
      customProperties: input.backgroundCustomProperties,
    ),
    startingClassRef: EntityReference<DomainEntity>(
      refType: EntityType.classDefinition,
      slug: input.classSlug,
      displayName: input.className,
    ),
    startingSubclassRef: input.subclassSlug != null
        ? EntityReference<DomainEntity>(
            refType: EntityType.subclass,
            slug: input.subclassSlug!,
            displayName: input.subclassName ?? input.subclassSlug!,
          )
        : null,
    startingClassHitDie: input.startingClassHitDie,
    baseScores: _toAbilityScores(input.baseScores),
    bonusScores: _toAbilityScores(input.bonusScores),
    speciesBonusScores: _toAbilityScores(input.speciesBonusScores),
    backgroundBonusScores: _toAbilityScores(input.backgroundBonusScores),
    selectedSkills: {
      for (final e in input.selectedSkills.entries)
        _skillFromName(e.key):
            e.value >= 2 ? SkillProficiencyLevel.expertise : SkillProficiencyLevel.proficient,
    },
    savingThrowProficiencies:
        input.savingThrowProficiencies.map(_abilityFromName).toSet(),
    toolProficiencies: input.toolProficiencies,
    languages: input.languages,
    startingEquipment: input.startingEquipment
        .map((eq) => StartingEquipmentItemRequest(
              itemRef: EntityReference<EquipmentItem>(
                refType: EntityType.equipment,
                slug: eq.slug,
                displayName: eq.name,
              ),
              quantity: eq.quantity,
              equipImmediately: eq.equipImmediately,
              defaultSlot: eq.defaultSlot,
              requiresAttunement: eq.requiresAttunement,
            ))
        .toList(),
    takesStartingWealth: input.takesStartingWealth,
    cantrips: input.cantripSlugs
        .map((s) => EntityReference<Spell>.empty(refType: EntityType.spell, slug: s, displayName: s))
        .toList(),
    spellsKnown: input.spellsKnownSlugs
        .map((s) => EntityReference<Spell>.empty(refType: EntityType.spell, slug: s, displayName: s))
        .toList(),
    spellsPrepared: input.spellsPreparedSlugs
        .map((s) => EntityReference<Spell>.empty(refType: EntityType.spell, slug: s, displayName: s))
        .toList(),
    originFeats: input.originFeatSlugs
        .map((s) => EntityReference<DomainEntity>.empty(refType: EntityType.feat, slug: s, displayName: s))
        .toList(),
    selectedFeatureOptions: input.selectedFeatureOptions,
  );
}

CharacterDraft toIncompleteCharacterDraft(SeededIncompleteDraftInput input) {
  return CharacterDraft(
    characterName: input.characterName,
    speciesRef: input.hasSpecies
        ? const EntityReference<DomainEntity>.empty(
            refType: EntityType.species, slug: 'human', displayName: 'Human')
        : null,
    startingClassRef: input.hasClass
        ? const EntityReference<DomainEntity>.empty(
            refType: EntityType.classDefinition, slug: 'fighter', displayName: 'Fighter')
        : null,
    backgroundRef: input.hasBackground
        ? const EntityReference<DomainEntity>.empty(
            refType: EntityType.background, slug: 'acolyte', displayName: 'Acolyte')
        : null,
    baseScores: input.hasScores ? const AbilityScores.standardArray() : null,
  );
}

Map<String, Object?> buildCharacterMapFromDraftInput(SeededDraftInput input) {
  final draft = toCharacterDraft(input);
  final ch = CharacterFactory.buildFromDraft(draft);
  return ch.toMap();
}

Map<String, Object?> buildCharacterMapFromRequestInput(SeededDraftInput input) {
  final draft = toCharacterDraft(input);
  final ruleset = draft.rulesEdition == DmRulesEdition.v2014
      ? RulesetVersion.v2014
      : RulesetVersion.v2024;
  final req = CharacterCreationRequest(
    characterName: draft.characterName!,
    ruleset: ruleset,
    speciesRef: draft.speciesRef!,
    backgroundRef: draft.backgroundRef,
    startingClassSlug: draft.startingClassRef!.slug,
    startingClassDisplayName: draft.startingClassRef!.displayName,
    startingClassHitDie: draft.startingClassHitDie ?? 'd8',
    baseScores: draft.baseScores!,
    bonusScores: draft.bonusScores,
    skillProficiencies: draft.selectedSkills,
    savingThrowProficiencies: draft.savingThrowProficiencies,
    toolProficiencies: draft.toolProficiencies,
    languages: draft.languages,
    startingEquipment: draft.startingEquipment,
    startingPurse: draft.startingPurse,
    cantrips: draft.cantrips,
    spellsKnown: draft.spellsKnown,
    spellsPrepared: draft.spellsPrepared,
    originFeats: draft.originFeats,
    startingSubclassRef: draft.startingSubclassRef,
    selectedFeatureOptions: draft.selectedFeatureOptions,
  );
  return CharacterFactory.createLevel1Character(req).toMap();
}

String captureIncompleteDraftError(SeededIncompleteDraftInput input) {
  final draft = toIncompleteCharacterDraft(input);
  try {
    CharacterFactory.buildFromDraft(draft);
    throw AssertionError('Expected StateError for ${input.id}');
  } on StateError catch (e) {
    return e.message;
  }
}

Map<String, Object?> serializeCombatAction(CharacterCombatAction a) {
  return {
    'id': a.id,
    'name': a.name,
    'actionType': a.actionType.name,
    'category': a.category.name,
    'subtitle': a.subtitle,
    'description': a.description,
    'trigger': a.trigger,
    'range': a.range,
    'toHitBonus': a.toHitBonus,
    'damageFormula': a.damageFormula,
    'damageType': a.damageType?.name,
    'saveDc': a.saveDc,
    'saveAbility': a.saveAbility?.name,
    'resourceCost': a.resourceCost,
    'isAttack': a.isAttack,
    'dealsDamage': a.dealsDamage,
    'attackRoll': a.attackRoll == null
        ? null
        : {'label': a.attackRoll!.label, 'formula': a.attackRoll!.formula},
    'damageRoll': a.damageRoll == null
        ? null
        : {'label': a.damageRoll!.label, 'formula': a.damageRoll!.formula},
    'use': switch (a.use) {
      null => null,
      RollOnUse(:final roll) => {
          'kind': 'roll',
          'label': roll.label,
          'formula': roll.formula,
        },
      RestorePactSlotOnUse() => {'kind': 'restorePactSlot'},
    },
  };
}

Map<String, Object?> resolveActionsForCase(
  SeededActionCaseInput c,
  SeededDraftInput draftInput,
) {
  var ch = CharacterFactory.buildFromDraft(toCharacterDraft(draftInput));
  final savedThrows = ch.savingThrowProficiencies;
  if (savedThrows.isNotEmpty) {
    ch = ch.copyWith(savingThrowProficiencies: AttributeKeySet.from(const <AbilityType>{}));
  }
  final primaryClass = ch.progression.classes.first;
  final validHitDie = RegExp(r'^d\d+$', caseSensitive: false)
          .hasMatch(primaryClass.hitDie.trim())
      ? primaryClass.hitDie.trim().toLowerCase()
      : 'd8';
  if (validHitDie != primaryClass.hitDie) {
    ch = ch.copyWith(
      progression: ch.progression.copyWith(
        classes: [
          primaryClass.copyWith(hitDie: validHitDie),
          ...ch.progression.classes.skip(1),
        ],
      ),
    );
  }

  for (var lvl = 2; lvl <= c.targetLevel; lvl++) {
    ch = CharacterProgressionEngine.applyLevelUp(
      ch,
      LevelUpRequest(
        targetClassSlug: primaryClass.classRef.slug,
        targetClassDisplayName: primaryClass.classRef.displayName,
        targetClassHitDie: validHitDie,
        isMulticlass: false,
        subclassRef: (lvl >= 3 && c.subclassSlug != null)
            ? EntityReference<DomainEntity>.empty(
                refType: EntityType.subclass,
                slug: c.subclassSlug!,
                displayName: c.subclassName ?? c.subclassSlug!,
              )
            : null,
        hpChoice: const HpProgressionChoice.average(),
      ),
    );
  }

  // Attach featureOptions, cantrips, prepared spells, weapons, magic items
  final updatedClasses = [
    ch.progression.classes.first.copyWith(
      subclassRef: (c.targetLevel >= 3 && c.subclassSlug != null)
          ? EntityReference<DomainEntity>.empty(
              refType: EntityType.subclass,
              slug: c.subclassSlug!,
              displayName: c.subclassName ?? c.subclassSlug!,
            )
          : ch.progression.classes.first.subclassRef,
      selectedFeatureOptions: {
        ...ch.progression.classes.first.selectedFeatureOptions,
        ...c.featureOptions,
      },
    ),
    ...ch.progression.classes.skip(1),
  ];

  final extraInv = <InventoryItemInstance>[];
  var invIdx = 1;
  final itemsBySlug = {
    for (final item in SrdEquipmentLibrary.allEquipmentItems) item.id.slug: item,
  };
  for (final wSlug in c.equippedWeaponSlugs) {
    final item = itemsBySlug[wSlug];
    if (item != null) {
      extraInv.add(InventoryItemInstance(
        instanceId: 'action-w-$invIdx-$wSlug',
        itemRef: EntityReference<EquipmentItem>(
          refType: EntityType.equipment,
          slug: item.id.slug,
          displayName: item.name,
        ),
        quantity: 1,
        isEquipped: true,
        equippedSlot: 'mainHand',
        requiresAttunement: item.requiresAttunement,
        isAttuned: item.requiresAttunement,
      ));
      invIdx++;
    }
  }
  for (final mSlug in c.equippedMagicItemSlugs) {
    final item = itemsBySlug[mSlug];
    if (item != null) {
      extraInv.add(InventoryItemInstance(
        instanceId: 'action-m-$invIdx-$mSlug',
        itemRef: EntityReference<EquipmentItem>(
          refType: EntityType.equipment,
          slug: item.id.slug,
          displayName: item.name,
        ),
        quantity: 1,
        isEquipped: true,
        requiresAttunement: item.requiresAttunement,
        isAttuned: item.requiresAttunement,
      ));
      invIdx++;
    }
  }

  ch = ch.copyWith(
    savingThrowProficiencies: savedThrows,
    progression: ch.progression.copyWith(classes: updatedClasses),
    cantrips: [
      ...ch.cantrips,
      ...c.extraCantripSlugs.map((s) => EntityReference<Spell>.empty(
          refType: EntityType.spell, slug: s, displayName: s)),
    ],
    spellsPrepared: [
      ...ch.spellsPrepared,
      ...c.extraPreparedSpellSlugs.map((s) => EntityReference<Spell>.empty(
          refType: EntityType.spell, slug: s, displayName: s)),
    ],
    inventory: [...ch.inventory, ...extraInv],
    customProperties: {
      ...ch.customProperties,
      if (c.agonizingBlast) 'eldritchBlastChaDamage': true,
    },
  );

  final controller = CharacterSheetController(
    character: ch,
    replicaId: ReplicaId('guard-node'),
  );
  final resolved = CharacterActionsResolver.resolve(
    character: ch,
    stats: controller.stats,
    controller: controller,
  );
  return {
    'allActions': resolved.allActions.map(serializeCombatAction).toList(),
    'actions': resolved.actions.map(serializeCombatAction).toList(),
    'bonusActions': resolved.bonusActions.map(serializeCombatAction).toList(),
    'reactions': resolved.reactions.map(serializeCombatAction).toList(),
    'specialActions': resolved.specialActions.map(serializeCombatAction).toList(),
    'standardActions': resolved.standardActions.map(serializeCombatAction).toList(),
  };
}

Map<String, Object?> serializeSkillCollisionReport(SkillCollisionReport r) {
  return {
    'grantedSkills': {
      for (final e in r.grantedSkills.entries) e.key.name: e.value,
    },
    'collidingSkills': r.collidingSkills.map((s) => s.name).toList(),
    'compensatoryPicksEarned': r.compensatoryPicksEarned,
    'availableSkillPool': r.availableSkillPool.map((s) => s.name).toList()..sort(),
    'resolvedProficiencies': {
      for (final e in r.resolvedProficiencies.entries) e.key.name: e.value.name,
    },
  };
}

Map<String, Object?> serializeInnateSpell(InnateSpeciesSpell s) {
  return {
    'spellSlug': s.spellRef.slug,
    'spellName': s.spellRef.displayName,
    'minCharacterLevel': s.minCharacterLevel,
    'castingAbility': s.castingAbility,
    'isCantrip': s.isCantrip,
    'chargesPerLongRest': s.chargesPerLongRest,
  };
}

Map<String, Object?> resolveSpeciesTraitsAndProficienciesForGuard({
  required String speciesSlug,
  required DmRulesEdition edition,
}) {
  final t = SkillTraitResolver.getSpeciesTraits(
    speciesSlug: speciesSlug,
    subraceSlug: null,
    edition: edition,
  );
  return {
    'bonusSkillCount': SkillTraitResolver.getSpeciesBonusSkillCount(
      speciesSlug,
      edition,
    ),
    'traits': {
      'baseSpeedFeet': t.baseSpeedFeet,
      'darkvisionFeet': t.darkvisionFeet,
      'hpPerLevelBonus': t.hpPerLevelBonus,
      'powerfulBuild': t.powerfulBuild,
    },
    'innateSpells': SkillTraitResolver.getInnateSpeciesSpells(
      speciesSlug: speciesSlug,
      subraceSlug: null,
      totalCharacterLevel: 5,
      edition: edition,
    ).map(serializeInnateSpell).toList(),
    'tools': SkillTraitResolver.resolveTools(
      draftTools: const [],
      speciesSlug: speciesSlug,
    ),
    'armor': SkillTraitResolver.resolveArmorProficiencies(
      speciesSlug: speciesSlug,
    ),
    'weapons': SkillTraitResolver.resolveWeaponProficiencies(
      speciesSlug: speciesSlug,
    ),
  };
}

Map<String, Object?> resolveSubraceTraitsAndProficienciesForGuard({
  required String speciesSlug,
  required String subraceSlug,
  required DmRulesEdition edition,
}) {
  final t = SkillTraitResolver.getSpeciesTraits(
    speciesSlug: speciesSlug,
    subraceSlug: subraceSlug,
    edition: edition,
  );
  return {
    'traits': {
      'baseSpeedFeet': t.baseSpeedFeet,
      'darkvisionFeet': t.darkvisionFeet,
      'hpPerLevelBonus': t.hpPerLevelBonus,
      'powerfulBuild': t.powerfulBuild,
    },
    'innateSpells': SkillTraitResolver.getInnateSpeciesSpells(
      speciesSlug: speciesSlug,
      subraceSlug: subraceSlug,
      totalCharacterLevel: 5,
      edition: edition,
    ).map(serializeInnateSpell).toList(),
    'tools': SkillTraitResolver.resolveTools(
      draftTools: const [],
      speciesSlug: speciesSlug,
      subraceSlug: subraceSlug,
    ),
    'armor': SkillTraitResolver.resolveArmorProficiencies(
      speciesSlug: speciesSlug,
      subraceSlug: subraceSlug,
    ),
    'weapons': SkillTraitResolver.resolveWeaponProficiencies(
      speciesSlug: speciesSlug,
      subraceSlug: subraceSlug,
    ),
  };
}

Map<String, Object?> resolveBgClassSkillsAndProficienciesForGuard({
  required String speciesSlug,
  required String backgroundSlug,
  required String classSlug,
  required DmRulesEdition edition,
}) {
  return {
    'resolveSkills': serializeSkillCollisionReport(
      SkillTraitResolver.resolveSkills(
        speciesSlug: speciesSlug,
        backgroundSlug: backgroundSlug,
        classSlug: classSlug,
        requestedClassSkills: const {
          SkillType.perception,
          SkillType.stealth,
          SkillType.insight,
          SkillType.athletics,
        },
        compensatoryPicks: const {SkillType.arcana, SkillType.survival},
        speciesBonusSkills: const {SkillType.perception},
        edition: edition,
      ),
    ),
    'tools': SkillTraitResolver.resolveTools(
      draftTools: const ["Brewer's Supplies"],
      classSlug: classSlug,
      backgroundSlug: backgroundSlug,
    ),
    'armor': SkillTraitResolver.resolveArmorProficiencies(
      classSlug: classSlug,
    ),
    'weapons': SkillTraitResolver.resolveWeaponProficiencies(
      classSlug: classSlug,
    ),
  };
}

Map<String, Object?> resolveFeatProficienciesForGuard(String featSlug) {
  return {
    'tools': SkillTraitResolver.resolveTools(
      draftTools: const [],
      featSlugs: [featSlug],
    ),
    'armor': SkillTraitResolver.resolveArmorProficiencies(
      featSlugs: [featSlug],
    ),
    'weapons': SkillTraitResolver.resolveWeaponProficiencies(
      featSlugs: [featSlug],
    ),
  };
}

Map<String, Object?> resolveUnknownAndEmptySkillTraitsForGuard() {
  final t = SkillTraitResolver.getSpeciesTraits(
    speciesSlug: 'unknown-species-xyz',
    subraceSlug: null,
  );
  return {
    'resolveSkills_empty': serializeSkillCollisionReport(
      SkillTraitResolver.resolveSkills(
        speciesSlug: '',
        backgroundSlug: '',
        classSlug: '',
        requestedClassSkills: const {},
        compensatoryPicks: const {},
      ),
    ),
    'resolveSkills_unknown': serializeSkillCollisionReport(
      SkillTraitResolver.resolveSkills(
        speciesSlug: 'unknown-species-xyz',
        subraceSlug: 'unknown-subrace-xyz',
        backgroundSlug: 'unknown-bg-xyz',
        classSlug: 'unknown-class-xyz',
        requestedClassSkills: const {SkillType.athletics},
        compensatoryPicks: const {},
      ),
    ),
    'bonusSkillCount_unknown': SkillTraitResolver.getSpeciesBonusSkillCount(
      'unknown-species-xyz',
      DmRulesEdition.v2024,
    ),
    'traits_unknown': {
      'baseSpeedFeet': t.baseSpeedFeet,
      'darkvisionFeet': t.darkvisionFeet,
      'hpPerLevelBonus': t.hpPerLevelBonus,
      'powerfulBuild': t.powerfulBuild,
    },
    'innate_malformed_grant': SkillTraitResolver.getInnateSpeciesSpells(
      speciesSlug: 'elf',
      subraceSlug: 'high-elf',
      totalCharacterLevel: 5,
      edition: DmRulesEdition.v2024,
      subraceRef: EntityReference<DomainEntity>(
        refType: EntityType.species,
        slug: 'high-elf',
        displayName: 'High Elf',
        customProperties: const {
          'grants': [
            {'invalid': 'grant-missing-fields'},
          ],
        },
      ),
    ).map(serializeInnateSpell).toList(),
  };
}
