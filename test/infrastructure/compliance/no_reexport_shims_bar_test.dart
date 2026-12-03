import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Scans [files] for package re-export shims (files containing only `export`
/// directives targeting `package:vtt_engine_core/` or `package:vtt_ruleset_dnd5e/`).
List<String> findReexportShims(Iterable<File> files, String rootPrefix) {
  final violations = <String>[];
  for (final file in files) {
    final normalized = file.path.replaceAll('\\', '/');
    final rel = normalized.startsWith(rootPrefix)
        ? normalized.substring(rootPrefix.length)
        : normalized;
    final raw = file.readAsStringSync();
    final lines = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('//'))
        .toList();
    if (lines.isEmpty) continue;
    final hasPkgExport = lines.any(
      (l) =>
          l.startsWith("export 'package:vtt_engine_core/") ||
          l.startsWith('export "package:vtt_engine_core/') ||
          l.startsWith("export 'package:vtt_ruleset_dnd5e/") ||
          l.startsWith('export "package:vtt_ruleset_dnd5e/'),
    );
    final isOnlyExports = lines.every(
      (l) =>
          l.startsWith('export ') ||
          l.startsWith('show ') ||
          l.startsWith('hide ') ||
          (l.endsWith(';') &&
              !l.contains('class ') &&
              !l.contains('enum ') &&
              !l.contains('typedef ') &&
              !l.contains('import ')),
    );
    if (hasPkgExport && isOnlyExports) {
      violations.add(rel);
    }
  }
  return violations;
}

void main() {
  group('Fix 7.2 source bar: no external-package re-export shims in lib/', () {
    test('control: detects synthetic vtt_ruleset_dnd5e re-export shim', () {
      final tmp = Directory.systemTemp.createTempSync('shim_bar_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final fake = File('${tmp.path}/lib/models/domain/fake_shim.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync("export 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';\n");
      expect(
        findReexportShims([fake], '${tmp.path}/'),
        equals(['lib/models/domain/fake_shim.dart']),
      );
    });

    test('real bar: lib/ contains zero external-package re-export shims', () {
      final files = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      expect(findReexportShims(files, ''), isEmpty);
    });
  });
}

