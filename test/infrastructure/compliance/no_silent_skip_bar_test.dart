@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _kSelfPath =
    'test/infrastructure/compliance/no_silent_skip_bar_test.dart';

/// Scans a single Dart compliance test file for silent-skip `existsSync()`
/// patterns and returns human-readable violation strings (`<path>:<line>: ...`).
List<String> scanNoSilentSkipViolations(String filePath, String source) {
  final violations = <String>[];
  final lines = source.split('\n');

  final positiveGuardPattern = RegExp(
    r'^\s*(?:else\s+)?if\s*\(\s*[^)!]*\.existsSync\(\)\s*\)',
  );
  final negativeGuardPattern = RegExp(
    r'^\s*(?:else\s+)?if\s*\([^)]*![^)]*\.existsSync\(\)[^)]*\)',
  );
  final ternaryPattern = RegExp(r'\.existsSync\(\)\s*\?');
  final silentReturnOrContinuePattern = RegExp(
    r'''^\s*(?:continue;|return;|return\s+(?:const\s+)?(?:\[\s*\]|\{\s*\}|<[^>]+>\[\s*\]|<[^>]+>\{\s*\}|null|''|"");)''',
  );
  final failOrThrowPattern = RegExp(
    r'\b(?:fail|throw)\s*[\(\s]|\b(?:brokenLinks|errors|violations|failures|missing|problems)\s*\.\s*add\s*\(',
  );

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].replaceAll('\r', '');
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('//')) continue;
    if (!line.contains('existsSync()')) continue;

    final lineNum = i + 1;

    // Allowed: inside expect(...) on this line or immediately preceded by expect(
    if (RegExp(r'\bexpect\s*\(').hasMatch(line)) continue;
    if (i > 0 && RegExp(r'\bexpect\s*\(\s*$').hasMatch(lines[i - 1])) continue;

    // Banned: ternary picking between paths/branches by existsSync() (same line or next line)
    final nextNonEmpty = (i + 1 < lines.length) ? lines[i + 1].trim() : '';
    if (ternaryPattern.hasMatch(line) ||
        (RegExp(r'\.existsSync\(\)\s*$').hasMatch(line) &&
            nextNonEmpty.startsWith('?'))) {
      violations.add(
        '$filePath:$lineNum: ternary branching on existsSync() is forbidden: $trimmed',
      );
      continue;
    }

    // Banned: positive guard `if (x.existsSync())` whose body does not fail/throw/record a problem
    if (positiveGuardPattern.hasMatch(line)) {
      final snippetEnd = (i + 4 < lines.length) ? i + 4 : lines.length;
      final bodySnippet = lines.sublist(i + 1, snippetEnd).join('\n');
      if (!failOrThrowPattern.hasMatch(bodySnippet)) {
        violations.add(
          '$filePath:$lineNum: positive existsSync() guard silently skips when missing: $trimmed',
        );
      }
      continue;
    }

    // Banned: negative guard `if (!x.existsSync())` that silently continues or returns empty/void/null
    if (negativeGuardPattern.hasMatch(line)) {
      // Single-line form: `if (!x.existsSync()) continue;` or `return ...;`
      final afterParenIdx = line.lastIndexOf(')');
      final trailing = afterParenIdx >= 0
          ? line.substring(afterParenIdx + 1).trim()
          : '';
      if (trailing.isNotEmpty && !trailing.startsWith('{')) {
        if (silentReturnOrContinuePattern.hasMatch(trailing)) {
          violations.add(
            '$filePath:$lineNum: negative existsSync() guard silently skips: $trimmed',
          );
        }
        continue;
      }

      // Block form: inspect statements inside `{ ... }`
      final blockLines = <String>[];
      for (var j = i + 1; j < lines.length && j <= i + 8; j++) {
        final b = lines[j].trim();
        if (b.isEmpty || b.startsWith('//')) continue;
        if (b == '}') break;
        blockLines.add(b);
      }
      final blockText = blockLines.join('\n');
      if (blockLines.isNotEmpty &&
          !failOrThrowPattern.hasMatch(blockText) &&
          silentReturnOrContinuePattern.hasMatch(blockLines.first)) {
        violations.add(
          '$filePath:$lineNum: negative existsSync() block silently skips: $trimmed',
        );
      } else if (blockLines.isNotEmpty &&
          !failOrThrowPattern.hasMatch(blockText) &&
          blockText.contains('existsSync()')) {
        violations.add(
          '$filePath:$lineNum: negative existsSync() block silently falls back: $trimmed',
        );
      }
    }
  }

  return violations;
}

void main() {
  group('No silent-skip existsSync() bar examples', () {
    test('fails on positive guard if (file.existsSync()) { ... }', () {
      const src = '''
void check() {
  if (file.existsSync()) {
    expect(file.readAsStringSync(), isNotEmpty);
  }
}
''';
      final hits = scanNoSilentSkipViolations('example_test.dart', src);
      expect(hits, isNotEmpty);
      expect(hits.first, contains('example_test.dart:2:'));
    });

    test('fails on negative silent continue and return empty forms', () {
      const src = '''
List<String> collect() {
  if (!dir.existsSync()) return const [];
  if (!other.existsSync()) return [];
  for (final f in files) {
    if (!f.existsSync()) continue;
  }
  if (!last.existsSync()) {
    return;
  }
  return ['ok'];
}
''';
      final hits = scanNoSilentSkipViolations('example_test.dart', src);
      expect(hits.length, equals(4));
    });

    test('fails on ternary picking by existsSync()', () {
      const src = '''
final target = first.existsSync() ? first : second;
''';
      final hits = scanNoSilentSkipViolations('example_test.dart', src);
      expect(hits, isNotEmpty);
      expect(hits.first, contains('example_test.dart:1:'));
    });

    test('passes on expect(file.existsSync(), isTrue) and fail/problem branches', () {
      const src = '''
void check() {
  expect(file.existsSync(), isTrue, reason: 'must exist');
  if (!dir.existsSync()) {
    fail('dir must exist');
  }
  if (!linkTarget.existsSync()) {
    brokenLinks.add('missing');
  }
}
''';
      final hits = scanNoSilentSkipViolations('example_test.dart', src);
      expect(hits, isEmpty);
    });
  });

  group('Real repo compliance tests', () {
    test('no compliance test silently skips a missing file or directory', () {
      final complianceDir = Directory('test/infrastructure/compliance');
      expect(
        complianceDir.existsSync(),
        isTrue,
        reason: 'test/infrastructure/compliance must exist',
      );

      final dartFiles = complianceDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      expect(dartFiles, isNotEmpty);

      final allViolations = <String>[];
      for (final file in dartFiles) {
        final normalizedPath = file.path.replaceAll('\\', '/');
        if (normalizedPath == _kSelfPath) continue;
        allViolations.addAll(
          scanNoSilentSkipViolations(normalizedPath, file.readAsStringSync()),
        );
      }

      expect(
        allViolations,
        isEmpty,
        reason:
            'Compliance tests must fail loudly when a checked file is missing:\n'
            '${allViolations.join('\n')}',
      );
    });
  });
}
