@Tags(['repo-text'])
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../../support/dart_string_literal_reader.dart';

/// Scans the given content for any occurrence of banned phrases.
List<String> scanForBannedPhrases(String content, {required String filePath}) {
  final bannedPhrases = [
    'event-sourced',
    'encrypted',
    'cryptographic validity',
    'animate objects tracker',
    'LAN multicast',
    'Writer authority is partitioned',
    '_nodeSequenceVectors',
    'UDP health probing',
    'Strict Content Security Policy',
  ];

  final violations = <String>[];
  final seenLinePhrase = <String>{};
  final lines = content.split('\n');

  for (int i = 0; i < lines.length; i++) {
    final line = lines[i];
    final lowerLine = line.toLowerCase();
    for (final phrase in bannedPhrases) {
      if (lowerLine.contains(phrase.toLowerCase())) {
        seenLinePhrase.add('${i + 1}:$phrase');
        violations.add('$filePath:${i + 1} contains banned phrase "$phrase": "$line"');
      }
    }
  }

  if (filePath.endsWith('.dart')) {
    final literals = extractDartStringLiterals(content, filePath: filePath);
    for (final lit in literals) {
      final lowerVal = lit.value.toLowerCase();
      for (final phrase in bannedPhrases) {
        if (lowerVal.contains(phrase.toLowerCase()) &&
            !seenLinePhrase.contains('${lit.lineNumber}:$phrase')) {
          violations.add(
            '$filePath:${lit.lineNumber} contains banned phrase "$phrase" in joined string literal: "${lit.value}"',
          );
        }
      }
    }
  }

  return violations;
}

void main() {
  group('Cold Iron Pass 9 - R12 Documentation & Invariant Closure Tests', () {
    test('asserts absence of banned phrases across lib/, docs/, pubspec.yaml, web assets, README.md, AGENTS.md, and .agents/rules/*.md', () {
      final filesToScan = <File>[];

      // 1. Scan all Dart files in lib/
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue, reason: 'lib/ must exist');
      filesToScan.addAll(
        libDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
      );

      // 2. Scan all Markdown files in docs/
      final docsDir = Directory('docs');
      expect(docsDir.existsSync(), isTrue, reason: 'docs/ must exist');
      filesToScan.addAll(
        docsDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.md')),
      );

      // 3. Scan pubspec.yaml
      final pubspec = File('pubspec.yaml');
      expect(pubspec.existsSync(), isTrue, reason: 'pubspec.yaml must exist');
      filesToScan.add(pubspec);

      // 4. Scan web manifest and index.html
      final webIndex = File('web/index.html');
      expect(webIndex.existsSync(), isTrue, reason: 'web/index.html must exist');
      filesToScan.add(webIndex);
      final webManifest = File('web/manifest.json');
      expect(
        webManifest.existsSync(),
        isTrue,
        reason: 'web/manifest.json must exist',
      );
      filesToScan.add(webManifest);

      // 5. Scan README.md and AGENTS.md
      final readme = File('README.md');
      expect(readme.existsSync(), isTrue, reason: 'README.md must exist');
      filesToScan.add(readme);
      final agents = File('AGENTS.md');
      expect(agents.existsSync(), isTrue, reason: 'AGENTS.md must exist');
      filesToScan.add(agents);

      // 6. Scan .agents/rules/*.md
      final rulesDir = Directory('.agents/rules');
      expect(rulesDir.existsSync(), isTrue, reason: '.agents/rules must exist');
      filesToScan.addAll(
        rulesDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.md')),
      );

      expect(filesToScan, isNotEmpty, reason: 'Expected to find files to scan');

      final allViolations = <String>[];
      for (final file in filesToScan) {
        final content = file.readAsStringSync();
        final violations = scanForBannedPhrases(content, filePath: file.path);
        allViolations.addAll(violations);
      }

      expect(
        allViolations,
        isEmpty,
        reason: 'Found banned phrase violations:\n${allViolations.join('\n')}',
      );
    });

    test('negative case: scanForBannedPhrases detects each banned phrase', () {
      const sample = '''
Line 1: Normal system architecture.
Line 2: Network state is event-sourced and replicated.
Line 3: Payload is encrypted using AES.
Line 4: Verified cryptographic validity.
Line 5: Launch Animate Objects tracker app.
Line 6: Discovered via LAN multicast in network.
Line 7: Writer authority is partitioned across nodes.
Line 8: Vectors stored in _nodeSequenceVectors field.
Line 9: Using UDP health probing on sockets.
Line 10: Strict Content Security Policy configured.
''';

      final violations = scanForBannedPhrases(sample, filePath: 'sample.txt');
      expect(violations.length, 9);
      expect(violations[0], contains('event-sourced'));
      expect(violations[1], contains('encrypted'));
      expect(violations[2], contains('cryptographic validity'));
      expect(violations[3], contains('animate objects tracker'));
      expect(violations[4], contains('LAN multicast'));
      expect(violations[5], contains('Writer authority is partitioned'));
      expect(violations[6], contains('_nodeSequenceVectors'));
      expect(violations[7], contains('UDP health probing'));
      expect(violations[8], contains('Strict Content Security Policy'));
    });

    test('storage durability coordinator comment references checksum integrity', () {
      final file = File('lib/application/storage/storage_durability_coordinator.dart');
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(content, contains('checksum integrity is already verified'));
      expect(content, isNot(contains('cryptographic validity')));
    });

    test('docs/ARCHITECTURE.md contains Trust model as built section and required keywords', () {
      final file = File('docs/ARCHITECTURE.md');
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(content, contains('## Trust model as built'));

      final trustSection = content.split('## Trust model as built').last;
      expect(trustSection, contains('room code'));
      expect(trustSection, contains('SHA-256'));
      expect(trustSection, contains('not authorised'));
      expect(trustSection, contains('App Check'));
    });

    test('control: scanForBannedPhrases joins adjacent string literals in Dart files', () {
      const sameLine = "final a = 'data is encryp' 'ted in transit.';\n";
      final v1 = scanForBannedPhrases(sameLine, filePath: 'sample.dart');
      expect(v1, hasLength(1));
      expect(v1.first, contains('sample.dart:1'));
      expect(v1.first, contains('encrypted'));

      const acrossLines =
          "final a = 'ok';\nfinal b = 'data is encryp'\n    'ted in transit.';\n";
      final v2 = scanForBannedPhrases(acrossLines, filePath: 'sample2.dart');
      expect(v2, hasLength(1));
      expect(v2.first, contains('sample2.dart:2'));
      expect(v2.first, contains('encrypted'));

      const inComment = "// 'data is encryp' 'ted in transit.'\n";
      final v3 = scanForBannedPhrases(inComment, filePath: 'comment.dart');
      expect(v3, isEmpty);

      const listElements = "const xs = ['data is encryp', 'ted in transit.'];\n";
      final v4 = scanForBannedPhrases(listElements, filePath: 'list.dart');
      expect(v4, isEmpty);
    });
  });
}
