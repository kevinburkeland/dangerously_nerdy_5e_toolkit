import 'dart:convert';

import 'package:vtt_engine_core/simulation/combat_rider.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/homebrew_extended_entities.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_backgrounds_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_classes_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_equipment_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_feats_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_species_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/magic_items/magic_item_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/monster_codex_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/subclass_spells_library.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/spellbook_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/ingestion/stat_block_acl_parser.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/acl/compendium_pipe_parser.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/animated_object.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/modules/dnd5e/dnd_5e_animated_object_adapter.dart';

/// Concrete production implementation of [Dnd5eCatalog] delegating ruleset
/// queries and AST extractions to the application compendiums and parsers.
class AppDnd5eCatalog implements Dnd5eCatalog {
  const AppDnd5eCatalog();

  @override
  CharacterClass? findClass(String slug) => SrdClassesLibrary.findBySlug(slug);

  @override
  CatalogFeat? findFeat(String slug) {
    final feat = SrdFeatsLibrary.findBySlug(slug);
    if (feat == null) return null;
    final rawJson = feat.customProperties['rawJson'];
    List<String> extractList(String key) {
      final raw = feat.customProperties[key] ??
          (rawJson is Map ? rawJson[key] : null);
      if (raw is! List) return const [];
      final out = <String>[];
      for (final entry in raw) {
        if (entry is String && entry.trim().isNotEmpty) {
          out.add(entry.trim());
        } else if (entry is Map) {
          entry.forEach((k, v) {
            if (v == true || v == 1) {
              final s = k.toString().trim();
              if (s != 'any' && s != 'anyArtisansTool' && s.isNotEmpty) {
                out.add(s);
              }
            }
          });
        }
      }
      return out;
    }

    return CatalogFeat(
      grants: feat.grants,
      toolProficiencies: extractList('toolProficiencies'),
      armorProficiencies: extractList('armorProficiencies'),
      weaponProficiencies: extractList('weaponProficiencies'),
    );
  }

  @override
  CatalogMagicItem? findMagicItem(String idOrName) {
    final normalizedId =
        SrdEquipmentLibrary.normalizeLegacyBundledItemId(idOrName);
    final item = MagicItemLibrary.findById(normalizedId) ??
        MagicItemLibrary.findById('item_$normalizedId') ??
        MagicItemLibrary.findByName(idOrName);
    if (item == null) return null;
    return CatalogMagicItem(
      categoryName: item.category.name,
      tags: item.tags,
      summary2024: item.rules2024.summary,
      summary2014: item.rules2014.summary,
    );
  }

  @override
  MonsterStatBlock? findMonsterStatBlockByName(String name) {
    return MonsterCodexLibrary.getMonsterByName(name)?.sourceStatBlock;
  }

  @override
  List<String> getAlwaysPreparedSpells({
    required String classSlug,
    String? subclassSlug,
    required int classLevel,
    required RulesetEdition edition,
  }) {
    return SubclassSpellsLibrary.getAlwaysPreparedSpellsForLevel(
      classSlug: classSlug,
      subclassSlug: subclassSlug,
      classLevel: classLevel,
      edition: edition == RulesetEdition.v2024
          ? DmRulesEdition.dnd2024
          : DmRulesEdition.dnd2014,
    ).map((s) => s.name).toList();
  }

  @override
  int? getSpellLevel(String slug) {
    return SpellbookLibrary.getSpellById(slug)?.level;
  }

  @override
  List<CombatEffectRider> extractRiders(String markdown) {
    return StatBlockAclParser.extractRiders(markdown);
  }

  static void _validateAddSpellsDataShape(Object? addSpellsData) {
    if (addSpellsData == null ||
        addSpellsData is String ||
        addSpellsData is List ||
        addSpellsData is Map) {
      return;
    }
    throw ArgumentError.value(
      addSpellsData,
      'addSpellsData',
      'Unsupported spell data shape: ${addSpellsData.runtimeType} '
          '(expected null, String, List, or Map)',
    );
  }

  @override
  Map<String, bool> extractSpellDescriptors(Object? addSpellsData) {
    _validateAddSpellsDataShape(addSpellsData);
    return CompendiumPipeParser.extractSpellDescriptors(addSpellsData);
  }

  @override
  Set<String> extractSpellNames(Object? addSpellsData) {
    _validateAddSpellsDataShape(addSpellsData);
    return CompendiumPipeParser.extractSpellNames(addSpellsData);
  }

