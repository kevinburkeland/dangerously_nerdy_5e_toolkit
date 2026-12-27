import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dangerously_nerdy_5e_toolkit/domain/invite_link.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';

/// Checks the Fix 4.1 invite link law against a supplied parser function so
/// both the real [InviteLink.tryParse] and a broken control can be exercised.
List<String> checkInviteLinkLaw({
  required InviteLink? Function(String input) parse,
  required List<int> seeds,
}) {
  final origins = <Uri>[
    Uri.parse('http://127.0.0.1:18765'),
    Uri.parse('https://5e.dangerouslynerdy.com'),
    Uri.parse('https://example.org/app/play'),
  ];
  final failures = <String>[];

  for (final seed in seeds) {
    final secret = JoinSecret.generateForTest(Random(seed ^ 0x41F17E01));
    final rawSecret = secret.revealForInviteLink;

    for (final kind in InviteKind.values) {
      for (final origin in origins) {
        final built = InviteLink.build(origin, kind, secret);
        if (!built.contains('/#join=$rawSecret&kind=${kind.wireName}')) {
          failures.add('seed=$seed kind=$kind origin=$origin: bad built format');
          continue;
        }

        // Full URL round-trip (with surrounding whitespace/newlines too).
        final parsed = parse('  \n$built\r\n  ');
        if (parsed == null || parsed.kind != kind || parsed.secret != secret) {
          failures.add(
            'seed=$seed kind=$kind origin=$origin: round-trip failed ($parsed)',
          );
        }
      }

      // Fragment alone (#join=... and join=...).
      final fragWithHash = '#join=$rawSecret&kind=${kind.wireName}';
      final parsedHash = parse(fragWithHash);
      if (parsedHash == null ||
          parsedHash.kind != kind ||
          parsedHash.secret != secret) {
        failures.add('seed=$seed kind=$kind: #fragment parse failed');
      }

      final fragNoHash = 'join=$rawSecret&kind=${kind.wireName}';
      final parsedNoHash = parse(fragNoHash);
      if (parsedNoHash == null ||
          parsedNoHash.kind != kind ||
          parsedNoHash.secret != secret) {
        failures.add('seed=$seed kind=$kind: bare fragment parse failed');
      }

      // Bare secret (kind is null).
      final parsedBare = parse(' $rawSecret\n');
      if (parsedBare == null ||
          parsedBare.kind != null ||
          parsedBare.secret != secret) {
        failures.add('seed=$seed kind=$kind: bare secret parse failed');
      }

      // 6 broken forms that must all return null.
      final brokenForms = <String, String>{
        'no_join': 'https://5e.dangerouslynerdy.com/#kind=${kind.wireName}',
        'two_joins':
            'https://5e.dangerouslynerdy.com/#join=$rawSecret&join=$rawSecret&kind=${kind.wireName}',
        'unknown_kind': 'https://5e.dangerouslynerdy.com/#join=$rawSecret&kind=arena',
        'extra_param':
            'https://5e.dangerouslynerdy.com/#join=$rawSecret&kind=${kind.wireName}&extra=1',
        'bad_secret':
            'https://5e.dangerouslynerdy.com/#join=JOIN-TOOSHORT&kind=${kind.wireName}',
        'query_not_fragment':
            'https://5e.dangerouslynerdy.com/?join=$rawSecret&kind=${kind.wireName}',
      };
      for (final entry in brokenForms.entries) {
        final result = parse(entry.value);
        if (result != null) {
          failures.add(
            'seed=$seed kind=$kind broken=${entry.key}: expected null, got $result',
          );
        }
      }
    }
  }

  return failures;
}

/// Broken control parser that ignores `kind` (accepts unknown `kind`).
InviteLink? _brokenControlIgnoringKind(String input) {
  final trimmed = input.trim();
  final idx = trimmed.indexOf('#');
  final frag = idx >= 0 ? trimmed.substring(idx + 1) : trimmed;
  final parts = frag.split('&');
  for (final p in parts) {
    if (p.startsWith('join=')) {
      final secret = JoinSecret.tryParse(p.substring(5));
      if (secret != null) {
        return InviteLink(secret: secret, kind: InviteKind.campaign);
      }
    }
  }
  return InviteLink.tryParse(input);
}

void main() {
  final seeds = List<int>.generate(100, (i) => 1000 + i);

  group('Fix 4.1: InviteLink law and control', () {
    test(
      'Fix 4.1 law: 100 seeds x both kinds x 3 origins round-trip and reject 6 broken forms',
      () {
        final failures = checkInviteLinkLaw(
          parse: InviteLink.tryParse,
          seeds: seeds,
        );
        expect(failures, isEmpty, reason: failures.take(10).join('\n'));
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test(
      'Fix 4.1 control: a reader ignoring kind is caught on unknown_kind',
      () {
        final failures = checkInviteLinkLaw(
          parse: _brokenControlIgnoringKind,
          seeds: const [1000],
        );
        expect(
          failures.any((f) => f.contains('broken=unknown_kind')),
          isTrue,
          reason: 'Control must fail on unknown_kind: $failures',
        );
      },
      timeout: const Timeout(Duration(seconds: 15)),
    );
  });
}
