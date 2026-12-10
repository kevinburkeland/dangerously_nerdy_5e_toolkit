@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Extracts every `scripts/...` or `tool/...` path referenced inside `run:`
/// commands of a GitHub Actions workflow YAML string.
Set<String> extractCiScriptPaths(String workflowContent) {
  final paths = <String>{};
  final lines = workflowContent.split('\n');
  final runLinePattern = RegExp(r'^(\s*(?:-\s+)?)run:\s*(.*)$');
  final scriptTokenPattern = RegExp(
    r'''(?:^|[\s;|&("'`])(?:\./)?((?:scripts|tool)/[A-Za-z0-9_./-]+)''',
  );

  void scanCommandLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) return;
    for (final match in scriptTokenPattern.allMatches(line)) {
      final raw = match.group(1);
      if (raw != null && raw.isNotEmpty) {
        paths.add(raw);
      }
    }
  }

  var i = 0;
  while (i < lines.length) {
    final line = lines[i].replaceAll('\r', '');
    final match = runLinePattern.firstMatch(line);
    if (match == null) {
      i++;
      continue;
    }

    final prefix = match.group(1)!;
    final runIndent = prefix.length;
    final value = match.group(2)!.trim();

    if (value == '|' ||
        value == '|-' ||
        value == '|+' ||
        value == '>' ||
        value == '>-' ||
        value == '>+') {
      i++;
      while (i < lines.length) {
        final blockLine = lines[i].replaceAll('\r', '');
        if (blockLine.trim().isEmpty) {
          i++;
          continue;
        }
        final indent = blockLine.length - blockLine.trimLeft().length;
        if (indent <= runIndent) {
          break;
        }
        scanCommandLine(blockLine);
        i++;
      }
    } else {
      scanCommandLine(value);
      i++;
    }
  }

  return paths;
}

/// Returns true if [content] contains at least one line that is neither blank,
/// a `#!` shebang, nor a `#` comment.
bool hasExecutableScriptContent(String content) {
  for (final rawLine in content.split('\n')) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('#')) continue;
    return true;
  }
  return false;
}

/// Validates all script paths referenced in [workflows].
/// Returns a list of human-readable failure messages (empty when valid).
List<String> validateCiWorkflowScripts({
  required Map<String, String> workflows,
  required bool Function(String path) isTracked,
  required String? Function(String path) readFile,
}) {
  final errors = <String>[];
  var totalPathsFound = 0;

  final sortedWorkflowNames = workflows.keys.toList()..sort();
  for (final workflowName in sortedWorkflowNames) {
    final content = workflows[workflowName]!;
    final scriptPaths = extractCiScriptPaths(content).toList()..sort();
    totalPathsFound += scriptPaths.length;

    for (final scriptPath in scriptPaths) {
      if (!isTracked(scriptPath)) {
        errors.add('$workflowName references untracked script: $scriptPath');
        continue;
      }
      final scriptContent = readFile(scriptPath);
      if (scriptContent == null) {
        errors.add('$workflowName references missing script: $scriptPath');
        continue;
      }
      if (!hasExecutableScriptContent(scriptContent)) {
        errors.add(
          '$workflowName references empty or comment-only script: $scriptPath',
        );
      }
    }
  }

  if (totalPathsFound == 0) {
    errors.add('found no script paths in workflow files');
  }

  return errors;
}

void main() {
  group('CI script non-empty validator examples', () {
    test('fails when a workflow names an empty script', () {
      const workflow = '''
jobs:
  check:
    steps:
      - name: Run check
        run: ./scripts/example_gate.sh
''';
      final errors = validateCiWorkflowScripts(
        workflows: {'.github/workflows/ci.yml': workflow},
        isTracked: (p) => p == 'scripts/example_gate.sh',
        readFile: (p) => p == 'scripts/example_gate.sh' ? '' : null,
      );
      expect(errors, isNotEmpty);
      expect(errors.first, contains('scripts/example_gate.sh'));
      expect(errors.first, contains('.github/workflows/ci.yml'));
    });

    test('fails when a script contains only a shebang and comments', () {
      const workflow = '''
jobs:
  check:
    steps:
      - name: Run check
        run: |
          set -o pipefail
          python3 -I scripts/example_check.py
''';
      const commentOnly = '''
#!/usr/bin/env python3
# This script does nothing yet.
   # Still just a comment.

''';
      final errors = validateCiWorkflowScripts(
        workflows: {'.github/workflows/ci.yml': workflow},
        isTracked: (p) => p == 'scripts/example_check.py',
        readFile: (p) => p == 'scripts/example_check.py' ? commentOnly : null,
      );
      expect(errors, isNotEmpty);
      expect(errors.first, contains('scripts/example_check.py'));
    });

    test('passes when a workflow names a real-looking script', () {
      const workflow = '''
jobs:
  check:
    steps:
      - name: Run shell check
        run: bash ./scripts/example_gate.sh
      - name: Run python tool
        run: python3 -B -I tool/example_tool.py --check
''';
      final files = <String, String>{
        'scripts/example_gate.sh': '#!/usr/bin/env bash\nset -euo pipefail\necho OK\n',
        'tool/example_tool.py': '#!/usr/bin/env python3\nprint("OK")\n',
      };
      final errors = validateCiWorkflowScripts(
        workflows: {'.github/workflows/ci.yml': workflow},
        isTracked: files.containsKey,
        readFile: (p) => files[p],
      );
      expect(errors, isEmpty);
    });

    test('fails when a workflow contains no script paths', () {
      const workflow = '''
jobs:
  check:
    steps:
      - name: Echo only
        run: echo "hello"
''';
      final errors = validateCiWorkflowScripts(
        workflows: {'.github/workflows/ci.yml': workflow},
        isTracked: (_) => true,
        readFile: (_) => 'echo OK\n',
      );
      expect(errors, isNotEmpty);
      expect(errors.first, contains('found no script paths'));
    });
  });

  group('Real repo CI workflows', () {
    test('every script referenced by .github/workflows/ is tracked and non-empty', () {
      final workflowDir = Directory('.github/workflows');
      expect(
        workflowDir.existsSync(),
        isTrue,
        reason: '.github/workflows directory must exist',
      );

      final workflowFiles = workflowDir
          .listSync()
          .whereType<File>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      expect(
        workflowFiles,
        isNotEmpty,
        reason: '.github/workflows must contain at least one workflow file',
      );

      final workflows = <String, String>{};
      for (final file in workflowFiles) {
        final normalizedPath = file.path.replaceAll('\\', '/');
        workflows[normalizedPath] = file.readAsStringSync();
      }

      final gitResult = Process.runSync('git', ['ls-files']);
      expect(
        gitResult.exitCode,
        equals(0),
        reason: 'git ls-files failed: ${gitResult.stderr}',
      );
      final trackedFiles = (gitResult.stdout as String)
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toSet();

      final errors = validateCiWorkflowScripts(
        workflows: workflows,
        isTracked: trackedFiles.contains,
        readFile: (path) {
          try {
            return File(path).readAsStringSync();
          } on FileSystemException {
            return null;
          }
        },
      );

      expect(
        errors,
        isEmpty,
        reason: 'CI workflow script check failed:\n${errors.join('\n')}',
      );
    });
  });
}
