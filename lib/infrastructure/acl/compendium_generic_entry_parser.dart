import 'package:vtt_engine_core/simulation/combat_rider.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import '../../domain/models/domain/homebrew_extended_entities.dart';
import '../../services/ingestion/stat_block_acl_parser.dart';
import 'entry_tag_transformer.dart';

/// Anti-Corruption Layer (ACL) dedicated transformer for Community Compendium and Homebrew Optional Features, Rewards, Tables, Hazards, and Conditions.
class CompendiumGenericEntryParser {
  final EntryTagTransformer transformer;

  CompendiumGenericEntryParser({EntryTagTransformer? transformer})
      : transformer = transformer ?? EntryTagTransformer();

  /// Transforms a raw community compendium or homebrew generic JSON entry into a strongly-typed [HomebrewCompendiumEntry].
  HomebrewCompendiumEntry parseGenericEntry(
    Map<String, dynamic> raw, {
    String defaultCategory = 'Custom',
    RulesetVersion? forceRuleset,
  }) {
    final rawName = raw['name'];
    final rawCaption = raw['caption'];
    String name;
    if (rawName is String && rawName.trim().isNotEmpty) {
      name = rawName.trim();
    } else if (rawCaption is String && rawCaption.trim().isNotEmpty) {
      name = rawCaption.trim();
    } else {
      name = 'Unnamed Entry';
    }
    final slug = _slugify(name);
    final source = raw['source']?.toString().toUpperCase() ?? 'HOMEBREW';
    final ruleset = forceRuleset ?? _mapSourceToRuleset(source);

    final nameLower = name.toLowerCase();
    final rawCat = (raw['category'] ??
            raw['entityType'] ??
            (raw['customProperties'] is Map
                ? (raw['customProperties'] as Map)['entityType']
                : null) ??
            raw['type'] ??
            defaultCategory)
        .toString()
        .toLowerCase();
    String category = defaultCategory;
    if (nameLower.startsWith('pact of the') ||
        nameLower.contains('pact boon')) {
      category = 'Pact Boon';
    } else if (raw['featureType'] != null) {
      category = _decodeFeatureType(raw['featureType']);
    } else if (rawCat.contains('table') ||
        raw['rows'] != null ||
        raw['colLabels'] != null) {
      category = 'Table';
    } else if (rawCat.contains('deity') || raw.containsKey('pantheon')) {
      category = 'Deity';
    } else if (rawCat.contains('vehicle') ||
        raw.containsKey('upgradeType') ||
        raw.containsKey('vehicleType')) {
      category = 'Vehicle';
    } else if (rawCat.contains('trap') || raw.containsKey('trapType')) {
      category = 'Trap';
    } else if (rawCat.contains('hazard') || raw.containsKey('hazardType')) {
      category = 'Hazard';
    } else if (rawCat.contains('reward') ||
        rawCat.contains('boon') ||
        rawCat.contains('cult')) {
      category = 'Reward';
    } else if (rawCat.contains('charm')) {
      category = 'Charm';
    } else if (rawCat.contains('condition') || rawCat.contains('status')) {
      category = 'Condition';
    } else if (rawCat.contains('disease')) {
      category = 'Disease';
    } else if (rawCat.contains('action')) {
      category = 'Action';
    } else if (rawCat.contains('infusion')) {
      category = 'Infusion';
    } else if (rawCat.contains('charoption') ||
        rawCat.contains('optionalfeature')) {
      category = 'Character Option';
    } else if (rawCat.contains('psionic')) {
      category = 'Psionic';
    } else if (rawCat.contains('language') || rawCat.contains('script')) {
      category = 'Language';
    } else if (rawCat.contains('sense')) {
      category = 'Sense';
    } else if (rawCat.contains('skill')) {
      category = 'Skill';
    } else if (rawCat.contains('deck') || rawCat.contains('card')) {
      category = 'Deck';
    } else if (rawCat.contains('monsterfeature') ||
        rawCat.contains('monster feature') ||
        rawCat.contains('monster trait') ||
        rawCat == 'trait' ||
        rawCat == 'traits' ||
        defaultCategory == 'Monster Feature') {
      category = 'Monster Feature';
    } else if (raw['category'] != null &&
        raw['category'].toString().isNotEmpty) {
      category = _cleanCategoryString(raw['category'].toString());
    } else if (raw['entityType'] != null &&
        raw['entityType'].toString().isNotEmpty) {
      category = _cleanCategoryString(raw['entityType'].toString());
    } else if (raw['type'] != null && raw['type'].toString().isNotEmpty) {
      category = _cleanCategoryString(raw['type'].toString());
    }

    final parsedEntries = transformer.transformEntries(
      raw['entries'] ?? raw['entry'],
      defaultRuleset: ruleset,
    );

    String desc = parsedEntries.markdown;

    // Render rollable table markdown if raw table data is present
    if (desc.isEmpty && raw['rows'] is List) {
      final rows = raw['rows'] as List;
      final colLabels =
          raw['colLabels'] is List ? (raw['colLabels'] as List) : [];
      if (rows.isNotEmpty) {
        final buffer = StringBuffer();
        if (colLabels.isNotEmpty) {
          final processedCols = colLabels.map((c) {
            final text = transformer
                .transformEntries(
                    c is Map
                        ? (c['entry'] ?? c['entries'] ?? c.toString())
                        : c.toString(),
                    defaultRuleset: ruleset)
                .markdown;
            return text.replaceAll('\n', ' ').replaceAll('|', '\\|');
          }).toList();
          buffer.writeln('| ${processedCols.join(' | ')} |');
          buffer.writeln('| ${processedCols.map((_) => ':---').join(' | ')} |');
        } else {
          final colCount =
              (rows.first is List) ? (rows.first as List).length : 1;
          buffer.writeln(
              '| ${List.generate(colCount, (i) => 'Col ${i + 1}').join(' | ')} |');
          buffer.writeln(
              '| ${List.generate(colCount, (_) => ':---').join(' | ')} |');
        }
        for (final r in rows) {
          if (r is List) {
            final processedRow = r.map((c) {
              final cellContent = c is Map
                  ? (c['entry'] ?? c['entries'] ?? c['roll'] ?? c.toString())
                  : c.toString();
              final cellText = transformer
                  .transformEntries(cellContent, defaultRuleset: ruleset)
                  .markdown;
              return cellText.replaceAll('\n', ' ').replaceAll('|', '\\|');
            }).join(' | ');
            buffer.writeln('| $processedRow |');
          } else {
            final cellText = transformer
                .transformEntries(r.toString(), defaultRuleset: ruleset)
                .markdown
                .replaceAll('\n', ' ')
                .replaceAll('|', '\\|');
            buffer.writeln('| $cellText |');
          }
        }
        desc = buffer.toString().trim();
      }
    }

    // Render deity metadata header
    if (category == 'Deity' || raw.containsKey('pantheon')) {
      category = 'Deity';
      final parts = <String>[];
      if (raw['pantheon'] != null)
        parts.add('**Pantheon:** ${raw['pantheon']}');
      if (raw['alignment'] != null) {
        final align = raw['alignment'] is List
            ? (raw['alignment'] as List).join('')
            : raw['alignment'].toString();
        parts.add('**Alignment:** $align');
      }
      if (raw['domains'] != null) {
        final doms = raw['domains'] is List
            ? (raw['domains'] as List).join(', ')
            : raw['domains'].toString();
        parts.add('**Domains:** $doms');
      }
      if (raw['symbol'] != null) parts.add('**Symbol:** ${raw['symbol']}');
      if (parts.isNotEmpty) {
        desc = desc.isNotEmpty
            ? '${parts.join(' | ')}\n\n$desc'
            : parts.join(' | ');
      }
    }

    // Capture auxiliary fields for 0% data loss
    final customProperties = <String, dynamic>{};
    raw.forEach((key, value) {
      if (key != 'name' && key != 'entries' && key != 'source') {
        customProperties[key] = value;
      }
    });

    // Check monster features against internal parser (ACL), strictly favoring internal parser on discrepancy
    if (category == 'Monster Feature' || defaultCategory == 'Monster Feature') {
      final aclFeature = StatBlockAclParser.parseMonsterFeature(name, desc);
      if (aclFeature.riders.isNotEmpty) {
        customProperties['riders'] = aclFeature.riders
            .map((r) => switch (r) {
                  ConditionRider c => {
                      'type': 'condition',
                      'condition': c.condition is Enum
                          ? (c.condition as Enum).name
                          : c.condition.toString(),
                      'requiresSave': c.requiresSave,
                      if (c.saveDc != null) 'saveDc': c.saveDc,
                      if (c.saveAttributeKey != null)
                        'saveAbility': c.saveAttributeKey,
                    },
                  AttributeDrainRider a => {
                      'type': 'attributeDrain',
                      'targetAbility': a.targetAttributeKey,
                      'diceCount': a.diceCount,
                      'diceSides': a.diceSides,
                      'flatBonus': a.flatBonus,
                      'deathAtZero': a.deathAtZero,
                    },
                  MaxHpReductionRider m => {
                      'type': 'maxHpReduction',
                      'reductionEqualsDamage': m.reductionEqualsDamage,
                      'flatReduction': m.flatReduction,
                      'deathAtZero': m.deathAtZero,
                    },
                  ForcedMovementRider f => {
                      'type': 'forcedMovement',
                      'pullDistanceFeet': f.pullDistanceFeet,
                      'toMeleeReach': f.toMeleeReach,
                    },
                  HealingSupressionRider h => {
                      'type': 'healingSuppression',
                      'durationSeconds': h.duration.inSeconds,
                      'cureViaRemoveCurse': h.cureViaRemoveCurse,
                    },
                  PeriodicDamageRider p => {
                      'type': 'periodicDamage',
                      'diceCount': p.diceCount,
                      'diceSides': p.diceSides,
                      'flatBonus': p.flatBonus,
                      'damageType': p.damageType,
                      'onTurnStart': p.onTurnStart,
                    },
                })
            .toList();
      }
      if (aclFeature.canFly) customProperties['canFly'] = true;
      if (aclFeature.hasHover) customProperties['hasHover'] = true;
      if (aclFeature.canSwim) customProperties['canSwim'] = true;
      if (aclFeature.canBurrow) customProperties['canBurrow'] = true;
      if (aclFeature.canClimb) customProperties['canClimb'] = true;
      if (aclFeature.hasEvasion) customProperties['hasEvasion'] = true;
      if (aclFeature.hasFlyby) customProperties['hasFlyby'] = true;
      if (aclFeature.hasNimbleEscape)
        customProperties['hasNimbleEscape'] = true;
      if (aclFeature.hasPackTactics) customProperties['hasPackTactics'] = true;
      if (aclFeature.maxReachFt > 5)
        customProperties['maxReachFt'] = aclFeature.maxReachFt;
      if (aclFeature.spellSaveDc != null)
        customProperties['spellSaveDc'] = aclFeature.spellSaveDc;
      if (aclFeature.spellAttackBonus != null)
        customProperties['spellAttackBonus'] = aclFeature.spellAttackBonus;
    }

    if (customProperties['rows'] is List) {
      customProperties['rows'] = (customProperties['rows'] as List).map((row) {
        if (row is List) {
          return row.map((cell) {
            if (cell is String) {
              return transformer
                  .transformEntries(cell, defaultRuleset: ruleset)
                  .markdown
                  .replaceAll('\n', ' ')
                  .trim();
            }
            return cell;
          }).toList();
        }
        return row;
      }).toList();
    }
    if (customProperties['colLabels'] is List) {
      customProperties['colLabels'] =
          (customProperties['colLabels'] as List).map((col) {
        if (col is String) {
          return transformer
              .transformEntries(col, defaultRuleset: ruleset)
              .markdown
              .replaceAll('\n', ' ')
              .trim();
        }
        return col;
      }).toList();
    }

    return HomebrewCompendiumEntry(
      id: EntityId(slug: slug, ruleset: ruleset),
      name: name,
      category: category,
      descriptionMarkdown: desc,
      customProperties: customProperties,
    );
  }

