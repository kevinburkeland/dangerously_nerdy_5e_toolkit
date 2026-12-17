@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/firestore_transport_limits.dart';
import 'package:flutter_test/flutter_test.dart';

int _extractRulesConstant(String rulesText, String dartConstName) {
  final pattern = RegExp(
    '${RegExp.escape(dartConstName)}:\\s*([0-9]+)',
  );
  final match = pattern.firstMatch(rulesText);
  if (match == null) {
    fail('firestore.rules is missing comment for $dartConstName');
  }
  return int.parse(match.group(1)!);
}

void main() {
  group('Step 4 constants bar: Dart transport limits match firestore.rules', () {
    test('future-time, relay expireAt, and signal expireAt caps match firestore.rules', () {
      final rules = File('firestore.rules').readAsStringSync();

      final rulesFutureSkew =
          _extractRulesConstant(rules, 'kMaxFutureTimestampSkewMs');
      expect(rulesFutureSkew, equals(kMaxFutureTimestampSkewMs));
      expect(
        rules,
        contains('request.time.toMillis() + $kMaxFutureTimestampSkewMs'),
      );

      final rulesRelayCap =
          _extractRulesConstant(rules, 'kMaxRelayExpireAtWindowMs');
      expect(rulesRelayCap, equals(kMaxRelayExpireAtWindowMs));
      expect(
        rules,
        contains('request.time.toMillis() + $kMaxRelayExpireAtWindowMs'),
      );

      final rulesSignalCap =
          _extractRulesConstant(rules, 'kMaxSignalExpireAtWindowMs');
      expect(rulesSignalCap, equals(kMaxSignalExpireAtWindowMs));
      expect(
        rules,
        contains('request.time.toMillis() + $kMaxSignalExpireAtWindowMs'),
      );
    });

    test('listener limit constant (100) is used in both Firestore adapters', () {
      expect(kFirestoreListenerLimit, equals(100));
      final fallbackSrc = File(
        'lib/infrastructure/adapters/p2p/firebase_fallback_adapter.dart',
      ).readAsStringSync();
      final signalingSrc = File(
        'lib/infrastructure/adapters/p2p/firebase_signaling_adapter.dart',
      ).readAsStringSync();
      expect(fallbackSrc, contains('limitToLast(kFirestoreListenerLimit)'));
      expect(signalingSrc, contains('limitToLast(kFirestoreListenerLimit)'));
    });
  });
}
