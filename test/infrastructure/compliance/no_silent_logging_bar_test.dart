@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _kAllowedLoggingServicePath =
    'lib/infrastructure/services/logging_service.dart';

/// Scans [source] for references to `installedSink` outside comments.
List<String> findInstalledSinkViolations(String relativePath, String source) {
  if (relativePath == _kAllowedLoggingServicePath) {
    return const <String>[];
  }
  final violations = <String>[];
  final lines = source.split('\n');
  var inBlockComment = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final buffer = StringBuffer();
    var idx = 0;
    while (idx < line.length) {
      if (inBlockComment) {
        final end = line.indexOf('*/', idx);
        if (end == -1) {
          idx = line.length;
        } else {
          inBlockComment = false;
          idx = end + 2;
        }
      } else {
        if (idx + 1 < line.length && line[idx] == '/' && line[idx + 1] == '/') {
          break;
        }
        if (idx + 1 < line.length && line[idx] == '/' && line[idx + 1] == '*') {
          inBlockComment = true;
          idx += 2;
        } else {
          buffer.write(line[idx]);
          idx++;
        }
      }
    }
    final code = buffer.toString();
    if (RegExp(r'\binstalledSink\b').hasMatch(code)) {
      violations.add('$relativePath:${i + 1}: ${line.trim()}');
    }
  }
  return violations;
}

void main() {
  group('Fix 2.1 source bar: no silent logging via installedSink under lib/', () {
    test('control: detects installedSink in code and ignores comments', () {
      const bad = '''
void f() {
  if (LoggingService.installedSink != null) {
    LoggingService().logNonFatal(e, st);
  }
}
''';
      const ok = '''
// installedSink is only allowed in logging_service.dart
/* installedSink in a block comment */
void f() {
  LoggingService().logNonFatal(e, st);
}
''';
      final badHits = findInstalledSinkViolations('lib/example.dart', bad);
      expect(badHits, hasLength(1));
      expect(badHits.single, contains('lib/example.dart:2:'));

      final okHits = findInstalledSinkViolations('lib/example.dart', ok);
      expect(okHits, isEmpty);

      final allowedHits =
          findInstalledSinkViolations(_kAllowedLoggingServicePath, bad);
      expect(allowedHits, isEmpty);
    });

    test(
      'no file under lib/ other than logging_service.dart references installedSink',
      () {
        final libDir = Directory('lib');
        expect(libDir.existsSync(), isTrue, reason: 'lib/ directory must exist');

        final dartFiles = libDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

        final violations = <String>[];
        for (final file in dartFiles) {
          final relPath = file.path.replaceAll('\\', '/');
          violations.addAll(
            findInstalledSinkViolations(relPath, file.readAsStringSync()),
          );
        }

        expect(
          violations,
          isEmpty,
          reason: 'Found forbidden installedSink reference(s) outside '
              '$_kAllowedLoggingServicePath:\n${violations.join('\n')}',
        );
      },
    );
  });
}
