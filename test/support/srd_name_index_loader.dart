import 'dart:io';

/// Canonical single normalization function for SRD name comparison:
/// - lower case
/// - curly quotes and apostrophes to straight ones
/// - en and em dashes to `-`
/// - runs of whitespace to one space, trimmed
/// No fuzzy matching, no prefix matching, no word reordering.
String normalizeSrdName(String raw) {
  final replaced = raw
      .replaceAll('\u2019', "'")
      .replaceAll('\u2018', "'")
      .replaceAll('\u201c', '"')
      .replaceAll('\u201d', '"')
      .replaceAll('\u2013', '-')
      .replaceAll('\u2014', '-');
  return replaced.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
}

/// Converts a canonical SRD name into a kebab-case slug (used by Fix 4.4
/// compatibility checks).
String srdNameToSlug(String name) {
  final norm = normalizeSrdName(name);
  return norm
      .replaceAll("'", '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

class SrdNameIndex {
  SrdNameIndex({
    required this.srd51ByKind,
    required this.srd521ByKind,
  });

  /// `Map<kind, Set<normalizedName>>`
  final Map<String, Set<String>> srd51ByKind;
  final Map<String, Set<String>> srd521ByKind;

  bool contains(String kind, String rawName, String editionScope) {
    final norm = normalizeSrdName(rawName);
    if (editionScope == '5.1') {
      return srd51ByKind[kind]?.contains(norm) ?? false;
    }
    if (editionScope == '5.2.1') {
      return srd521ByKind[kind]?.contains(norm) ?? false;
    }
    if (editionScope == 'either') {
      return (srd51ByKind[kind]?.contains(norm) ?? false) ||
          (srd521ByKind[kind]?.contains(norm) ?? false);
    }
    throw ArgumentError('Unknown editionScope: $editionScope');
  }

  Set<String> slugsForKind(String kind, {String editionScope = 'either'}) {
    final names = <String>{};
    if (editionScope == '5.1' || editionScope == 'either') {
      names.addAll(srd51ByKind[kind] ?? const <String>{});
    }
    if (editionScope == '5.2.1' || editionScope == 'either') {
      names.addAll(srd521ByKind[kind] ?? const <String>{});
    }
    return names.map(srdNameToSlug).toSet();
  }

  static Map<String, Set<String>> parseIndexTsv(String content, String label) {
    final map = <String, Set<String>>{};
    final lines = content.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i].replaceAll('\r', '');
      if (raw.trim().isEmpty || raw.startsWith('#')) continue;
      if (raw == 'kind\tname\tpage') continue;
      final parts = raw.split('\t');
      if (parts.length != 3) {
        throw FormatException('Malformed index row at $label:${i + 1}: $raw');
      }
      final kind = parts[0].trim();
      final name = parts[1].trim();
      final page = int.tryParse(parts[2].trim());
      if (kind.isEmpty || name.isEmpty || page == null || page < 1) {
        throw FormatException('Invalid index row at $label:${i + 1}: $raw');
      }
      map.putIfAbsent(kind, () => <String>{}).add(normalizeSrdName(name));
    }
    return map;
  }

  static SrdNameIndex loadFromRepo({
    String srd51Path = 'compliance/srd_index/srd_5_1_names.tsv',
    String srd521Path = 'compliance/srd_index/srd_5_2_1_names.tsv',
  }) {
    final f51 = File(srd51Path);
    if (!f51.existsSync()) {
      throw StateError('Missing SRD 5.1 index file: $srd51Path');
    }
    final f521 = File(srd521Path);
    if (!f521.existsSync()) {
      throw StateError('Missing SRD 5.2.1 index file: $srd521Path');
    }
    return SrdNameIndex(
      srd51ByKind: parseIndexTsv(f51.readAsStringSync(), srd51Path),
      srd521ByKind: parseIndexTsv(f521.readAsStringSync(), srd521Path),
    );
  }
}

class SrdNameExceptionRow {
  const SrdNameExceptionRow({
    required this.lineNumber,
    required this.kind,
    required this.field,
    required this.bundledName,
    required this.exceptionClass,
    required this.srdName,
    required this.note,
  });

  final int lineNumber;
  final String kind;
  final String field;
  final String bundledName;
  final String exceptionClass;
  final String srdName;
  final String note;

