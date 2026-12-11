import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_backgrounds_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_classes_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_feats_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_species_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/magic_items/items/srd_loot_items.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/magic_items/magic_item_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/monster_codex/bestiary/bestiary_cr_0_to_quarter.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/monster_codex/bestiary/bestiary_cr_five_to_eight.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/monster_codex/bestiary/bestiary_cr_half_to_one.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/monster_codex/bestiary/bestiary_cr_nine_plus.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/monster_codex/bestiary/bestiary_cr_two_to_four.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/spellbook_data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/srd_name_index_loader.dart';

/// Frozen ceiling for bundled names not present in SRD 5.1 or SRD 5.2.1.
/// This number may only go down as items are removed or renamed in later slices.
const int kNotInSrdCeiling = 20;

String _editionScopeFromRuleset(RulesetVersion version) {
  return switch (version) {
    RulesetVersion.v2014 => '5.1',
    RulesetVersion.v2024 => '5.2.1',
    RulesetVersion.homebrew => 'either',
  };
}

String _entityIdLabel(EntityId id) => '${id.slug}@${id.ruleset.name}';

List<BundledNameCheck> collectAllBundledNameChecks() {
  final checks = <BundledNameCheck>[];

  // Spells: name, name2014, name2024
  for (final spell in SpellbookLibrary.srdSpells) {
    final id = _entityIdLabel(spell.id);
    checks.add(
      BundledNameCheck(
        entityId: id,
        kind: 'spell',
        field: 'name',
        value: spell.name,
        editionScope: _editionScopeFromRuleset(spell.id.ruleset),
      ),
    );
    if (spell.name2014 != null) {
      checks.add(
        BundledNameCheck(
          entityId: id,
          kind: 'spell',
          field: 'name2014',
          value: spell.name2014!,
          editionScope: '5.1',
        ),
      );
    }
    if (spell.name2024 != null) {
      checks.add(
        BundledNameCheck(
          entityId: id,
          kind: 'spell',
          field: 'name2024',
          value: spell.name2024!,
          editionScope: '5.2.1',
        ),
      );
    }
  }

  // Monsters (base bestiary; summons in srd_summons/ are out of scope): name, name2014, name2024
  final baseMonsters = <Monster>[
    ...BestiaryCr0ToQuarter.entries,
    ...BestiaryCrHalfToOne.entries,
    ...BestiaryCrTwoToFour.entries,
    ...BestiaryCrFiveToEight.entries,
    ...BestiaryCrNinePlus.entries,
  ];
  for (final monster in baseMonsters) {
    final id = _entityIdLabel(monster.id);
    checks.add(
      BundledNameCheck(
        entityId: id,
        kind: 'monster',
        field: 'name',
        value: monster.name,
        editionScope: _editionScopeFromRuleset(monster.id.ruleset),
      ),
    );
    if (monster.name2014 != null) {
      checks.add(
        BundledNameCheck(
          entityId: id,
          kind: 'monster',
          field: 'name2014',
          value: monster.name2014!,
          editionScope: '5.1',
        ),
      );
    }
    if (monster.name2024 != null) {
      checks.add(
        BundledNameCheck(
          entityId: id,
          kind: 'monster',
          field: 'name2024',
          value: monster.name2024!,
          editionScope: '5.2.1',
        ),
      );
    }
  }

  // Magic items (nonmagical/mundane equipment and loot_items gems/art are out of scope): name, name2014, name2024
  final lootSlugs = SrdLootItems.items.map((i) => i.id.slug).toSet();
  for (final item in MagicItemLibrary.baseItems.where(
    (i) => i.rarityTier != ItemRarity.nonmagical && !lootSlugs.contains(i.id.slug),
  )) {
    final id = _entityIdLabel(item.id);
    checks.add(
      BundledNameCheck(
        entityId: id,
        kind: 'magic_item',
        field: 'name',
        value: item.name,
        editionScope: _editionScopeFromRuleset(item.id.ruleset),
      ),
    );
    if (item.name2014 != null) {
      checks.add(
        BundledNameCheck(
          entityId: id,
          kind: 'magic_item',
          field: 'name2014',
          value: item.name2014!,
          editionScope: '5.1',
        ),
      );
    }
    if (item.name2024 != null) {
      checks.add(
        BundledNameCheck(
          entityId: id,
          kind: 'magic_item',
          field: 'name2024',
          value: item.name2024!,
          editionScope: '5.2.1',
        ),
      );
    }
  }

  // Classes & Subclasses: name
  for (final cls in SrdClassesLibrary.baseClasses) {
    checks.add(
      BundledNameCheck(
        entityId: _entityIdLabel(cls.id),
        kind: 'class',
        field: 'name',
        value: cls.name,
        editionScope: _editionScopeFromRuleset(cls.id.ruleset),
      ),
    );
    for (final sub in cls.subclasses) {
      checks.add(
        BundledNameCheck(
          entityId: _entityIdLabel(sub.id),
          kind: 'subclass',
          field: 'name',
          value: sub.name,
          editionScope: _editionScopeFromRuleset(sub.id.ruleset),
        ),
      );
    }
  }

  // Species & Subspecies: name
  for (final sp in SrdSpeciesLibrary.baseSpecies) {
    checks.add(
      BundledNameCheck(
        entityId: _entityIdLabel(sp.id),
        kind: 'species',
        field: 'name',
        value: sp.name,
        editionScope: _editionScopeFromRuleset(sp.id.ruleset),
      ),
    );
    for (final sub in sp.subraces) {
      checks.add(
        BundledNameCheck(
          entityId: _entityIdLabel(sub.id),
          kind: 'subspecies',
          field: 'name',
          value: sub.name,
          editionScope: _editionScopeFromRuleset(sub.id.ruleset),
        ),
      );
    }
  }

  // Feats: name
  for (final feat in SrdFeatsLibrary.baseFeats) {
    checks.add(
      BundledNameCheck(
        entityId: _entityIdLabel(feat.id),
        kind: 'feat',
        field: 'name',
        value: feat.name,
        editionScope: _editionScopeFromRuleset(feat.id.ruleset),
      ),
    );
  }

  // Backgrounds: name
  for (final bg in SrdBackgroundsLibrary.baseBackgrounds) {
    checks.add(
      BundledNameCheck(
        entityId: _entityIdLabel(bg.id),
        kind: 'background',
        field: 'name',
        value: bg.name,
        editionScope: _editionScopeFromRuleset(bg.id.ruleset),
      ),
    );
  }

  return checks;
}

