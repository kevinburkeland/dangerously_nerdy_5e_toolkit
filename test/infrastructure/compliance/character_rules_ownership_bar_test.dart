import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Scans [files] for forbidden local D&D character-rule class declarations.
List<String> findForbiddenCharacterRuleDeclarations(
  Iterable<File> files,
  String rootPrefix,
) {
  final forbiddenFiles = <String>{
    'lib/application/rules/character_factory.dart',
    'lib/application/rules/skill_trait_resolver.dart',
    'lib/application/rules/character_actions_resolver.dart',
  };
  final classPattern = RegExp(
    r'\b(?:abstract\s+|final\s+|sealed\s+)?class\s+'
    r'(CharacterFactory|Dnd5eCharacterFactory|SkillTraitResolver|'
    r'CharacterActionsResolver|CharacterClassActions)\b',
  );
  final violations = <String>[];
  for (final file in files) {
    final normalized = file.path.replaceAll('\\', '/');
    final rel = normalized.startsWith(rootPrefix)
        ? normalized.substring(rootPrefix.length)
        : normalized;
    if (forbiddenFiles.contains(rel)) {
      violations.add('$rel: moved character-rules file still exists in app lib/');
    }
    final content = file.readAsStringSync();
    for (final match in classPattern.allMatches(content)) {
      violations.add('$rel: declares ${match.group(1)}');
    }
  }
  return violations;
}

void main() {
  group('Fix 5.3 source bar: character rules live in vtt_ruleset_dnd5e', () {
    test('control: scanner catches forbidden local character-rule class', () {
      final tmp = Directory.systemTemp.createTempSync('char_rules_bar_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final fake = File('${tmp.path}/lib/application/rules/character_factory.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('class CharacterFactory {}\n');
      final violations = findForbiddenCharacterRuleDeclarations(
        [fake],
        '${tmp.path}/',
      );
      expect(
        violations,
        containsAll([
          'lib/application/rules/character_factory.dart: moved character-rules file still exists in app lib/',
          'lib/application/rules/character_factory.dart: declares CharacterFactory',
        ]),
      );
    });

    test('real bar: app lib/ has no local CharacterFactory, SkillTraitResolver, or CharacterActionsResolver', () {
      final libDir = Directory('lib');
      final files = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      final violations = findForbiddenCharacterRuleDeclarations(files, '');
      expect(violations, isEmpty);
    });
  });
}
