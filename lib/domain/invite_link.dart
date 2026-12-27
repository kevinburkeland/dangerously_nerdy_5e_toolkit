import 'package:meta/meta.dart';

import 'utils/join_secret.dart';

/// Whether an invite link targets a campaign room or a standalone dice room.
enum InviteKind {
  campaign('campaign'),
  dice('dice');

  const InviteKind(this.wireName);

  final String wireName;

  static InviteKind? tryParse(String raw) {
    for (final value in InviteKind.values) {
      if (value.wireName == raw) return value;
    }
    return null;
  }
}

/// Canonical invite link builder and parser.
///
/// Format: `<origin>/#join=<JOIN-secret>&kind=<campaign|dice>`.
/// The fragment is never sent to the web server.
@immutable
final class InviteLink {
  const InviteLink({
    required this.secret,
    required this.kind,
  });

  final JoinSecret secret;
  final InviteKind? kind;

  /// Builds a canonical invite URL for [origin], [kind], and [secret].
  static String build(Uri origin, InviteKind kind, JoinSecret secret) {
    final normalizedOrigin = _normalizeOrigin(origin);
    return '$normalizedOrigin/#join=${secret.revealForInviteLink}&kind=${kind.wireName}';
  }

  static String _normalizeOrigin(Uri origin) {
    if (!origin.hasScheme || origin.host.isEmpty) {
      throw ArgumentError.value(
        origin,
        'origin',
        'Invite link origin must include a scheme and host',
      );
    }
    return origin.origin;
  }

  /// Parses a full invite URL (from any origin), a fragment alone (`#join=...`
  /// or `join=...`), or a bare `JOIN-...` secret.
  ///
  /// Returns `null` (never throws) on any malformed input, missing `join`,
  /// duplicate `join` or `kind`, unknown `kind`, unexpected extra parameter, or
  /// invalid [JoinSecret].
  static InviteLink? tryParse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    // Bare secret: kind is null so the target dialog decides.
    final bareSecret = JoinSecret.tryParse(trimmed);
    if (bareSecret != null) {
      return InviteLink(secret: bareSecret, kind: null);
    }

    final String fragment;
    final hashIndex = trimmed.indexOf('#');
    if (hashIndex != -1) {
      fragment = trimmed.substring(hashIndex + 1);
    } else if (trimmed.contains('://')) {
      // Full URL without a fragment has no #join=... secret.
      return null;
    } else {
      fragment = trimmed;
    }

    if (fragment.isEmpty) return null;

    String? rawJoin;
    String? rawKind;
    var seenJoin = false;
    var seenKind = false;

    for (final part in fragment.split('&')) {
      if (part.isEmpty) return null;
      final eqIndex = part.indexOf('=');
      if (eqIndex <= 0) return null;
      final key = part.substring(0, eqIndex);
      final value = part.substring(eqIndex + 1);
      if (value.isEmpty) return null;

      if (key == 'join') {
        if (seenJoin) return null;
        seenJoin = true;
        rawJoin = value;
      } else if (key == 'kind') {
        if (seenKind) return null;
        seenKind = true;
        rawKind = value;
      } else {
        // Any other parameter is rejected.
        return null;
      }
    }

    if (!seenJoin || rawJoin == null) return null;

    final secret = JoinSecret.tryParse(rawJoin);
    if (secret == null) return null;

    InviteKind? kind;
    if (seenKind) {
      kind = InviteKind.tryParse(rawKind!);
      if (kind == null) return null;
    }

    return InviteLink(secret: secret, kind: kind);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InviteLink && other.secret == secret && other.kind == kind;

  @override
  int get hashCode => Object.hash(secret, kind);

  @override
  String toString() => 'InviteLink(kind: $kind, roomId: ${secret.roomId})';
}
