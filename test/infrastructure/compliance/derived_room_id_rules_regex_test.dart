@Tags(['repo-text'])
library;

import 'dart:io';

import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Fix 3.1 repo-text bar: firestore.rules room create regex matches JoinSecret alphabet and bodyLength',
    () {
      final rulesFile = File('firestore.rules');
      expect(rulesFile.existsSync(), isTrue,
          reason: 'firestore.rules must exist');
      final text = rulesFile.readAsStringSync();

      final match = RegExp(r"roomCode\.matches\('([^']+)'\)").firstMatch(text);
      expect(match, isNotNull,
          reason: 'firestore.rules must contain roomCode.matches(...)');
      final rulesRegexStr = match!.group(1)!;
      expect(
        rulesRegexStr,
        equals(JoinSecret.derivedRoomIdPattern.pattern),
        reason:
            'firestore.rules regex "$rulesRegexStr" must match JoinSecret.derivedRoomIdPattern "${JoinSecret.derivedRoomIdPattern.pattern}"',
      );

      // Verify every character in JoinSecret.alphabet is accepted and forbidden chars rejected
      final rulesRegex = RegExp(rulesRegexStr);
      for (var i = 0; i < JoinSecret.alphabet.length; i++) {
        final ch = JoinSecret.alphabet[i];
        final candidate = 'ROOM-${ch * JoinSecret.bodyLength}';
        expect(rulesRegex.hasMatch(candidate), isTrue,
            reason: 'Alphabet char $ch must match rules regex');
      }
      for (final bad in ['0', '1', 'I', 'O', 'a', '_', '-']) {
        final candidate = 'ROOM-$bad${'2' * (JoinSecret.bodyLength - 1)}';
        expect(rulesRegex.hasMatch(candidate), isFalse,
            reason: 'Forbidden char $bad must not match rules regex');
      }
    },
  );
}