  String _decodeFeatureType(dynamic ftData) {
    final str = (ftData is List ? ftData.join(', ') : ftData.toString())
        .toUpperCase()
        .trim();
    if (str.contains('MV') || str.contains('MANEUVER') || str.contains('BM')) {
      return 'Maneuver';
    }
    if (str.contains('EI') || str.contains('INVOCATION')) {
      return 'Eldritch Invocation';
    }
    if (str.contains('AI') || str.contains('INF') || str.contains('INFUSION')) {
      return 'Infusion';
    }
    if (str.contains('AS') || str.contains('ARCANE SHOT')) {
      return 'Arcane Shot';
    }
    if (str.contains('ED') || str.contains('ELEMENTAL DISCIPLINE')) {
      return 'Elemental Discipline';
    }
    if (str.contains('MM') || str.contains('METAMAGIC')) {
      return 'Metamagic';
    }
    if (str.contains('RN') || str.contains('RUNE')) {
      return 'Rune';
    }
    if (str.contains('FS') || str.contains('FIGHTING STYLE')) {
      return 'Fighting Style';
    }
    if (str.contains('PB') || str.contains('PACT BOON')) {
      return 'Pact Boon';
    }
    return _cleanCategoryString(ftData.toString());
  }

  String _cleanCategoryString(String cat) {
    var c = cat.trim();
    if (c.startsWith('[') && c.endsWith(']')) {
      c = c.substring(1, c.length - 1).trim();
    }
    if (c.startsWith("'") && c.endsWith("'")) {
      c = c.substring(1, c.length - 1).trim();
    }
    if (c.startsWith('"') && c.endsWith('"')) {
      c = c.substring(1, c.length - 1).trim();
    }
    // Check if inner content is a code like MV:B
    final upper = c.toUpperCase();
    if (upper.contains('MV') ||
        upper.contains('MANEUVER') ||
        upper.contains('BM')) {
      return 'Maneuver';
    }
    if (upper.contains('EI') || upper.contains('INVOCATION')) {
      return 'Eldritch Invocation';
    }
    if (upper.contains('AI') ||
        upper.contains('INF') ||
        upper.contains('INFUSION')) {
      return 'Infusion';
    }
    if (upper.contains('AS') || upper.contains('ARCANE SHOT')) {
      return 'Arcane Shot';
    }
    if (upper.contains('ED') || upper.contains('ELEMENTAL DISCIPLINE')) {
      return 'Elemental Discipline';
    }
    if (upper.contains('MM') || upper.contains('METAMAGIC')) {
      return 'Metamagic';
    }
    if (upper.contains('RN') || upper.contains('RUNE')) {
      return 'Rune';
    }
    if (upper.contains('FS') || upper.contains('FIGHTING STYLE')) {
      return 'Fighting Style';
    }
    if (upper.contains('PB') || upper.contains('PACT BOON')) {
      return 'Pact Boon';
    }
    return c.isNotEmpty ? c : 'Custom';
  }

  String _slugify(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r"['’]"), '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  RulesetVersion _mapSourceToRuleset(String? source) {
    if (source == null || source.isEmpty) return RulesetVersion.homebrew;
    final s = source.toUpperCase();
    if (s.contains('XPHB') || s.contains('SRD52') || s.contains('2024')) {
      return RulesetVersion.v2024;
    }
    if (s.contains('PHB') || s.contains('SRD') || s.contains('2014')) {
      return RulesetVersion.v2014;
    }
    return RulesetVersion.homebrew;
  }
}
