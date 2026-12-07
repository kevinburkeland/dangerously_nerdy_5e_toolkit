@Tags(['repo-text'])
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Fix 4.7 source bar: no file under `lib/` may contain the string literals
/// `'partyTelemetry'` or `'sharedCharacters'` (either quote style), except the
/// three explicitly allowlisted legacy-read files.
const Set<String> _allowlist = {
  'lib/infrastructure/migration/party_ledger_legacy_import.dart',
  'lib/infrastructure/party/party_ledger_operations.dart',
  'lib/domain/models/party/party_room_lobby.dart',
};

final RegExp _forbiddenKeyLiteral = RegExp(
  "['\"](partyTelemetry|sharedCharacters)['\"]",
);

List<String> scanForForbiddenStatusKeyLiterals(
  Map<String, String> filesByRelativePath,
) {
  final violations = <String>[];
  final sortedPaths = filesByRelativePath.keys.toList()..sort();
  for (final relPath in sortedPaths) {
    if (_allowlist.contains(relPath)) continue;
    final lines = filesByRelativePath[relPath]!.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final match = _forbiddenKeyLiteral.firstMatch(line);
      if (match != null) {
        violations.add('$relPath:${i + 1}: forbidden key literal ${match.group(0)}');
      }
    }
  }
  return violations;
}

void main() {
  test('Fix 4.7 self-check: detects forbidden literal in a file outside the allowlist', () {
    final synthetic = <String, String>{
      'lib/infrastructure/party/fake_writer.dart':
          "final m = {'partyTelemetry': {}, \"sharedCharacters\": {}};\n",
      'lib/domain/models/party/party_room_lobby.dart':
          "// allowlisted file: 'partyTelemetry' and 'sharedCharacters'\n",
    };
    final violations = scanForForbiddenStatusKeyLiterals(synthetic);
    expect(violations, hasLength(1));
    expect(violations.first, contains('lib/infrastructure/party/fake_writer.dart:1:'));
  });

  test('Fix 4.7 bar: no non-allowlisted file under lib/ contains partyTelemetry or sharedCharacters string literals', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue);

    final files = <String, String>{};
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final relPath = entity.path.replaceAll('\\', '/');
        files[relPath] = entity.readAsStringSync();
      }
    }

    final violations = scanForForbiddenStatusKeyLiterals(files);
    expect(
      violations,
      isEmpty,
      reason: 'Found forbidden character status Firestore key literals in lib/:\n'
          '${violations.join('\n')}',
    );
  });
}
