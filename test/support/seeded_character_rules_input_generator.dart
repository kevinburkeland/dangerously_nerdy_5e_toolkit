import 'dart:convert';
import 'dart:math';

/// Canonical JSON encoder with sorted map keys and normalized `-0.0`.
String canonicalJsonEncode(Object? value, {bool pretty = true}) {
  final normalized = _canonicalize(value);
  if (pretty) {
    return const JsonEncoder.withIndent('  ').convert(normalized);
  }
  return jsonEncode(normalized);
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    final out = <String, Object?>{};
    for (final k in keys) {
      out[k] = _canonicalize(value[k]);
    }
    return out;
  }
  if (value is List) {
    return value.map(_canonicalize).toList();
  }
  if (value is double) {
    if (value == 0.0) return 0.0; // normalize -0.0
    return value;
  }
  return value;
}

class SeededSpeciesMeta {
  final String slug;
  final String name;
  final List<({String slug, String name})> subraces;

  const SeededSpeciesMeta({
    required this.slug,
    required this.name,
    this.subraces = const [],
  });
}

class SeededClassMeta {
  final String slug;
  final String name;
  final String hitDie;
  final List<({String slug, String name})> subclasses;

  const SeededClassMeta({
    required this.slug,
    required this.name,
    required this.hitDie,
    this.subclasses = const [],
  });
}

class SeededCatalogMeta {
  final List<SeededClassMeta> classes;
  final List<SeededSpeciesMeta> species2014;
  final List<SeededSpeciesMeta> species2024;
  final List<({String slug, String name})> backgrounds2014;
  final List<({String slug, String name})> backgrounds2024;
  final List<String> featSlugs;
  final List<String> cantripSlugs;
  final List<String> leveledSpellSlugs;
  final List<String> weaponSlugs;
  final List<String> magicItemSlugs;
  final Map<String, List<String>> featureOptionChoicesByClass;

  const SeededCatalogMeta({
    required this.classes,
    required this.species2014,
    required this.species2024,
    required this.backgrounds2014,
    required this.backgrounds2024,
    required this.featSlugs,
    required this.cantripSlugs,
    required this.leveledSpellSlugs,
    required this.weaponSlugs,
    required this.magicItemSlugs,
    required this.featureOptionChoicesByClass,
  });
}

class SeededEquipmentInput {
  final String slug;
  final String name;
  final int quantity;
  final bool equipImmediately;
  final String? defaultSlot;
  final bool requiresAttunement;

  const SeededEquipmentInput({
    required this.slug,
    required this.name,
    this.quantity = 1,
    this.equipImmediately = false,
    this.defaultSlot,
    this.requiresAttunement = false,
  });
}

class SeededDraftInput {
  final String id;
  final String edition; // '2014' or '2024'
  final String characterName;
  final String speciesSlug;
  final String speciesName;
  final String? subraceSlug;
  final String? subraceName;
  final Map<String, Object?> speciesCustomProperties;
  final String backgroundSlug;
  final String backgroundName;
  final List<String> backgroundGrantedSkills;
  final Map<String, Object?> backgroundCustomProperties;
  final String classSlug;
  final String className;
  final String? subclassSlug;
  final String? subclassName;
  final String? startingClassHitDie;
  final List<int> baseScores; // 6 ints
  final List<int> bonusScores; // 6 ints
  final List<int> speciesBonusScores; // 6 ints
  final List<int> backgroundBonusScores; // 6 ints
  final Map<String, int> selectedSkills;
  final List<String> savingThrowProficiencies;
  final List<String> toolProficiencies;
  final List<String> languages;
  final List<SeededEquipmentInput> startingEquipment;
  final bool takesStartingWealth;
  final List<String> cantripSlugs;
  final List<String> spellsKnownSlugs;
  final List<String> spellsPreparedSlugs;
  final List<String> originFeatSlugs;
  final Map<String, List<String>> selectedFeatureOptions;

  const SeededDraftInput({
    required this.id,
    required this.edition,
    required this.characterName,
    required this.speciesSlug,
    required this.speciesName,
    this.subraceSlug,
    this.subraceName,
    this.speciesCustomProperties = const {},
    required this.backgroundSlug,
    required this.backgroundName,
    this.backgroundGrantedSkills = const [],
    this.backgroundCustomProperties = const {},
    required this.classSlug,
    required this.className,
    this.subclassSlug,
    this.subclassName,
    this.startingClassHitDie,
    required this.baseScores,
    this.bonusScores = const [0, 0, 0, 0, 0, 0],
    this.speciesBonusScores = const [0, 0, 0, 0, 0, 0],
    this.backgroundBonusScores = const [0, 0, 0, 0, 0, 0],
    this.selectedSkills = const {},
    this.savingThrowProficiencies = const [],
    this.toolProficiencies = const [],
    this.languages = const ['Common'],
    this.startingEquipment = const [],
    this.takesStartingWealth = false,
    this.cantripSlugs = const [],
    this.spellsKnownSlugs = const [],
    this.spellsPreparedSlugs = const [],
    this.originFeatSlugs = const [],
    this.selectedFeatureOptions = const {},
  });
}

