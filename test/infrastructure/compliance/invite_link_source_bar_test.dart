@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fix 4.1 repo-text bar: `#join=` appears in `lib/` ONLY in
/// `lib/domain/invite_link.dart`.
List<String> findInviteFragmentHits(Directory libRoot) {
  final hits = <String>[];
  for (final entity in libRoot.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final normalized = entity.path.replaceAll('\\', '/');
    if (normalized.endsWith('lib/domain/invite_link.dart')) continue;
    final lines = entity.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].contains('#join=')) {
        hits.add('$normalized:${i + 1}: ${lines[i].trim()}');
      }
    }
  }
  return hits;
}

void main() {
  test(
    'Fix 4.1 repo-text bar: #join= appears in lib/ only in lib/domain/invite_link.dart',
    () {
      final inviteLinkFile = File('lib/domain/invite_link.dart');
      expect(
        inviteLinkFile.existsSync(),
        isTrue,
        reason: 'lib/domain/invite_link.dart must exist',
      );
      expect(
        inviteLinkFile.readAsStringSync().contains('#join='),
        isTrue,
        reason: 'lib/domain/invite_link.dart must define the #join= format',
      );
      final hits = findInviteFragmentHits(Directory('lib'));
      expect(
        hits,
        isEmpty,
        reason: '#join= must appear in lib/ only in lib/domain/invite_link.dart:\n${hits.join('\n')}',
      );
    },
  );
}