void main() {
  group('SRD name index bar examples', () {
    final sampleIndex = SrdNameIndex(
      srd51ByKind: {
        'spell': {normalizeSrdName('Fireball'), normalizeSrdName("Hunter's Mark")},
        'magic_item': {normalizeSrdName('Potion of Greater Healing')},
      },
      srd521ByKind: {
        'spell': {
          normalizeSrdName('Fireball'),
          normalizeSrdName('Starry Wisp'),
        },
        'magic_item': {normalizeSrdName('Potion of Greater Healing')},
      },
    );

    test('an SRD name passes', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_fireball@v2014',
            kind: 'spell',
            field: 'name',
            value: 'Fireball',
            editionScope: '5.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isEmpty);
    });

    test('an invented name fails naming it', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_invented@v2014',
            kind: 'spell',
            field: 'name',
            value: 'Arcane Noodle',
            editionScope: '5.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isNotEmpty);
      expect(res.errors.first, contains('spell_invented@v2014'));
      expect(res.errors.first, contains('Arcane Noodle'));
    });

    test('a name2014 that is only in the 5.2.1 index fails', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_starry_wisp@v2024',
            kind: 'spell',
            field: 'name2014',
            value: 'Starry Wisp',
            editionScope: '5.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isNotEmpty);
      expect(res.errors.first, contains('name2014'));
      expect(res.errors.first, contains('Starry Wisp'));
    });

    test('a stale exception row fails', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'spell',
            field: 'name',
            bundledName: 'Unused Custom Spell',
            exceptionClass: 'not-in-srd',
            srdName: '',
            note: 'old entry',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_fireball@v2014',
            kind: 'spell',
            field: 'name',
            value: 'Fireball',
            editionScope: '5.1',
          ),
        ],
        notInSrdCeiling: 1,
      );
      expect(res.errors, isNotEmpty);
      expect(res.errors.first, contains('Stale exception row'));
    });

    test('a display-variant row with an unknown srd name fails', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'magic_item',
            field: 'name',
            bundledName: 'Greater Healing Draft',
            exceptionClass: 'display-variant',
            srdName: 'Nonexistent SRD Potion',
            note: 'bad target',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'item_healing@v2014',
            kind: 'magic_item',
            field: 'name',
            value: 'Greater Healing Draft',
            editionScope: '5.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isNotEmpty);
      expect(res.errors.first, contains('Nonexistent SRD Potion'));
    });

    test("normalization makes Hunter’s Mark equal Hunter's Mark but not Hunters Mark", () {
      expect(
        normalizeSrdName('Hunter\u2019s Mark'),
        equals(normalizeSrdName("Hunter's Mark")),
      );
      expect(
        normalizeSrdName('Hunter\u2019s Mark'),
        isNot(equals(normalizeSrdName('Hunters Mark'))),
      );
    });

    test('a not-in-srd row whose name is in the 5.1 index fails with closure message', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'spell',
            field: 'name',
            bundledName: "Hunter's Mark",
            exceptionClass: 'not-in-srd',
            srdName: '',
            note: 'tagged 2024 but actually in 5.1',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_hunters_mark@v2024',
            kind: 'spell',
            field: 'name',
            value: "Hunter's Mark",
            editionScope: '5.2.1',
          ),
        ],
        notInSrdCeiling: 1,
      );
      expect(res.errors, isNotEmpty);
      expect(
        res.errors.any(
          (e) => e.contains(
            '"Hunter\'s Mark" is in the SRD 5.1 index; use other-edition or display-variant',
          ),
        ),
        isTrue,
        reason: 'Actual errors: ${res.errors}',
      );
    });

    test('an other-edition row passes when its name is only in the other index', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'spell',
            field: 'name',
            bundledName: "Hunter's Mark",
            exceptionClass: 'other-edition',
            srdName: "Hunter's Mark",
            note: 'SRD 5.1 spell tagged v2024',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_hunters_mark@v2024',
            kind: 'spell',
            field: 'name',
            value: "Hunter's Mark",
            editionScope: '5.2.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isEmpty, reason: 'Actual errors: ${res.errors}');
    });

    test('an other-edition row whose name is in its own edition index fails', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'spell',
            field: 'name',
            bundledName: 'Fireball',
            exceptionClass: 'other-edition',
            srdName: 'Fireball',
            note: 'unnecessary other-edition row',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_fireball@v2024',
            kind: 'spell',
            field: 'name',
            value: 'Fireball',
            editionScope: '5.2.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isNotEmpty);
      expect(
        res.errors.any((e) => e.contains('line 2') && e.contains('Fireball')),
        isTrue,
        reason: 'Actual errors: ${res.errors}',
      );
    });

    test('an other-edition row with an empty srd name fails', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'spell',
            field: 'name',
            bundledName: "Hunter's Mark",
            exceptionClass: 'other-edition',
            srdName: '',
            note: 'missing srd name',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_hunters_mark@v2024',
            kind: 'spell',
            field: 'name',
            value: "Hunter's Mark",
            editionScope: '5.2.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isNotEmpty);
      expect(
        res.errors.any((e) => e.contains('line 2') && e.contains('srd name')),
        isTrue,
        reason: 'Actual errors: ${res.errors}',
      );
    });

    test('a display-variant row whose bundled name is already in the index fails', () {
      final res = validateBundledSrdNames(
        index: sampleIndex,
        exceptions: const [
          SrdNameExceptionRow(
            lineNumber: 2,
            kind: 'spell',
            field: 'name',
            bundledName: 'Fireball',
            exceptionClass: 'display-variant',
            srdName: 'Fireball',
            note: 'unnecessary display-variant row',
          ),
        ],
        checks: const [
          BundledNameCheck(
            entityId: 'spell_fireball@v2014',
            kind: 'spell',
            field: 'name',
            value: 'Fireball',
            editionScope: '5.1',
          ),
        ],
        notInSrdCeiling: 0,
      );
      expect(res.errors, isNotEmpty);
      expect(
        res.errors.any(
          (e) => e.contains('line 2') && e.contains('already in the 5.1'),
        ),
        isTrue,
        reason: 'Actual errors: ${res.errors}',
      );
    });
  });

  group('Real bundled content SRD name index bar', () {
    test('every bundled name is in the official SRD index or a frozen exception', () {
      final index = SrdNameIndex.loadFromRepo();
      final exceptions = SrdNameExceptionRow.loadFromRepo();
      final checks = collectAllBundledNameChecks();
      expect(checks, isNotEmpty);

      final result = validateBundledSrdNames(
        index: index,
        exceptions: exceptions,
        checks: checks,
        notInSrdCeiling: kNotInSrdCeiling,
      );

      expect(
        result.errors,
        isEmpty,
        reason:
            'SRD name index bar failed with ${result.errors.length} error(s):\n'
            '${result.errors.join('\n')}',
      );
    });
  });
}
