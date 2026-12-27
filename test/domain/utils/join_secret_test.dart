import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:flutter_test/flutter_test.dart';

String _wrongDerivationPlainSha256(String body) {
  final digest = sha256.convert(utf8.encode(body)).bytes;
  final buf = StringBuffer('ROOM-');
  var bitBuffer = 0;
  var bitsInBuffer = 0;
  var byteIndex = 0;
  for (var i = 0; i < JoinSecret.bodyLength; i++) {
    while (bitsInBuffer < 5) {
      bitBuffer = (bitBuffer << 8) | (digest[byteIndex++] & 0xff);
      bitsInBuffer += 8;
    }
    bitsInBuffer -= 5;
    buf.write(JoinSecret.alphabet[(bitBuffer >> bitsInBuffer) & 0x1f]);
  }
  return buf.toString();
}

void main() {
  group('Fix 3.1: JoinSecret and derived room id', () {
    test(
      'Fix 3.1 known-answer table: HMAC-SHA256 room id derivation matches specification',
      () {
        const rows = <(String, String)>[
          ('23456789ABCDEFGHJKLMNPQRST', 'ROOM-QUGXZ2J5G5G3W43N2BFE4LM8UL'),
          ('ZZZZZZZZZZZZZZZZZZZZZZZZZZ', 'ROOM-WZU7BGYHBTHC6TEHZ35TMK8YG2'),
          ('22222222222222222222222222', 'ROOM-XD8MMHHASRMSCUMTNWYBBH4TE7'),
        ];
        for (final (body, expectedId) in rows) {
          final secret = JoinSecret.tryParse('JOIN-$body');
          expect(secret, isNotNull, reason: 'Failed to parse body $body');
          expect(secret!.roomId, equals(expectedId));
          expect(isDerivedRoomId(secret.roomId), isTrue);
        }
      },
    );

    test(
      'Fix 3.1 control: wrong derivation (plain SHA-256 without key) differs on first known-answer row',
      () {
        const firstBody = '23456789ABCDEFGHJKLMNPQRST';
        const expectedFirstId = 'ROOM-QUGXZ2J5G5G3W43N2BFE4LM8UL';
        final wrongId = _wrongDerivationPlainSha256(firstBody);
        expect(wrongId, isNot(equals(expectedFirstId)));
      },
    );

    test(
      'Fix 3.1 law: round-trip, determinism, uniqueness, no substring leakage, and rejection (100 seeds)',
      () {
        final seenIds = <String>{};
        final seenBodies = <String>{};

        for (var seed = 1; seed <= 100; seed++) {
          final rng = Random(seed ^ 0x5EED3101);
          final secret = JoinSecret.generateForTest(rng);
          final revealed = secret.revealForInviteLink;
          final body = revealed.substring(JoinSecret.prefix.length);

          // toString never leaks
          expect(secret.toString(), equals('JoinSecret(hidden)'));
          expect(secret.toString(), isNot(contains(body)));

          // Round-trip: full, lowercased, whitespace-padded, body alone
          expect(JoinSecret.tryParse(revealed), equals(secret),
              reason: 'seed=$seed full round-trip');
          expect(JoinSecret.tryParse('  ${revealed.toLowerCase()}\n'),
              equals(secret),
              reason: 'seed=$seed lowercase+trim round-trip');
          expect(JoinSecret.tryParse(body), equals(secret),
              reason: 'seed=$seed body-only round-trip');

          // Derivation properties
          final id1 = secret.roomId;
          final id2 = secret.roomId;
          expect(id1, equals(id2), reason: 'seed=$seed determinism');
          expect(isDerivedRoomId(id1), isTrue,
              reason: 'seed=$seed derived shape');

          if (seenBodies.add(body)) {
            expect(seenIds.add(id1), isTrue,
                reason: 'seed=$seed collision on id $id1');
          }

          // No 6-char substring of body appears in derived id
          for (var i = 0; i <= body.length - 6; i++) {
            final slice = body.substring(i, i + 6);
            expect(id1.contains(slice), isFalse,
                reason: 'seed=$seed id $id1 contains 6-char body slice $slice');
          }

          // Rejection half: mutated invalid forms
          final badInputs = <String>[
            'JOIN-${body.substring(0, 25)}', // length 25
            'JOIN-${body}2', // length 27
            'JOIN-I${body.substring(1)}', // forbidden I
            'JOIN-O${body.substring(1)}', // forbidden O
            'JOIN-0${body.substring(1)}', // forbidden 0
            'JOIN-1${body.substring(1)}', // forbidden 1
            'ROOM-$body', // wrong prefix
            'JOIN-!${body.substring(1)}', // outside alphabet
          ];
          for (final bad in badInputs) {
            expect(JoinSecret.tryParse(bad), isNull,
                reason: 'seed=$seed expected tryParse("$bad") == null');
          }
        }
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test('Fix 3.1: isDerivedRoomId rejects old-style and malformed room ids',
        () {
      expect(isDerivedRoomId('ROOM-ABC234'), isFalse);
      expect(isDerivedRoomId('ROOM-QUGXZ2J5G5G3W43N2BFE4LM8U'), isFalse);
      expect(isDerivedRoomId('ROOM-QUGXZ2J5G5G3W43N2BFE4LM8ULA'), isFalse);
      expect(isDerivedRoomId('room-qugxz2j5g5g3w43n2bfe4lm8ul'), isFalse);
      expect(isDerivedRoomId('ROOM-IUGXZ2J5G5G3W43N2BFE4LM8UL'), isFalse);
      expect(isDerivedRoomId('ROOM-0UGXZ2J5G5G3W43N2BFE4LM8UL'), isFalse);
    });
  });
}
