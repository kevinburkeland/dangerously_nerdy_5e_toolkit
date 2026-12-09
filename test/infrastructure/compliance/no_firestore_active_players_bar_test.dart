@Tags(['repo-text'])
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Fix 3.2 source bar: no file under `lib/` may contain the string literal
/// `'activePlayers'` or `"activePlayers"` (either quote style), except the
/// single legacy-cleanup key list allowlisted in Fix 5.2.
const Set<String> _allowlist = {
  'lib/infrastructure/migration/party_ledger_legacy_import.dart',
};

final RegExp _forbiddenActivePlayersLiteral = RegExp(
  "['\"]activePlayers['\"]",
);

List<String> scanForForbiddenActivePlayersLiterals(
  Map<String, String> filesByRelativePath,
) {
  final violations = <String>[];
  final sortedPaths = filesByRelativePath.keys.toList()..sort();
  for (final relPath in sortedPaths) {
    if (_allowlist.contains(relPath)) continue;
    final lines = filesByRelativePath[relPath]!.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final match = _forbiddenActivePlayersLiteral.firstMatch(line);
      if (match != null) {
        violations.add('$relPath:${i + 1}: forbidden key literal ${match.group(0)}');
      }
    }
  }
  return violations;
}

void main() {
  test('Fix 3.2 self-check: detects forbidden activePlayers literal in a file outside the allowlist', () {
    final synthetic = <String, String>{
      'lib/infrastructure/services/fake_room_writer.dart':
          "await docRef.update({'activePlayers': ['Lyra'], \"lastUpdated\": now});\n",
    };
    final violations = scanForForbiddenActivePlayersLiterals(synthetic);
    expect(violations, hasLength(1));
    expect(
      violations.first,
      contains('lib/infrastructure/services/fake_room_writer.dart:1:'),
    );
  });

  test('Fix 3.2 bar: no non-allowlisted file under lib/ contains activePlayers string literal', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue);

    final files = <String, String>{};
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final relPath = entity.path.replaceAll('\\', '/');
        files[relPath] = entity.readAsStringSync();
      }
    }

    final violations = scanForForbiddenActivePlayersLiterals(files);
    expect(
      violations,
      isEmpty,
      reason: 'Found forbidden activePlayers Firestore key literals in lib/:\n'
          '${violations.join('\n')}',
    );
  });
}
