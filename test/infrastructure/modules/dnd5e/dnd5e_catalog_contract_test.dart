import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/modules/dnd5e/dnd5e_ruleset_catalog.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_backgrounds_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_classes_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_feats_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_species_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/spellbook_data.dart';

void main() {
  const catalog = AppDnd5eCatalog();
  const unknownSlug = '__unknown_slug_step4_contract__';

  test('Fix 4.1 contract: AppDnd5eCatalog views match static SRD libraries', () {
    // 1. Species & Subraces (both editions)
    for (final rv in const [RulesetVersion.v2014, RulesetVersion.v2024]) {
      final edLabel = rv.name;
      for (final sp in SrdSpeciesLibrary.getSpeciesForRuleset(rv)) {
        final view = catalog.findSpecies(sp.id.slug);
        expect(view, isNotNull,
            reason: 'findSpecies(${sp.id.slug}, $edLabel) returned null');
        expect(view!.slug, sp.id.slug,
            reason: 'findSpecies ${sp.id.slug} ($edLabel) field=slug');
        expect(view.name, sp.name,
            reason: 'findSpecies ${sp.id.slug} ($edLabel) field=name');
        expect(view.speed, sp.speed,
            reason: 'findSpecies ${sp.id.slug} ($edLabel) field=speed');
        expect(view.traitsMarkdown, sp.traitsMarkdown,
            reason: 'findSpecies ${sp.id.slug} ($edLabel) field=traitsMarkdown');
        expect(view.grants, sp.grants,
            reason: 'findSpecies ${sp.id.slug} ($edLabel) field=grants');

        for (final sub in sp.subraces) {
          final subView = catalog.findSubrace(sub.id.slug);
          expect(subView, isNotNull,
              reason: 'findSubrace(${sub.id.slug}, $edLabel) returned null');
          expect(subView!.slug, sub.id.slug,
              reason: 'findSubrace ${sub.id.slug} ($edLabel) field=slug');
          expect(subView.name, sub.name,
              reason: 'findSubrace ${sub.id.slug} ($edLabel) field=name');
          expect(subView.speed, sub.speed,
              reason: 'findSubrace ${sub.id.slug} ($edLabel) field=speed');
          expect(subView.darkvision, sub.darkvision,
              reason: 'findSubrace ${sub.id.slug} ($edLabel) field=darkvision');
          expect(subView.traitsMarkdown, sub.traitsMarkdown,
              reason:
                  'findSubrace ${sub.id.slug} ($edLabel) field=traitsMarkdown');
          expect(subView.grants, sub.grants,
              reason: 'findSubrace ${sub.id.slug} ($edLabel) field=grants');
        }
      }
    }
    expect(catalog.findSpecies(unknownSlug), isNull,
        reason: 'findSpecies unknownSlug should be null');
    expect(catalog.findSubrace(unknownSlug), isNull,
        reason: 'findSubrace unknownSlug should be null');

    // 2. Backgrounds
    for (final bg in SrdBackgroundsLibrary.allBackgrounds) {
      final view = catalog.findBackground(bg.id.slug);
      expect(view, isNotNull,
          reason: 'findBackground(${bg.id.slug}) returned null');
      expect(view!.slug, bg.id.slug,
          reason: 'findBackground ${bg.id.slug} field=slug');
      expect(view.name, bg.name,
          reason: 'findBackground ${bg.id.slug} field=name');
      expect(view.skillProficiencies, bg.skillProficiencies,
          reason: 'findBackground ${bg.id.slug} field=skillProficiencies');
      expect(view.toolProficiencies, bg.toolProficiencies,
          reason: 'findBackground ${bg.id.slug} field=toolProficiencies');
      final f2014 = SrdBackgroundsLibrary.get2014Feature(bg.id.slug, bg);
      expect(view.feature2014Name, f2014?.name,
          reason: 'findBackground ${bg.id.slug} field=feature2014Name');
      expect(view.feature2014Description, f2014?.description,
          reason:
              'findBackground ${bg.id.slug} field=feature2014Description');
    }
    expect(catalog.findBackground(unknownSlug), isNull,
        reason: 'findBackground unknownSlug should be null');

    // 3. Feats
    for (final feat in SrdFeatsLibrary.allFeats) {
      final view = catalog.findFeat(feat.id.slug);
      expect(view, isNotNull,
          reason: 'findFeat(${feat.id.slug}) returned null');
      expect(view!.grants, feat.grants,
          reason: 'findFeat ${feat.id.slug} field=grants');
    }
    expect(catalog.findFeat(unknownSlug), isNull,
        reason: 'findFeat unknownSlug should be null');

    // 4. Classes & Subclasses (both editions)
    for (final cls in SrdClassesLibrary.allClasses) {
      final view = catalog.findClassDetails(cls.id.slug);
      expect(view, isNotNull,
          reason: 'findClassDetails(${cls.id.slug}) returned null');
      expect(view!.slug, cls.id.slug,
          reason: 'findClassDetails ${cls.id.slug} field=slug');
      expect(view.name, cls.name,
          reason: 'findClassDetails ${cls.id.slug} field=name');
      expect(view.armorProficiencies, cls.armorProficiencies,
          reason:
              'findClassDetails ${cls.id.slug} field=armorProficiencies');
      expect(view.weaponProficiencies, cls.weaponProficiencies,
          reason:
              'findClassDetails ${cls.id.slug} field=weaponProficiencies');
      expect(view.featuresMarkdown, cls.featuresMarkdown,
          reason: 'findClassDetails ${cls.id.slug} field=featuresMarkdown');
      if (cls.customProperties['rawJson'] != null) {
        expect(view.rawJsonEncoded, jsonEncode(cls.customProperties['rawJson']),
            reason: 'findClassDetails ${cls.id.slug} field=rawJsonEncoded');
      } else {
        expect(view.rawJsonEncoded, isNull,
            reason: 'findClassDetails ${cls.id.slug} field=rawJsonEncoded');
      }

      for (final rv in const [RulesetVersion.v2014, RulesetVersion.v2024]) {
        final ed = rv == RulesetVersion.v2014
            ? RulesetEdition.v2014
            : RulesetEdition.v2024;
        for (final sub in cls.subclasses) {
          final resolved = SrdClassesLibrary.findSubclass(
            sub.id.slug,
            classSlug: cls.id.slug,
            displayName: sub.name,
            ruleset: rv,
          );
          final subView = catalog.findSubclass(
            subclassSlug: sub.id.slug,
            classSlug: cls.id.slug,
            displayName: sub.name,
            edition: ed,
          );
          if (resolved == null) {
            expect(subView, isNull,
                reason:
                    'findSubclass ${sub.id.slug} (${rv.name}) expected null');
          } else {
            expect(subView, isNotNull,
                reason:
                    'findSubclass ${sub.id.slug} (${rv.name}) returned null');
            expect(subView!.slug, resolved.id.slug,
                reason: 'findSubclass ${sub.id.slug} (${rv.name}) field=slug');
            expect(subView.name, resolved.name,
                reason: 'findSubclass ${sub.id.slug} (${rv.name}) field=name');
          }
        }
      }
    }
    expect(catalog.findClassDetails(unknownSlug), isNull,
        reason: 'findClassDetails unknownSlug should be null');
    expect(
      catalog.findSubclass(
        subclassSlug: unknownSlug,
        classSlug: unknownSlug,
        edition: RulesetEdition.v2024,
      ),
      isNull,
      reason: 'findSubclass unknownSlug should be null',
    );

    // 5. Feature Options
    for (final opt in SrdFeatureOptions.allOptions) {
      final view = catalog.findFeatureOption(opt.id);
      expect(view, isNotNull,
          reason: 'findFeatureOption(${opt.id}) returned null');
      expect(view!.id, opt.id,
          reason: 'findFeatureOption ${opt.id} field=id');
      expect(view.name, opt.name,
          reason: 'findFeatureOption ${opt.id} field=name');
      expect(view.descriptionMarkdown, opt.descriptionMarkdown,
          reason:
              'findFeatureOption ${opt.id} field=descriptionMarkdown');
    }
    expect(catalog.findFeatureOption(unknownSlug), isNull,
        reason: 'findFeatureOption unknownSlug should be null');

    // 6. Spells
    for (final sp in SpellbookLibrary.allSpells) {
      final view = catalog.findSpell(sp.id.slug);
      expect(view, isNotNull,
          reason: 'findSpell(${sp.id.slug}) returned null');
      expect(view!.slug, sp.id.slug,
          reason: 'findSpell ${sp.id.slug} field=slug');
      expect(view.name, sp.name,
          reason: 'findSpell ${sp.id.slug} field=name');
      expect(view.level, sp.level,
          reason: 'findSpell ${sp.id.slug} field=level');
      expect(view.rules2014.castingTime, sp.rules2014.castingTime,
          reason: 'findSpell ${sp.id.slug} (2014) field=castingTime');
      expect(view.rules2024.castingTime, sp.rules2024.castingTime,
          reason: 'findSpell ${sp.id.slug} (2024) field=castingTime');
    }
    expect(catalog.findSpell(unknownSlug), isNull,
        reason: 'findSpell unknownSlug should be null');
  });
}