class SeededIncompleteDraftInput {
  final String id;
  final bool hasSpecies;
  final bool hasClass;
  final bool hasBackground;
  final bool hasScores;
  final String? characterName;

  const SeededIncompleteDraftInput({
    required this.id,
    required this.hasSpecies,
    required this.hasClass,
    required this.hasBackground,
    required this.hasScores,
    required this.characterName,
  });
}

class SeededActionCaseInput {
  final String id;
  final int draftIndex;
  final int targetLevel; // 1..20
  final String? subclassSlug;
  final String? subclassName;
  final bool agonizingBlast;
  final List<String> extraCantripSlugs;
  final List<String> extraPreparedSpellSlugs;
  final List<String> equippedWeaponSlugs;
  final List<String> equippedMagicItemSlugs;
  final Map<String, List<String>> featureOptions;

  const SeededActionCaseInput({
    required this.id,
    required this.draftIndex,
    required this.targetLevel,
    this.subclassSlug,
    this.subclassName,
    required this.agonizingBlast,
    this.extraCantripSlugs = const [],
    this.extraPreparedSpellSlugs = const [],
    this.equippedWeaponSlugs = const [],
    this.equippedMagicItemSlugs = const [],
    this.featureOptions = const {},
  });
}

class SeededCharacterRulesGenerator {
  static const List<String?> hitDieVariants = [
    'd8',
    'D10',
    ' d12 ',
    'd6',
    '',
    'x',
    null,
  ];

  static const List<String> allSkillNames = [
    'acrobatics',
    'animalHandling',
    'arcana',
    'athletics',
    'deception',
    'history',
    'insight',
    'intimidation',
    'investigation',
    'medicine',
    'nature',
    'perception',
    'performance',
    'persuasion',
    'religion',
    'sleightOfHand',
    'stealth',
    'survival',
  ];

  static const List<String> allAbilityNames = [
    'strength',
    'dexterity',
    'constitution',
    'intelligence',
    'wisdom',
    'charisma',
  ];

