import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import 'secure_random.dart';

/// Cryptographic join secret (`JOIN-` + 26 characters from the 32-character
/// unambiguous Crockford-style alphabet = 130 random bits).
///
/// The server-visible room identifier is derived one-way via HMAC-SHA256 so the
/// server and Firestore paths never see the join secret.
@immutable
final class JoinSecret {
  static const String alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const int bodyLength = 26;
  static const String prefix = 'JOIN-';
  static const String roomIdPrefix = 'ROOM-';
  static const String derivationKey = 'dn5e-room-id-v1';

  static final List<int> _derivationKeyBytes = utf8.encode(derivationKey);
  static final RegExp _bodyPattern = RegExp(r'^[2-9A-HJ-NP-Z]{26}$');
  static final RegExp derivedRoomIdPattern =
      RegExp(r'^ROOM-[2-9A-HJ-NP-Z]{26}$');

  final String _body;

  const JoinSecret._(this._body);

  /// Generates a fresh 130-bit join secret using the platform CSPRNG.
  factory JoinSecret.generate() => JoinSecret._fromRandom(secureRandom);

  /// Generates a join secret from a caller-supplied [Random] (for deterministic
  /// test laws only; production callers must use [JoinSecret.generate]).
  @visibleForTesting
  factory JoinSecret.generateForTest(Random rng) => JoinSecret._fromRandom(rng);

  factory JoinSecret._fromRandom(Random rng) {
    final buf = StringBuffer();
    for (var i = 0; i < bodyLength; i++) {
      buf.write(alphabet[rng.nextInt(alphabet.length)]);
    }
    return JoinSecret._(buf.toString());
  }

  /// Parses `JOIN-<26>` or a bare 26-character body (trimming whitespace and
  /// uppercasing). Returns `null` for any invalid input; never throws.
  static JoinSecret? tryParse(String raw) {
    final normalized = raw.trim().toUpperCase();
    final body = normalized.startsWith(prefix)
        ? normalized.substring(prefix.length)
        : normalized;
    if (body.length != bodyLength || !_bodyPattern.hasMatch(body)) {
      return null;
    }
    return JoinSecret._(body);
  }

  /// Derives the server-visible room id:
  /// `ROOM-` + 26 5-bit alphabet symbols from the MSB-first prefix of
  /// `HMAC-SHA256(key = 'dn5e-room-id-v1', message = body)`.
  String get roomId {
    final mac = Hmac(sha256, _derivationKeyBytes).convert(utf8.encode(_body));
    return '$roomIdPrefix${_encode26(mac.bytes)}';
  }

  /// Reveals the full `JOIN-<26>` token exclusively for invite-link assembly
  /// and local-only storage.
  String get revealForInviteLink => '$prefix$_body';

  static String _encode26(List<int> bytes) {
    final buf = StringBuffer();
    var bitBuffer = 0;
    var bitsInBuffer = 0;
    var byteIndex = 0;
    for (var i = 0; i < bodyLength; i++) {
      while (bitsInBuffer < 5) {
        bitBuffer = (bitBuffer << 8) | (bytes[byteIndex++] & 0xff);
        bitsInBuffer += 8;
      }
      bitsInBuffer -= 5;
      final value = (bitBuffer >> bitsInBuffer) & 0x1f;
      buf.write(alphabet[value]);
    }
    return buf.toString();
  }

  @override
  String toString() => 'JoinSecret(hidden)';

  @override
  bool operator ==(Object other) => other is JoinSecret && other._body == _body;

  @override
  int get hashCode => _body.hashCode;
}

/// Returns true iff [code] has the derived `ROOM-<26>` shape.
bool isDerivedRoomId(String code) =>
    JoinSecret.derivedRoomIdPattern.hasMatch(code);
