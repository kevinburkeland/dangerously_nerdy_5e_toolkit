import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Scans [paths] for test filenames beginning with `cold_iron_`.
List<String> findColdIronTestFiles(Iterable<String> paths) {
  final hits = <String>[];
  for (final raw in paths) {
    final norm = raw.replaceAll('\\', '/');
    final base = norm.split('/').last;
    if (base.startsWith('cold_iron_') && base.endsWith('.dart')) {
      hits.add(norm);
    }
  }
  hits.sort();
  return hits;
}

void main() {
  group('No cold_iron_* test filenames source bar', () {
    test('control: detects cold_iron_ test filenames and ignores behavioral names', () {
      final hits = findColdIronTestFiles([
        'test/application/services/cold_iron_pass_9_r1_test.dart',
        'test/application/services/room_reconciliation_test.dart',
        'test/cold_iron_pass_12_startup_test.dart',
      ]);
      expect(
        hits,
        equals([
          'test/application/services/cold_iron_pass_9_r1_test.dart',
          'test/cold_iron_pass_12_startup_test.dart',
        ]),
      );
    });

    test('real bar: test/ contains zero cold_iron_* filenames', () {
      final testFiles = Directory('test')
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path.replaceAll('\\', '/'))
          .where((p) => p.endsWith('.dart'));
      final hits = findColdIronTestFiles(testFiles);
      expect(
        hits,
        isEmpty,
        reason: 'Test files must have behavioral names instead of cold_iron_*:\n${hits.join('\n')}',
      );
    });
  });
}
