import 'dart:convert';
import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_limits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';

class _LootMutationSpec {
  final String name;
  final String expectedField;
  final String Function(Map<String, Object?> map, Random rng) mutate;

  const _LootMutationSpec({
    required this.name,
    required this.expectedField,
    required this.mutate,
  });
}

String _randToken(Random rng, int minLen, int maxLen) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789-_';
  final len = minLen + rng.nextInt(maxLen - minLen + 1);
  final buf = StringBuffer();
  for (var i = 0; i < len; i++) {
    buf.write(chars[rng.nextInt(chars.length)]);
  }
  return buf.toString();
}

PartyLootItem _generateValidItem(Random rng, String lootId) {
  final categories = PartyLootLimits.allowedCategories.toList();
  final category = categories[rng.nextInt(categories.length)];
  final requiresAttunement = rng.nextBool();
  final isAttuned = requiresAttunement && rng.nextBool();
  final isArchived = rng.nextBool();
  final createdAt = DateTime.utc(2026, 1, 1).add(Duration(minutes: rng.nextInt(50000)));
  final expiresAt = createdAt.add(const Duration(days: 30));

  final namePick = rng.nextInt(4);
  final name = switch (namePick) {
    0 => 'A',
    1 => 'X' * PartyLootLimits.maxLootNameLength,
    2 => 'X' * (PartyLootLimits.maxLootNameLength - 1),
    _ => 'Silver Ring ${_randToken(rng, 2, 10)}',
  };

  final countPick = rng.nextInt(4);
  final count = switch (countPick) {
    0 => PartyLootLimits.minLootCount,
    1 => PartyLootLimits.maxLootCount,
    2 => PartyLootLimits.maxLootCount - 1,
    _ => 1 + rng.nextInt(25),
  };

  final gpPick = rng.nextInt(4);
  final gpValue = switch (gpPick) {
    0 => PartyLootLimits.minLootGpValue,
    1 => PartyLootLimits.maxLootGpValue,
    2 => 500.0,
    _ => (rng.nextInt(10000) / 10.0),
  };

  final descPick = rng.nextInt(3);
  final String? description = switch (descPick) {
    0 => null,
    1 => 'D' * PartyLootLimits.maxLootDescriptionLength,
    _ => 'Fine crafted item ${_randToken(rng, 3, 12)}',
  };

  return PartyLootItem(
    id: lootId,
    name: name,
    category: category,
    count: count,
    gpValue: gpValue,
    description: description,
    claimedByPlayer: rng.nextBool() ? 'Lyra ${_randToken(rng, 2, 8)}' : null,
    isIdentified: rng.nextBool(),
    requiresAttunement: requiresAttunement,
    isAttuned: isAttuned,
    isArchived: isArchived,
    archivedBy: isArchived && rng.nextBool() ? 'DM ${_randToken(rng, 2, 6)}' : null,
    archivedAt: isArchived && rng.nextBool() ? createdAt.add(const Duration(hours: 2)) : null,
    sourceTableOrMonster: rng.nextBool() ? 'Treasure Hoard ${_randToken(rng, 2, 8)}' : null,
    createdAt: createdAt,
    expiresAt: expiresAt,
  );
}

