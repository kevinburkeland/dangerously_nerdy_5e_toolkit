@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../support/dart_directive_reader.dart';
import '../../support/flutter_free_packages.dart';

const String _kAppPkgPrefix = 'package:dangerously_nerdy_5e_toolkit/';

String _normalizePath(String path) {
  final parts = path.replaceAll('\\', '/').split('/');
  final out = <String>[];
  for (final p in parts) {
    if (p.isEmpty || p == '.') continue;
    if (p == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else {
      out.add(p);
    }
  }
  return out.join('/');
}

String? _resolveAppLibPath(String fromLibFile, String uri) {
  if (uri.startsWith(_kAppPkgPrefix)) {
    return _normalizePath('lib/${uri.substring(_kAppPkgPrefix.length)}');
  }
  if (uri.startsWith('dart:') || uri.startsWith('package:')) {
    return null;
  }
  final dir = fromLibFile.contains('/')
      ? fromLibFile.substring(0, fromLibFile.lastIndexOf('/'))
      : 'lib';
  return _normalizePath('$dir/$uri');
}

/// Walks the local `lib/` import/export/part graph from each root file in
/// [rootFiles] and returns human-readable chains for any transitive
/// Flutter-bound URI discovered.
List<String> findTransitiveFlutterViolations({
  required Iterable<String> rootFiles,
  required List<String> Function(String libRelPath) readUrisForFile,
}) {
  final violations = <String>[];
  final sortedRoots = rootFiles.toList()..sort();

  for (final root in sortedRoots) {
    final visited = <String>{root};
    final queue = <({String path, List<String> chain})>[
      (path: root, chain: [root]),
    ];

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final uris = readUrisForFile(current.path);
      for (final uri in uris) {
        if (isFlutterBoundUri(uri)) {
          violations.add('${current.chain.join(' -> ')} -> $uri');
          continue;
        }
        final target = _resolveAppLibPath(current.path, uri);
        if (target != null && visited.add(target)) {
          queue.add((path: target, chain: [...current.chain, target]));
        }
      }
    }
  }

  return violations;
}

void main() {
  group('Transitive Purity Tests', () {
    test('control: detects transitive Flutter import across two hops', () {
      final graph = <String, List<String>>{
        'lib/application/foo.dart': ['../infrastructure/bar.dart'],
        'lib/infrastructure/bar.dart': ['package:flutter/material.dart'],
      };
      final violations = findTransitiveFlutterViolations(
        rootFiles: ['lib/application/foo.dart'],
        readUrisForFile: (p) => graph[p] ?? const [],
      );
      expect(
        violations,
        equals([
          'lib/application/foo.dart -> lib/infrastructure/bar.dart -> package:flutter/material.dart',
        ]),
      );
    });

    test('lib/domain/ and lib/application/ transitively import zero Flutter packages', () {
      final roots = <String>[];
      for (final dirPath in ['lib/domain', 'lib/application']) {
        final dir = Directory(dirPath);
        expect(dir.existsSync(), isTrue, reason: '$dirPath must exist');
        roots.addAll(
          dir
              .listSync(recursive: true)
              .whereType<File>()
              .map((f) => f.path.replaceAll('\\', '/'))
              .where((p) => p.endsWith('.dart')),
        );
      }

      final cache = <String, List<String>>{};
      List<String> readUris(String libRelPath) {
        return cache.putIfAbsent(libRelPath, () {
          final f = File(libRelPath);
          if (!f.existsSync()) {
            fail('Referenced local Dart file does not exist: $libRelPath');
          }
          final directives = parseDartDirectivesFromFile(f);
          return [for (final d in directives) ...d.uris];
        });
      }

      final violations = findTransitiveFlutterViolations(
        rootFiles: roots,
        readUrisForFile: readUris,
      );
      expect(
        violations,
        isEmpty,
        reason: 'Transitive Flutter imports found:\n${violations.join('\n')}',
      );
    });
  });
}