  String get lookupKey => '$kind|$field|${normalizeSrdName(bundledName)}';

  static List<SrdNameExceptionRow> parseTsv(String content, String label) {
    final rows = <SrdNameExceptionRow>[];
    final lines = content.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i].replaceAll('\r', '');
      if (raw.trim().isEmpty || raw.startsWith('#')) continue;
      if (raw == 'kind\tfield\tbundled name\tclass\tsrd name\tnote') continue;
      final parts = raw.split('\t');
      if (parts.length != 6) {
        throw FormatException(
          'Malformed exception row at $label:${i + 1}: expected 6 columns, got ${parts.length}: $raw',
        );
      }
      rows.add(
        SrdNameExceptionRow(
          lineNumber: i + 1,
          kind: parts[0].trim(),
          field: parts[1].trim(),
          bundledName: parts[2].trim(),
          exceptionClass: parts[3].trim(),
          srdName: parts[4].trim(),
          note: parts[5].trim(),
        ),
      );
    }
    return rows;
  }

  static List<SrdNameExceptionRow> loadFromRepo({
    String path = 'compliance/srd_index/srd_name_exceptions.tsv',
  }) {
    final file = File(path);
    if (!file.existsSync()) {
      throw StateError('Missing SRD name exceptions file: $path');
    }
    return parseTsv(file.readAsStringSync(), path);
  }
}

class BundledNameCheck {
  const BundledNameCheck({
    required this.entityId,
    required this.kind,
    required this.field,
    required this.value,
    required this.editionScope,
  });

  final String entityId;
  final String kind;
  final String field;
  final String value;

  /// `'5.1'`, `'5.2.1'`, or `'either'`.
  final String editionScope;
}

class SrdNameValidationResult {
  const SrdNameValidationResult({
    required this.errors,
    required this.notInSrdCount,
    required this.displayVariantCount,
    required this.otherEditionCount,
  });

  final List<String> errors;
  final int notInSrdCount;
  final int displayVariantCount;
  final int otherEditionCount;
}

