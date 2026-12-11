@Tags(<String>['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks a single Dart source string for banned silent-catch and nullable
/// `fromMap` patterns under `lib/infrastructure/dtos/crdt/`.
List<String> checkCrdtDtoSource(String source, String filePath) {
  final violations = <String>[];
  final lines = source.split('\n');

  // 1. No `catch (_)`
  final catchWildcard = RegExp(r'\bcatch\s*\(\s*_\s*(?:,\s*[^)]*)?\)');
  for (var i = 0; i < lines.length; i++) {
    if (catchWildcard.hasMatch(lines[i])) {
      violations.add('$filePath:${i + 1}: banned silent catch (_)');
    }
  }

  // 2. No `catch (...) { ... }` block that neither rethrows, throws, nor logs.
  final catchStart = RegExp(r'\bcatch\s*\([^)]*\)\s*\{');
  for (final match in catchStart.allMatches(source)) {
    final openBraceIndex = source.indexOf('{', match.start);
    var depth = 0;
    var closeBraceIndex = -1;
    for (var j = openBraceIndex; j < source.length; j++) {
      final ch = source[j];
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) {
          closeBraceIndex = j;
          break;
        }
      }
    }
    if (closeBraceIndex == -1) continue;
    final body = source.substring(openBraceIndex + 1, closeBraceIndex);
    final hasRethrowOrThrow = RegExp(r'\b(?:rethrow|throw)\b').hasMatch(body);
    final hasLog = RegExp(
      r'\b(?:LoggingService|logNonFatal|logWarning|logFatal|logInfo)\b',
    ).hasMatch(body);
    if (!hasRethrowOrThrow && !hasLog) {
      final lineNum = '\n'.allMatches(source.substring(0, match.start)).length + 1;
      violations.add(
        '$filePath:$lineNum: catch block does not rethrow, throw, or log',
      );
    }
  }

  // 3. No method named `fromMap` with a nullable return type.
  final nullableFromMap = RegExp(
    r'\b[A-Za-z_][A-Za-z0-9_<> ,]*\?\s+fromMap\s*(?:<[^>]+>)?\s*\(',
  );
  for (var i = 0; i < lines.length; i++) {
    if (nullableFromMap.hasMatch(lines[i])) {
      violations.add('$filePath:${i + 1}: banned nullable fromMap return type');
    }
  }

  return violations;
}

void main() {
  group('CRDT DTO silent-catch source bar examples', () {
    test('banned catch (_) fails', () {
      const sample = '''
class FooDto {
  static void decode() {
    try {
      parse();
    } catch (_) {
      // dropped
    }
  }
}
''';
      final v = checkCrdtDtoSource(sample, 'sample.dart');
      expect(v, isNotEmpty);
      expect(v.any((e) => e.contains('catch (_)')), isTrue);
    });

    test('catch block without rethrow, throw, or log fails', () {
      const sample = '''
class FooDto {
  static Object? decode() {
    try {
      return parse();
    } catch (e) {
      return null;
    }
  }
}
''';
      final v = checkCrdtDtoSource(sample, 'sample.dart');
      expect(v, isNotEmpty);
      expect(v.any((e) => e.contains('does not rethrow, throw, or log')), isTrue);
    });

    test('nullable fromMap method fails', () {
      const sample = '''
class FooDto {
  static Foo<T>? fromMap<T>(Map<dynamic, dynamic> map) {
    return null;
  }
}
''';
      final v = checkCrdtDtoSource(sample, 'sample.dart');
      expect(v, isNotEmpty);
      expect(v.any((e) => e.contains('nullable fromMap')), isTrue);
    });

    test('rethrowing catch passes', () {
      const sample = '''
class FooDto {
  static Foo<T> parse<T>(Map<dynamic, dynamic> map) {
    try {
      return doParse(map);
    } catch (e) {
      rethrow;
    }
  }
}
''';
      final v = checkCrdtDtoSource(sample, 'sample.dart');
      expect(v, isEmpty);
    });
  });

  group('Real CRDT DTO source bar', () {
    test('lib/infrastructure/dtos/crdt/ has no silent catch or nullable fromMap', () {
      final dir = Directory('lib/infrastructure/dtos/crdt');
      expect(dir.existsSync(), isTrue, reason: 'Missing lib/infrastructure/dtos/crdt');

      final dartFiles = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      expect(dartFiles, isNotEmpty);

      final violations = <String>[];
      for (final file in dartFiles) {
        violations.addAll(
          checkCrdtDtoSource(file.readAsStringSync(), file.path),
        );
      }

      expect(
        violations,
        isEmpty,
        reason: 'CRDT DTO silent-catch bar violations:\n${violations.join('\n')}',
      );
    });
  });
}
