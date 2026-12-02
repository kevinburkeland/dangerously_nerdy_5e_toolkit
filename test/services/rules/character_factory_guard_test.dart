import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../support/character_rules_fixture_adapter.dart';
import '../../support/seeded_character_rules_input_generator.dart';

void _expectMapEqual(
  String context,
  Object? actual,
  Object? expected,
) {
  if (actual is Map && expected is Map) {
    final allKeys = {...actual.keys, ...expected.keys}.map((k) => k.toString()).toList()..sort();
    for (final k in allKeys) {
      expect(
        actual.containsKey(k),
        isTrue,
        reason: '$context: missing key "$k" (expected ${expected[k]})',
      );
      expect(
        expected.containsKey(k),
        isTrue,
        reason: '$context: unexpected key "$k" (actual ${actual[k]})',
      );
      _expectMapEqual('$context.$k', actual[k], expected[k]);
    }
    return;
  }
  if (actual is List && expected is List) {
    expect(
      actual.length,
      expected.length,
      reason: '$context: list length ${actual.length} != ${expected.length}',
    );
    for (var i = 0; i < expected.length; i++) {
      _expectMapEqual('$context[$i]', actual[i], expected[i]);
    }
    return;
  }
  expect(
    actual,
    expected,
    reason: '$context: actual=$actual != expected=$expected',
  );
}

void main() {
  test('Fix 3.1 guard: CharacterFactory.buildFromDraft matches recorded fixture', () {
    final raw = File('test/fixtures/character_rules/character_creation.json')
        .readAsStringSync();
    final fixture = jsonDecode(raw) as Map<String, Object?>;
    final expectedDrafts = fixture['drafts']! as Map<String, Object?>;
    final expectedErrors = fixture['incompleteErrors']! as Map<String, Object?>;

    final meta = loadSeededCatalogMeta();
    final drafts = SeededCharacterRulesGenerator.generateDrafts(meta, count: 320);
    expect(drafts.length, expectedDrafts.length);

    for (final d in drafts) {
      final actual = jsonDecode(canonicalJsonEncode(buildCharacterMapFromDraftInput(d), pretty: false));
      final expected = expectedDrafts[d.id];
      _expectMapEqual(d.id, actual, expected);
    }

    final incomplete = SeededCharacterRulesGenerator.generateIncompleteDrafts();
    for (final inc in incomplete) {
      final actualErr = captureIncompleteDraftError(inc);
      expect(
        actualErr,
        expectedErrors[inc.id],
        reason: 'Incomplete draft ${inc.id}: actual="$actualErr" != expected="${expectedErrors[inc.id]}"',
      );
    }
  });
}