  @override
  List<FeatureGrant> extractBonusSpells(
    Object? addSpellsData,
    String ownerPrefix,
    String ownerSlug,
  ) {
    _validateAddSpellsDataShape(addSpellsData);
    return CompendiumPipeParser.extractBonusSpells(
      addSpellsData,
      ownerPrefix,
      ownerSlug,
    );
  }

  static List<String> _extractSkillProfKeys(Map<String, dynamic> customProps) {
    final raw = customProps['skillProficiencies'];
    if (raw is! List) return const [];
    final out = <String>[];
    for (final entry in raw) {
      if (entry is Map) {
        for (final k in entry.keys) {
          out.add(k.toString());
        }
      }
    }
    return out;
  }

  static List<CatalogInnateSpellGrant> _extractInnateSpellGrants(
      Map<String, dynamic> customProps) {
    final rawAddSpells =
        customProps['additionalSpells'] ?? customProps['spells'];
    if (rawAddSpells is! List) return const [];
    final out = <CatalogInnateSpellGrant>[];
    for (final entry in rawAddSpells) {
      if (entry is! Map) continue;
      for (final sectionKey in const [
        'innate',
        'known',
        'prepared',
        'expanded',
      ]) {
        final section = entry[sectionKey];
        if (section is! Map) continue;
        section.forEach((lvlKey, spellList) {
          var reqLevel = 1;
          final lvlStr = lvlKey.toString().toLowerCase().trim();
          if (sectionKey == 'expanded') {
            if (lvlStr == 's1' || lvlStr == '1' || lvlStr == '_') {
              reqLevel = 1;
            } else if (lvlStr == 's2' || lvlStr == '2') {
              reqLevel = 3;
            } else if (lvlStr == 's3' || lvlStr == '3') {
              reqLevel = 5;
            } else if (lvlStr == 's4' || lvlStr == '4') {
              reqLevel = 7;
            } else if (lvlStr == 's5' || lvlStr == '5') {
              reqLevel = 9;
            } else {
              reqLevel =
                  int.tryParse(lvlStr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
            }
          } else if (lvlStr != '_') {
            reqLevel =
                int.tryParse(lvlStr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
          }

          void addItems(Object? listOrMap) {
            if (listOrMap is List) {
              for (final item in listOrMap) {
                final str = item.toString().trim();
                final isCantripRaw = str.contains('#c') ||
                    lvlStr == '_' ||
                    lvlStr == '0' ||
                    lvlStr == 's0';
                final cleanName =
                    str.replaceAll('#c', '').split('|').first.trim();
                final cleanSlug = cleanName
                    .toLowerCase()
                    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
                    .replaceAll(RegExp(r'^-+|-+$'), '');
                if (cleanSlug.isEmpty) continue;
                out.add(CatalogInnateSpellGrant(
                  spellSlug: cleanSlug,
                  spellName: cleanName,
                  minCharacterLevel: isCantripRaw ? 1 : reqLevel,
                  isCantrip: isCantripRaw,
                ));
              }
            } else if (listOrMap is Map) {
              for (final val in listOrMap.values) {
                addItems(val);
              }
            }
          }

          addItems(spellList);
        });
      }
    }
    return out;
  }

  static CatalogSubrace _toCatalogSubrace(Subrace sub) => CatalogSubrace(
        slug: sub.id.slug,
        name: sub.name,
        speed: sub.speed,
        darkvision: sub.darkvision,
        traitsMarkdown: sub.traitsMarkdown,
        grants: sub.grants,
        skillProficiencies: _extractSkillProfKeys(sub.customProperties),
        innateSpellGrants: _extractInnateSpellGrants(sub.customProperties),
      );

  @override
  CatalogSpecies? findSpecies(String slug) {
    final race = SrdSpeciesLibrary.findBySlug(slug);
    if (race == null) return null;
    return CatalogSpecies(
      slug: race.id.slug,
      name: race.name,
      speed: race.speed,
      traitsMarkdown: race.traitsMarkdown,
      hasDarkvision: race.customProperties['hasDarkvision'] == true,
      darkvisionFeet:
          (race.customProperties['darkvisionFeet'] as num?)?.toInt(),
      grants: race.grants,
      skillProficiencies: _extractSkillProfKeys(race.customProperties),
      innateSpellGrants: _extractInnateSpellGrants(race.customProperties),
      subraces: race.subraces.map(_toCatalogSubrace).toList(),
    );
  }

  @override
  CatalogSubrace? findSubrace(String slug) {
    if (slug.endsWith('f')) return null;
    final sub = SrdSpeciesLibrary.findSubraceBySlug(slug);
    if (sub == null) return null;
    return _toCatalogSubrace(sub);
  }

  @override
  CatalogBackground? findBackground(String slug) {
    final bg = SrdBackgroundsLibrary.findBySlug(slug);
    if (bg == null) return null;
    final rawEquip = bg.customProperties['startingEquipment'] ??
        SrdBackgroundsLibrary.extractStartingEquipment(slug);
    final equip = <String>[];
    if (rawEquip is List) {
      for (final item in rawEquip) {
        if (item is String && item.isNotEmpty) {
          equip.add(item);
        } else if (item is Map) {
          final name =
              (item['item'] ?? item['name'] ?? item['slug'] ?? '').toString();
          if (name.isNotEmpty) equip.add(name);
        }
      }
    }
    final f2014 = SrdBackgroundsLibrary.get2014Feature(slug, bg);
    final fName = f2014?.name ?? bg.customProperties['feature']?.toString();
    final fDesc = f2014?.description ??
        bg.customProperties['featureDescription']?.toString();
    return CatalogBackground(
      slug: bg.id.slug,
      name: bg.name,
      skillProficiencies: bg.skillProficiencies,
      toolProficiencies: bg.toolProficiencies,
      startingEquipment: equip,
      feature2014Name: fName,
      feature2014Description: fDesc,
    );
  }

  @override
  CatalogClassDetails? findClassDetails(String slug, {String? displayName}) {
    final srdClass = SrdClassesLibrary.findBySlug(slug) ??
        (displayName != null
            ? SrdClassesLibrary.allClasses
                .where((c) =>
                    c.id.slug == slug ||
                    c.name.toLowerCase() == displayName.toLowerCase())
                .firstOrNull
            : null);
    if (srdClass == null) return null;
    final rawJson = srdClass.customProperties['rawJson'];
    return CatalogClassDetails(
      slug: srdClass.id.slug,
      name: srdClass.name,
      armorProficiencies: srdClass.armorProficiencies,
      weaponProficiencies: srdClass.weaponProficiencies,
      featuresMarkdown: srdClass.featuresMarkdown,
      rawJsonEncoded: rawJson != null ? jsonEncode(rawJson) : null,
    );
  }

  @override
  CatalogSubclass? findSubclass({
    required String subclassSlug,
    required String classSlug,
    String? displayName,
    required RulesetEdition edition,
  }) {
    final rv = edition == RulesetEdition.v2014
        ? RulesetVersion.v2014
        : RulesetVersion.v2024;
    final resolved = SrdClassesLibrary.findSubclass(
      subclassSlug,
      classSlug: classSlug,
      displayName: displayName,
      ruleset: rv,
    );
    if (resolved == null) return null;
    var md = resolved.featuresMarkdown;
    if (md.isEmpty || md.contains('Granted at level')) {
      final stitched = SrdClassesLibrary.buildFeaturesMarkdownForSubclass(
        resolved,
        ruleset: rv,
      );
      if (stitched.isNotEmpty) md = stitched;
    }
    final rawJson = resolved.customProperties['rawJson'];
    return CatalogSubclass(
      slug: resolved.id.slug,
      name: resolved.name,
      featuresMarkdown: md,
      rawJsonEncoded: rawJson != null ? jsonEncode(rawJson) : null,
    );
  }

  @override
  CatalogFeatureOption? findFeatureOption(String idOrName) {
    final opt = SrdFeatureOptions.allOptions
        .where((o) =>
            o.id == idOrName ||
            o.id == idOrName.replaceAll('-', '_') ||
            o.name.toLowerCase() == idOrName.toLowerCase())
        .firstOrNull;
    if (opt == null) return null;
    return CatalogFeatureOption(
      id: opt.id,
      name: opt.name,
      descriptionMarkdown: opt.descriptionMarkdown,
    );
  }

  @override
  CatalogSpell? findSpell(String slug) {
    final sp = SpellbookLibrary.getSpellById(slug);
    if (sp == null) return null;
    CatalogSpellRules mapRules(SpellEditionDetails r) => CatalogSpellRules(
          castingTime: r.castingTime,
          rollFormula: r.rollFormula,
          damageOrHealType: r.damageOrHealType,
          range: r.range,
          description: r.description,
        );
    return CatalogSpell(
      slug: sp.id.slug,
      name: sp.name,
      level: sp.level,
      schoolDisplayName: sp.resolvedSchool.displayName,
      rules2014: mapRules(sp.rules2014),
      rules2024: mapRules(sp.rules2024),
    );
  }
}

/// Installs the production ruleset catalog and shared engine adapters.
void installRulesetCatalog() {
  Dnd5eRuleset.install(const AppDnd5eCatalog());
  AnimatedObjectStats.defaultProvider = Dnd5eAnimatedObjectAdapter.getStats;
}