  static List<SeededDraftInput> generateDrafts(
    SeededCatalogMeta meta, {
    int count = 320,
    int seed = 20261201,
  }) {
    final rng = Random(seed);
    final drafts = <SeededDraftInput>[];

    // Flatten all species/subrace pairs per edition
    List<({SeededSpeciesMeta sp, ({String slug, String name})? sub})> flattenSpecies(
        List<SeededSpeciesMeta> list) {
      final res = <({SeededSpeciesMeta sp, ({String slug, String name})? sub})>[];
      for (final sp in list) {
        if (sp.subraces.isEmpty) {
          res.add((sp: sp, sub: null));
        } else {
          res.add((sp: sp, sub: null));
          for (final sub in sp.subraces) {
            res.add((sp: sp, sub: sub));
          }
        }
      }
      return res;
    }

    final sp2014 = flattenSpecies(meta.species2014);
    final sp2024 = flattenSpecies(meta.species2024);

    for (var i = 0; i < count; i++) {
      final is2014 = i % 2 == 0;
      final edition = is2014 ? '2014' : '2024';
      final cls = meta.classes[i % meta.classes.length];
      final spList = is2014 ? sp2014 : sp2024;
      final spPair = spList[(i ~/ 2) % spList.length];
      final bgList = is2014 ? meta.backgrounds2014 : meta.backgrounds2024;
      final bg = bgList[(i ~/ 3) % bgList.length];

      // Hit die: first 14 cases cycle all 7 variants, then class hitDie or variants
      final hitDie = i < 14
          ? hitDieVariants[i % hitDieVariants.length]
          : (i % 9 == 0 ? hitDieVariants[i % hitDieVariants.length] : cls.hitDie);

      // Bonus score branches:
      var bonusScores = const [0, 0, 0, 0, 0, 0];
      var speciesBonusScores = const [0, 0, 0, 0, 0, 0];
      var backgroundBonusScores = const [0, 0, 0, 0, 0, 0];
      var bgCustomProps = <String, Object?>{};

      if (is2014) {
        final mode = (i ~/ 2) % 3;
        if (mode == 0) {
          bonusScores = const [2, 0, 1, 0, 0, 0];
        } else if (mode == 1) {
          speciesBonusScores = const [0, 2, 0, 1, 0, 0];
        }
      } else {
        final mode = (i ~/ 2) % 4;
        if (mode == 0) {
          bonusScores = const [0, 0, 2, 0, 1, 0];
        } else if (mode == 1) {
          backgroundBonusScores = const [2, 1, 0, 0, 0, 0];
        } else if (mode == 2) {
          bgCustomProps['abilities'] = {'str': 1, 'dex': 0, 'con': 2, 'int': 0, 'wis': 0, 'cha': 0};
        }
      }

      // Starting equipment & background startingEquipment branches
      final takesStartingWealth = i % 5 == 0;
      final startingEquipment = <SeededEquipmentInput>[];
      if (i % 3 != 0) {
        startingEquipment.add(SeededEquipmentInput(
          slug: 'longsword',
          name: 'Longsword',
          quantity: 1,
          equipImmediately: i % 2 == 0,
          defaultSlot: 'mainHand',
          requiresAttunement: false,
        ));
      }
      if (i % 4 == 0) {
        startingEquipment.add(const SeededEquipmentInput(
          slug: 'cloak-of-protection',
          name: 'Cloak of Protection',
          quantity: 1,
          equipImmediately: true,
          defaultSlot: 'back',
          requiresAttunement: true,
        ));
      }
      if (i % 7 == 1) {
        bgCustomProps['startingEquipment'] = ['Longsword', {'name': 'Backpack'}, {'slug': 'rope-hempen'}];
      } else if (i % 7 == 2) {
        bgCustomProps['startingEquipment'] = ['Torch'];
      }
      if (is2014 && i % 6 == 0) {
        bgCustomProps['backgroundFeature'] = 'Custom Shelter';
        bgCustomProps['backgroundFeatureDescription'] = 'Test shelter description.';
      }
      if (i % 4 == 1) {
        bgCustomProps['skillProficiencies'] = ['Stealth', 'Perception'];
      }

      // Feature options & origin feats
      final classOptChoices = meta.featureOptionChoicesByClass[cls.slug] ??
          meta.featureOptionChoicesByClass['all'] ??
          const [];
      final featureOptions = <String, List<String>>{};
      if (classOptChoices.isNotEmpty && i % 2 == 0) {
        featureOptions['class_option'] = [classOptChoices[i % classOptChoices.length]];
      }
      final originFeats = <String>[];
      if (meta.featSlugs.isNotEmpty && i % 3 == 0) {
        originFeats.add(meta.featSlugs[i % meta.featSlugs.length]);
      }

      // Innate spell dedup & cantrips/spellsKnown
      final cantrips = <String>[];
      final spellsKnown = <String>[];
      if (meta.cantripSlugs.isNotEmpty && i % 2 == 0) {
        cantrips.add(meta.cantripSlugs[i % meta.cantripSlugs.length]);
      }
      if (meta.leveledSpellSlugs.isNotEmpty && i % 3 == 0) {
        spellsKnown.add(meta.leveledSpellSlugs[i % meta.leveledSpellSlugs.length]);
      }

      final baseScores = [
        15 - (i % 3),
        14 - (i % 2),
        13 + (i % 2),
        12 - (i % 4),
        10 + (i % 3),
        8 + (i % 5),
      ];

      final subRef = (cls.subclasses.isNotEmpty && i % 4 == 0)
          ? cls.subclasses[i % cls.subclasses.length]
          : null;

      drafts.add(SeededDraftInput(
        id: 'draft_${i.toString().padLeft(3, '0')}',
        edition: edition,
        characterName: 'Hero $i',
        speciesSlug: spPair.sp.slug,
        speciesName: spPair.sp.name,
        subraceSlug: spPair.sub?.slug,
        subraceName: spPair.sub?.name,
        backgroundSlug: bg.slug,
        backgroundName: bg.name,
        backgroundGrantedSkills: i % 5 == 0 ? const ['athletics'] : const [],
        backgroundCustomProperties: bgCustomProps,
        classSlug: cls.slug,
        className: cls.name,
        subclassSlug: subRef?.slug,
        subclassName: subRef?.name,
        startingClassHitDie: hitDie,
        baseScores: baseScores,
        bonusScores: bonusScores,
        speciesBonusScores: speciesBonusScores,
        backgroundBonusScores: backgroundBonusScores,
        selectedSkills: {
          allSkillNames[rng.nextInt(allSkillNames.length)]: 1,
          allSkillNames[(i + 5) % allSkillNames.length]: i % 6 == 0 ? 2 : 1,
        },
        savingThrowProficiencies: [
          allAbilityNames[i % 6],
          allAbilityNames[(i + 2) % 6],
        ],
        toolProficiencies: i % 2 == 0 ? const ["Thieves' Tools"] : const [],
        languages: i % 3 == 0 ? const ['Common', 'Elvish'] : const ['Common'],
        startingEquipment: startingEquipment,
        takesStartingWealth: takesStartingWealth,
        cantripSlugs: cantrips,
        spellsKnownSlugs: spellsKnown,
        spellsPreparedSlugs: const [],
        originFeatSlugs: originFeats,
        selectedFeatureOptions: featureOptions,
      ));
    }

    return drafts;
  }

