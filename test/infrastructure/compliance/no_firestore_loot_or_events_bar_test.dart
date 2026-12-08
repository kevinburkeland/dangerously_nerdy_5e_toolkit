@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fix 5.8 source bar: no file under `lib/` may reference Firestore
/// `collection('loot')` or `collection('events')` (either quote style, any
/// spacing), except `firestore_room_document_adapter.dart` (the two read-only
/// legacy import methods of Fix 5.6).
const Set<String> _allowlist = {
  'lib/infrastructure/adapters/storage/firestore_room_document_adapter.dart',
};

final RegExp _forbiddenCollectionPattern = RegExp(
  r'''collection\s*\(\s*['"](loot|events)['"]\s*\)''',
);

List<String> scanForForbiddenLootOrEventsCollections(
  Map<String, String> filesByRelativePath,
) {
  final violations = <String>[];
  final sortedPaths = filesByRelativePath.keys.toList()..sort();
  for (final relPath in sortedPaths) {
    if (_allowlist.contains(relPath)) continue;
    final lines = filesByRelativePath[relPath]!.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final match = _forbiddenCollectionPattern.firstMatch(lines[i]);
      if (match != null) {
        violations.add('$relPath:${i + 1}: forbidden ${match.group(0)}');
      }
    }
  }
  return violations;
}

void main() {
  test('Fix 5.8 self-check: detects collection(loot) or collection(events) outside the allowlist', () {
    final synthetic = <String, String>{
      'lib/infrastructure/party/fake_loot_writer.dart':
          "final a = db.collection('loot');\nfinal b = db.collection( \"events\" );\n",
      'lib/infrastructure/adapters/storage/firestore_room_document_adapter.dart':
          "final c = db.collection('loot');\nfinal d = db.collection('events');\n",
    };
    final violations = scanForForbiddenLootOrEventsCollections(synthetic);
    expect(violations, hasLength(2));
    expect(violations[0], contains('lib/infrastructure/party/fake_loot_writer.dart:1:'));
    expect(violations[1], contains('lib/infrastructure/party/fake_loot_writer.dart:2:'));
  });

  test('Fix 5.8 bar: no non-allowlisted file under lib/ references collection(loot) or collection(events)', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue);

    final files = <String, String>{};
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final relPath = entity.path.replaceAll('\\', '/');
        files[relPath] = entity.readAsStringSync();
      }
    }

    final violations = scanForForbiddenLootOrEventsCollections(files);
    expect(
      violations,
      isEmpty,
      reason: 'Found forbidden Firestore loot/events collection references in lib/:\n'
          '${violations.join('\n')}',
    );
  });
}
