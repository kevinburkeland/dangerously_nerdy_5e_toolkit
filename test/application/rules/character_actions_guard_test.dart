import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../support/character_rules_fixture_adapter.dart';
import '../../support/seeded_character_rules_input_generator.dart';

void _expectActionsEqual(String context, Object? actual, Object? expected) {
  if (actual is Map && expected is Map) {
    final keys = {...actual.keys, ...expected.keys}.map((k) => k.toString()).toList()..sort();
    for (final k in keys) {
      _expectActionsEqual('$context.$k', actual[k], expected[k]);
    }
    return;
  }
  if (actual is List && expected is List) {
    expect(actual.length, expected.length,
        reason: '$context: length ${actual.length} != ${expected.length}');
    for (var i = 0; i < expected.length; i++) {
      final expItem = expected[i];
      final actItem = actual[i];
      final idTag = expItem is Map ? '[${expItem['id'] ?? i}]' : '[$i]';
      _expectActionsEqual('$context$idTag', actItem, expItem);
    }
    return;
  }
  expect(actual, expected, reason: '$context: actual=$actual != expected=$expected');
}

void main() {
  test('Fix 3.3 guard: CharacterActionsResolver.resolve matches recorded fixture', () {
    final raw = File('test/fixtures/character_rules/character_actions.json')
        .readAsStringSync();
    final expectedAll = jsonDecode(raw) as Map<String, Object?>;

    final meta = loadSeededCatalogMeta();
    final drafts = SeededCharacterRulesGenerator.generateDrafts(meta, count: 320);
    final actionCases = SeededCharacterRulesGenerator.generateActionCases(
      meta,
      drafts,
      count: 300,
    );
    expect(actionCases.length, expectedAll.length);

    for (final ac in actionCases) {
      final actual = jsonDecode(canonicalJsonEncode(
        resolveActionsForCase(ac, drafts[ac.draftIndex]),
        pretty: false,
      ));
      _expectActionsEqual(ac.id, actual, expectedAll[ac.id]);
    }
  });
}