  static List<SeededIncompleteDraftInput> generateIncompleteDrafts() {
    return const [
      SeededIncompleteDraftInput(
        id: 'missing_species',
        hasSpecies: false,
        hasClass: true,
        hasBackground: true,
        hasScores: true,
        characterName: 'Hero',
      ),
      SeededIncompleteDraftInput(
        id: 'missing_class',
        hasSpecies: true,
        hasClass: false,
        hasBackground: true,
        hasScores: true,
        characterName: 'Hero',
      ),
      SeededIncompleteDraftInput(
        id: 'missing_background',
        hasSpecies: true,
        hasClass: true,
        hasBackground: false,
        hasScores: true,
        characterName: 'Hero',
      ),
      SeededIncompleteDraftInput(
        id: 'missing_scores',
        hasSpecies: true,
        hasClass: true,
        hasBackground: true,
        hasScores: false,
        characterName: 'Hero',
      ),
      SeededIncompleteDraftInput(
        id: 'missing_name_null',
        hasSpecies: true,
        hasClass: true,
        hasBackground: true,
        hasScores: true,
        characterName: null,
      ),
      SeededIncompleteDraftInput(
        id: 'missing_name_empty',
        hasSpecies: true,
        hasClass: true,
        hasBackground: true,
        hasScores: true,
        characterName: '   ',
      ),
      SeededIncompleteDraftInput(
        id: 'missing_all',
        hasSpecies: false,
        hasClass: false,
        hasBackground: false,
        hasScores: false,
        characterName: '',
      ),
    ];
  }

  static List<SeededActionCaseInput> generateActionCases(
    SeededCatalogMeta meta,
    List<SeededDraftInput> drafts, {
    int count = 300,
    int seed = 20261202,
  }) {
    final rng = Random(seed);
    final cases = <SeededActionCaseInput>[];
    for (var i = 0; i < count; i++) {
      final draft = drafts[i % drafts.length];
      final cls = meta.classes.firstWhere(
        (c) => c.slug == draft.classSlug,
        orElse: () => meta.classes.first,
      );
      final targetLevel = (i % 20) + 1;
      final sub = cls.subclasses.isNotEmpty
          ? cls.subclasses[i % cls.subclasses.length]
          : null;
      final optChoices = meta.featureOptionChoicesByClass[cls.slug] ?? const [];
      final featureOptions = <String, List<String>>{};
      if (optChoices.isNotEmpty) {
        featureOptions['class_option'] = [optChoices[i % optChoices.length]];
      }
      final agonizing = i % 2 == 0;
      if (agonizing) {
        featureOptions['eldritch_invocations'] = ['Agonizing Blast'];
      }
      final cantrips = <String>[];
      if (meta.cantripSlugs.isNotEmpty) {
        cantrips.add(meta.cantripSlugs[i % meta.cantripSlugs.length]);
        if (meta.cantripSlugs.contains('eldritch-blast')) {
          cantrips.add('eldritch-blast');
        }
      }
      final prepared = <String>[];
      if (meta.leveledSpellSlugs.isNotEmpty) {
        prepared.add(meta.leveledSpellSlugs[i % meta.leveledSpellSlugs.length]);
        prepared.add(meta.leveledSpellSlugs[(i + 7) % meta.leveledSpellSlugs.length]);
      }
      final weapons = <String>[];
      if (meta.weaponSlugs.isNotEmpty) {
        weapons.add(meta.weaponSlugs[i % meta.weaponSlugs.length]);
      }
      final items = <String>[];
      if (meta.magicItemSlugs.isNotEmpty && rng.nextBool()) {
        items.add(meta.magicItemSlugs[i % meta.magicItemSlugs.length]);
      }
      cases.add(SeededActionCaseInput(
        id: 'action_${i.toString().padLeft(3, '0')}',
        draftIndex: i % drafts.length,
        targetLevel: targetLevel,
        subclassSlug: sub?.slug,
        subclassName: sub?.name,
        agonizingBlast: agonizing,
        extraCantripSlugs: cantrips,
        extraPreparedSpellSlugs: prepared,
        equippedWeaponSlugs: weapons,
        equippedMagicItemSlugs: items,
        featureOptions: featureOptions,
      ));
    }
    return cases;
  }
}
