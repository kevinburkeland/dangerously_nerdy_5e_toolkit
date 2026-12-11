@Tags(<String>['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Scans a single Dart source string for roster lookup comparisons that match
/// a character's `.name` against an `id` or `slug`.
List<String> checkNoNameMatchInRosterLookup(String source, String filePath) {
  final violations = <String>[];
  final lines = source.split('\n');
  final patterns = <RegExp>[
    RegExp(r'\bslug\s*==\s*[A-Za-z_][A-Za-z0-9_]*\.name\b'),
    RegExp(r'\b[A-Za-z_][A-Za-z0-9_]*\.name\s*==\s*(?:id|slug|targetSlug|characterId)\b'),
    RegExp(r'\b(?:id|slug|targetSlug|characterId)\s*==\s*[A-Za-z_][A-Za-z0-9_]*\.name\b'),
  ];

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trimLeft().startsWith('//')) continue;
    for (final rx in patterns) {
      if (rx.hasMatch(line)) {
        violations.add('$filePath:${i + 1}: banned name-based roster match: ${line.trim()}');
        break;
      }
    }
  }
  return violations;
}

void main() {
  group('Character roster source bar examples', () {
    test('slug == character.name fails', () {
      const sample = 'if (slug == targetSlug || (slug == character.name)) {}';
      final v = checkNoNameMatchInRosterLookup(sample, 'sample.dart');
      expect(v, isNotEmpty);
    });

    test('c.name == id fails', () {
      const sample = 'return roster.firstWhere((c) => c.id.slug == id || c.name == id);';
      final v = checkNoNameMatchInRosterLookup(sample, 'sample.dart');
      expect(v, isNotEmpty);
    });

    test('id-only match passes', () {
      const sample = 'return roster.firstWhere((c) => c.id.slug == id);';
      final v = checkNoNameMatchInRosterLookup(sample, 'sample.dart');
      expect(v, isEmpty);
    });
  });

  group('Real character roster source bar', () {
    test('roster and active-character storage keys appear only in character_roster_store.dart', () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      final rosterKeyFiles = <String>[];
      final activeKeyFiles = <String>[];

      for (final file in dartFiles) {
        final text = file.readAsStringSync();
        if (text.contains('saved_characters_roster_v1')) {
          rosterKeyFiles.add(file.path);
        }
        if (text.contains('saved_active_character_id_v1')) {
          activeKeyFiles.add(file.path);
        }
      }

      const expectedFile = 'lib/infrastructure/persistence/character_roster_store.dart';
      expect(
        rosterKeyFiles,
        equals(<String>[expectedFile]),
        reason: 'saved_characters_roster_v1 must appear only in $expectedFile; found in $rosterKeyFiles',
      );
      expect(
        activeKeyFiles,
        equals(<String>[expectedFile]),
        reason: 'saved_active_character_id_v1 must appear only in $expectedFile; found in $activeKeyFiles',
      );
    });

    test('lib/infrastructure/ never matches a character name against an id or slug', () {
      final infraDir = Directory('lib/infrastructure');
      expect(infraDir.existsSync(), isTrue);

      final dartFiles = infraDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      final violations = <String>[];
      for (final file in dartFiles) {
        violations.addAll(
          checkNoNameMatchInRosterLookup(file.readAsStringSync(), file.path),
        );
      }

      expect(
        violations,
        isEmpty,
        reason: 'Name-based roster lookup violations:\n${violations.join('\n')}',
      );
    });
  });
}
