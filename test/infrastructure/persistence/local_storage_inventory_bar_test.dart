@Tags(<String>['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Fix 5.1 & 5.4 local storage and backup naming source bars', () {
    test('no Hive.openBox or openBox call in lib/ outside app_database_service.dart', () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      final violations = <String>[];
      final openBoxRx = RegExp(r'\b(?:Hive\.)?openBox\b');

      for (final file in dartFiles) {
        if (file.path == 'lib/infrastructure/persistence/app_database_service.dart') {
          continue;
        }
        final lines = file.readAsStringSync().split('\n');
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (openBoxRx.hasMatch(line)) {
            violations.add('${file.path}:${i + 1}: ${line.trim()}');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Hive openBox calls outside app_database_service.dart:\n${violations.join('\n')}',
      );
    });

    test('AppDatabaseService.allBoxNames holds every static const String box* constant and init uses no hand-numbered indexes', () {
      const path = 'lib/infrastructure/persistence/app_database_service.dart';
      final file = File(path);
      expect(file.existsSync(), isTrue);
      final source = file.readAsStringSync();

      final boxConstRx = RegExp(r'static\s+const\s+String\s+(box[A-Za-z0-9_]+)\s*=');
      final boxConstants = boxConstRx
          .allMatches(source)
          .map((m) => m.group(1)!)
          .toList();
      expect(boxConstants, isNotEmpty);

      final allBoxMatch = RegExp(
        r'static\s+const\s+List<String>\s+allBoxNames\s*=\s*(?:<String>)?\[([^\]]*)\]',
        dotAll: true,
      ).firstMatch(source);
      expect(
        allBoxMatch,
        isNotNull,
        reason: 'Missing static const List<String> allBoxNames in $path',
      );

      final listBody = allBoxMatch!.group(1)!;
      for (final boxConst in boxConstants) {
        expect(
          listBody,
          contains(boxConst),
          reason: 'allBoxNames in $path is missing constant $boxConst',
        );
      }

      expect(
        RegExp(r'opened\[\d+\]').hasMatch(source),
        isFalse,
        reason: 'AppDatabaseService.init must iterate allBoxNames without hand-numbered opened[i] indexes',
      );
    });

    test('the words "Full Backup" appear nowhere under lib/', () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      final violations = <String>[];
      for (final file in dartFiles) {
        final lines = file.readAsStringSync().split('\n');
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].contains('Full Backup')) {
            violations.add('${file.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Found forbidden "Full Backup" label in lib/:\n${violations.join('\n')}',
      );
    });
  });
}