List<_LootMutationSpec> _buildLootMutationSpecs() {
  String enc(Map<String, Object?> m) => jsonEncode(m);
  return [
    _LootMutationSpec(
      name: 'root_list',
      expectedField: 'root',
      mutate: (_, _) => jsonEncode([1, 2, 3]),
    ),
    _LootMutationSpec(
      name: 'extra_key',
      expectedField: 'bogusKey',
      mutate: (m, _) => enc({...m, 'bogusKey': 1}),
    ),
    _LootMutationSpec(
      name: 'hasConflict_key',
      expectedField: 'hasConflict',
      mutate: (m, _) => enc({...m, 'hasConflict': false}),
    ),
    _LootMutationSpec(
      name: 'null_value',
      expectedField: 'description',
      mutate: (m, _) => enc({...m, 'description': null}),
    ),
    _LootMutationSpec(
      name: 'missing_name',
      expectedField: 'name',
      mutate: (m, _) => enc(Map<String, Object?>.from(m)..remove('name')),
    ),
    _LootMutationSpec(
      name: 'id_mismatch',
      expectedField: 'id',
      mutate: (m, _) => enc({...m, 'id': 'different_loot_id'}),
    ),
    _LootMutationSpec(
      name: 'name_untrimmed',
      expectedField: 'name',
      mutate: (m, _) => enc({...m, 'name': ' Silver Ring '}),
    ),
    _LootMutationSpec(
      name: 'name_too_long',
      expectedField: 'name',
      mutate: (m, _) => enc({...m, 'name': 'N' * (PartyLootLimits.maxLootNameLength + 1)}),
    ),
    _LootMutationSpec(
      name: 'unknown_category',
      expectedField: 'category',
      mutate: (m, _) => enc({...m, 'category': 'artifact'}),
    ),
    _LootMutationSpec(
      name: 'count_zero',
      expectedField: 'count',
      mutate: (m, _) => enc({...m, 'count': 0}),
    ),
    _LootMutationSpec(
      name: 'count_over_max',
      expectedField: 'count',
      mutate: (m, _) => enc({...m, 'count': PartyLootLimits.maxLootCount + 1}),
    ),
    _LootMutationSpec(
      name: 'count_fractional',
      expectedField: 'count',
      mutate: (m, _) => enc({...m, 'count': 1.5}),
    ),
    _LootMutationSpec(
      name: 'gp_negative',
      expectedField: 'gpValue',
      mutate: (m, _) => enc({...m, 'gpValue': -1.0}),
    ),
    _LootMutationSpec(
      name: 'gp_over_max',
      expectedField: 'gpValue',
      mutate: (m, _) => enc({...m, 'gpValue': PartyLootLimits.maxLootGpValue + 1}),
    ),
    _LootMutationSpec(
      name: 'description_too_long',
      expectedField: 'description',
      mutate: (m, _) => enc({
        ...m,
        'description': 'D' * (PartyLootLimits.maxLootDescriptionLength + 1),
      }),
    ),
    _LootMutationSpec(
      name: 'claimedByPlayer_untrimmed',
      expectedField: 'claimedByPlayer',
      mutate: (m, _) => enc({...m, 'claimedByPlayer': ' Lyra '}),
    ),
    _LootMutationSpec(
      name: 'attuned_without_requires',
      expectedField: 'isAttuned',
      mutate: (m, _) => enc({...m, 'requiresAttunement': false, 'isAttuned': true}),
    ),
    _LootMutationSpec(
      name: 'archivedBy_when_not_archived',
      expectedField: 'archivedBy',
      mutate: (m, _) => enc({...m, 'isArchived': false, 'archivedBy': 'DM'}),
    ),
    _LootMutationSpec(
      name: 'createdAt_unreadable',
      expectedField: 'createdAt',
      mutate: (m, _) => enc({...m, 'createdAt': 'not-a-date'}),
    ),
    _LootMutationSpec(
      name: 'expiresAt_too_long',
      expectedField: 'expiresAt',
      mutate: (m, _) => enc({...m, 'expiresAt': '2026-01-01T00:00:00.000000000000000000000Z'}),
    ),
  ];
}