SrdNameValidationResult validateBundledSrdNames({
  required SrdNameIndex index,
  required List<SrdNameExceptionRow> exceptions,
  required List<BundledNameCheck> checks,
  required int notInSrdCeiling,
}) {
  final errors = <String>[];
  final byKey = <String, SrdNameExceptionRow>{};
  final usedKeys = <String>{};
  var notInSrdCount = 0;
  var displayVariantCount = 0;
  var otherEditionCount = 0;

  for (final row in exceptions) {
    if (row.kind.isEmpty || row.field.isEmpty || row.bundledName.isEmpty) {
      errors.add('Malformed exception row at line ${row.lineNumber}: empty required column');
      continue;
    }
    if (row.exceptionClass != 'display-variant' &&
        row.exceptionClass != 'other-edition' &&
        row.exceptionClass != 'not-in-srd') {
      errors.add(
        'Malformed exception row at line ${row.lineNumber}: unknown class "${row.exceptionClass}"',
      );
      continue;
    }
    if (row.exceptionClass == 'display-variant') {
      displayVariantCount++;
      if (row.srdName.isEmpty) {
        errors.add(
          'Malformed display-variant row at line ${row.lineNumber}: srd name is required',
        );
        continue;
      }
      final expectedEdition = row.field == 'name2014'
          ? '5.1'
          : (row.field == 'name2024' ? '5.2.1' : 'either');
      if (!index.contains(row.kind, row.srdName, expectedEdition)) {
        errors.add(
          'Invalid display-variant row at line ${row.lineNumber}: '
          'srd name "${row.srdName}" is not in the $expectedEdition ${row.kind} index',
        );
      }
      if (expectedEdition != 'either' &&
          index.contains(row.kind, row.bundledName, expectedEdition)) {
        errors.add(
          'Unnecessary display-variant row at line ${row.lineNumber}: '
          '"${row.bundledName}" is already in the $expectedEdition ${row.kind} index',
        );
      }
    } else if (row.exceptionClass == 'other-edition') {
      otherEditionCount++;
      if (row.srdName.isEmpty) {
        errors.add(
          'Malformed other-edition row at line ${row.lineNumber}: srd name is required',
        );
      } else {
        final otherEdition = row.field == 'name2014'
            ? '5.2.1'
            : (row.field == 'name2024' ? '5.1' : 'either');
        if (!index.contains(row.kind, row.srdName, otherEdition)) {
          errors.add(
            'Invalid other-edition row at line ${row.lineNumber}: '
            'srd name "${row.srdName}" is not in the $otherEdition ${row.kind} index',
          );
        }
      }
      if (row.note.isEmpty) {
        errors.add(
          'Malformed other-edition row at line ${row.lineNumber}: note is required',
        );
      }
    } else {
      notInSrdCount++;
      if (row.srdName.isNotEmpty) {
        errors.add(
          'Malformed not-in-srd row at line ${row.lineNumber}: srd name must be empty',
        );
      }
      if (row.note.isEmpty) {
        errors.add(
          'Malformed not-in-srd row at line ${row.lineNumber}: note is required',
        );
      }
      if (index.contains(row.kind, row.bundledName, '5.1')) {
        errors.add(
          'Invalid not-in-srd row at line ${row.lineNumber}: '
          '"${row.bundledName}" is in the SRD 5.1 index; use other-edition or display-variant',
        );
      } else if (index.contains(row.kind, row.bundledName, '5.2.1')) {
        errors.add(
          'Invalid not-in-srd row at line ${row.lineNumber}: '
          '"${row.bundledName}" is in the SRD 5.2.1 index; use other-edition or display-variant',
        );
      }
    }

    if (byKey.containsKey(row.lookupKey)) {
      errors.add(
        'Duplicate exception row at line ${row.lineNumber} for ${row.kind}/${row.field}/"${row.bundledName}"',
      );
    } else {
      byKey[row.lookupKey] = row;
    }
  }

  for (final check in checks) {
    final key = '${check.kind}|${check.field}|${normalizeSrdName(check.value)}';
    final exc = byKey[key];
    if (index.contains(check.kind, check.value, check.editionScope)) {
      if (exc != null &&
          (exc.exceptionClass == 'display-variant' ||
              exc.exceptionClass == 'other-edition')) {
        usedKeys.add(key);
        errors.add(
          'Unnecessary ${exc.exceptionClass} row at line ${exc.lineNumber}: '
          '"${exc.bundledName}" is already in the ${check.editionScope} ${check.kind} index',
        );
      }
      continue;
    }
    if (exc != null) {
      usedKeys.add(key);
      if (exc.exceptionClass == 'display-variant' &&
          !index.contains(check.kind, exc.srdName, check.editionScope)) {
        errors.add(
          'Exception row at line ${exc.lineNumber} for ${check.entityId} '
          '(${check.field}="${check.value}") points to "${exc.srdName}" '
          'which is not in the ${check.editionScope} ${check.kind} index',
        );
      } else if (exc.exceptionClass == 'other-edition') {
        final otherEdition = check.editionScope == '5.1'
            ? '5.2.1'
            : (check.editionScope == '5.2.1' ? '5.1' : '');
        if (otherEdition.isEmpty ||
            !index.contains(check.kind, exc.srdName, otherEdition)) {
          errors.add(
            'Invalid other-edition row at line ${exc.lineNumber} for ${check.entityId} '
            '(${check.field}="${check.value}"): srd name "${exc.srdName}" is not in the '
            '${otherEdition.isEmpty ? "other" : otherEdition} ${check.kind} index',
          );
        }
      }
      continue;
    }
    errors.add(
      'Unindexed ${check.kind}: entity=${check.entityId} field=${check.field} '
      'edition=${check.editionScope} value="${check.value}"',
    );
  }

  for (final entry in byKey.entries) {
    if (!usedKeys.contains(entry.key)) {
      final row = entry.value;
      errors.add(
        'Stale exception row at line ${row.lineNumber}: '
        '${row.kind}/${row.field}/"${row.bundledName}" matched no unindexed bundled entity',
      );
    }
  }

  if (notInSrdCount != notInSrdCeiling) {
    errors.add(
      'not-in-srd count $notInSrdCount differs from kNotInSrdCeiling $notInSrdCeiling',
    );
  }

  return SrdNameValidationResult(
    errors: errors,
    notInSrdCount: notInSrdCount,
    displayVariantCount: displayVariantCount,
    otherEditionCount: otherEditionCount,
  );
}