void main() {
  group('Fix 5.1: PartyLootItem codec and strict check laws', () {
    test('control: unmodified valid items are accepted across 330 seeds', () {
      for (var seed = 1; seed <= 330; seed++) {
        final rng = Random(seed * 3571 + 11);
        final lootId = 'loot_${seed}_${_randToken(rng, 4, 8)}';
        final item = _generateValidItem(rng, lootId);
        final encoded = encodeLootItem(item);
        final result = checkLootItem(lootId: lootId, itemJson: encoded);
        if (result is PartyLootRefused) {
          fail('Control seed $seed refused valid item: field=${result.field}, reason=${result.reason}');
        }
      }
    });

    test('Fix 5.1 law: checkLootItem accepts iff unmodified, round-trips exact JSON, and names mutated field across 360 seeds', () {
      final specs = _buildLootMutationSpecs();
      final drawCounts = <String, int>{for (final s in specs) s.name: 0};

      for (var seed = 1; seed <= 360; seed++) {
        final rng = Random(seed * 5381 + 7);
        final lootId = 'loot_${seed}_${_randToken(rng, 4, 8)}';
        final item = _generateValidItem(rng, lootId);
        final encoded = encodeLootItem(item);

        // Leave unmodified on 1 out of 5 seeds; mutate on 4 out of 5.
        final doMutate = seed % 5 != 0;
        if (!doMutate) {
          final result = checkLootItem(lootId: lootId, itemJson: encoded);
          if (result is! PartyLootAccepted) {
            fail('Seed $seed (unmodified): expected Accepted, got $result');
          }
          expect(
            encodeLootItem(result.item),
            equals(encoded),
            reason: 'Seed $seed law (b): re-encoding accepted item must match input JSON exactly',
          );
        } else {
          final spec = specs[rng.nextInt(specs.length)];
          drawCounts[spec.name] = drawCounts[spec.name]! + 1;
          final map = Map<String, Object?>.from(jsonDecode(encoded) as Map);
          final mutatedJson = spec.mutate(map, rng);
          final result = checkLootItem(lootId: lootId, itemJson: mutatedJson);
          if (result is! PartyLootRefused) {
            fail(
              'Seed $seed law (a): mutation "${spec.name}" (field=${spec.expectedField}) was unexpectedly accepted',
            );
          }
          expect(
            result.field,
            equals(spec.expectedField),
            reason: 'Seed $seed law (c): mutation "${spec.name}" expected field ${spec.expectedField}, got ${result.field}',
          );
        }
      }

      for (final entry in drawCounts.entries) {
        expect(
          entry.value,
          greaterThan(0),
          reason: 'Mutation "${entry.key}" was never drawn',
        );
      }
      printOnFailure('Fix 5.1 draw counts: $drawCounts');
    });

    test('Fix 5.1 encoder law: checkLootItem accepts encodeLootItem for wild out-of-bounds items across 330 seeds', () {
      for (var seed = 1; seed <= 330; seed++) {
        final rng = Random(seed * 8191 + 19);
        final lootId = 'loot_wild_$seed';
        final now = DateTime.utc(2026, 12, 7);
        final item = PartyLootItem(
          id: rng.nextBool() ? lootId : 'wrong_$seed',
          name: rng.nextBool()
              ? '  ${'N' * (PartyLootLimits.maxLootNameLength + 50)}  '
              : (rng.nextBool() ? '' : '   '),
          category: rng.nextBool() ? 'unknown_cat' : 'gem',
          count: rng.nextBool() ? -5 : PartyLootLimits.maxLootCount + 500,
          gpValue: rng.nextBool() ? -10.0 : PartyLootLimits.maxLootGpValue + 1000,
          description: rng.nextBool()
              ? 'D' * (PartyLootLimits.maxLootDescriptionLength + 200)
              : '   ',
          claimedByPlayer: rng.nextBool()
              ? '  ${'P' * (PartyLootLimits.maxLootPlayerNameLength + 20)}  '
              : '   ',
          isIdentified: rng.nextBool(),
          requiresAttunement: false,
          isAttuned: rng.nextBool(),
          isArchived: rng.nextBool(),
          archivedBy: rng.nextBool() ? '  DM  ' : null,
          archivedAt: rng.nextBool() ? now : null,
          sourceTableOrMonster: '  ${'S' * (PartyLootLimits.maxLootSourceLength + 20)}  ',
          createdAt: now,
          expiresAt: now.add(const Duration(days: 30)),
        );
        final encoded = encodeLootItem(item);
        final result = checkLootItem(lootId: item.id, itemJson: encoded);
        if (result is PartyLootRefused) {
          fail(
            'Wild encoder seed $seed refused: field=${result.field}, reason=${result.reason}',
          );
        }
      }
    });

    test('Fix 5.1 max-limits item fits >= 2x inside core maxPartyLootItemLength', () {
      final now = DateTime.utc(2026, 12, 7, 12, 0, 0);
      final maxItem = PartyLootItem(
        id: 'i' * PartyLootLimits.maxLootIdLength,
        name: 'N' * PartyLootLimits.maxLootNameLength,
        category: 'magicItem',
        count: PartyLootLimits.maxLootCount,
        gpValue: PartyLootLimits.maxLootGpValue,
        description: 'D' * PartyLootLimits.maxLootDescriptionLength,
        claimedByPlayer: 'P' * PartyLootLimits.maxLootPlayerNameLength,
        isIdentified: true,
        requiresAttunement: true,
        isAttuned: true,
        isArchived: true,
        archivedBy: 'A' * PartyLootLimits.maxLootPlayerNameLength,
        archivedAt: now,
        sourceTableOrMonster: 'S' * PartyLootLimits.maxLootSourceLength,
        createdAt: now,
        expiresAt: now.add(const Duration(days: 30)),
      );
      final encoded = encodeLootItem(maxItem);
      final check = checkLootItem(lootId: maxItem.id, itemJson: encoded);
      expect(check, isA<PartyLootAccepted>());
      expect(
        encoded.length * 2,
        lessThanOrEqualTo(CampaignProfile.maxPartyLootItemLength),
        reason:
            'Encoded max-limits item (${encoded.length} chars) * 2 exceeds core maxPartyLootItemLength (${CampaignProfile.maxPartyLootItemLength})',
      );
    });
  });
}
