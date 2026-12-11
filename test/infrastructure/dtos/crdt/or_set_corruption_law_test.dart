import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/application/ports/log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/session_graph_models.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/rules/ruleset_edition.dart';

class _RecordingLogSink implements LogSink {
  final List<String> nonFatalReasons = <String>[];

  @override
  void info(String message) {}

  @override
  void warning(String message, [Object? error]) {}

  @override
  void nonFatal(
    Object? exception,
    StackTrace? stackTrace, {
    required String sanitizedReason,
  }) {
    nonFatalReasons.add(sanitizedReason);
  }

  @override
  void fatal(
    Object? exception,
    StackTrace stackTrace, {
    required String sanitizedReason,
  }) {
    nonFatalReasons.add(sanitizedReason);
  }
}

enum _CorruptionKind {
  tombstonePtString,
  tombstoneLcMissing,
  tombstoneNodeMissing,
  tombstoneValNull,
  tombstoneValString,
  tombstoneValList,
  tombstonesFieldString,
  itemPtString,
  itemLcMissing,
  itemNodeMissing,
  itemValMissing,
}

class _SeedCase {
  const _SeedCase({
    required this.stalePeer,
    required this.authoritativeSet,
    required this.corruption,
  });

  final CrdtOrSet<String> stalePeer;
  final CrdtOrSet<String> authoritativeSet;
  final _CorruptionKind corruption;
}

_SeedCase _buildSeedCase(int seed) {
  final rng = Random(seed);
  final keySpace = <String>[
    'rule_0',
    'rule_1',
    'rule_2',
    'rule_3',
    'rule_4',
    'rule_5',
  ];
  const nodes = <String>['node_a', 'node_b', 'node_c'];

  var stalePeer = const CrdtOrSet<String>.empty();
  final addClocks = <String, HybridLogicalClock>{};

  // Every seed adds at least 2 keys so both items and tombstones are exercised.
  final addCount = 2 + rng.nextInt(keySpace.length - 1);
  final shuffled = List<String>.from(keySpace)..shuffle(rng);
  final addedKeys = shuffled.take(addCount).toList();

  for (final k in addedKeys) {
    final pt = 1700000000000 + rng.nextInt(5000);
    final lc = 1 + rng.nextInt(5);
    final node = nodes[rng.nextInt(nodes.length)];
    final clock = HybridLogicalClock(
      physicalTime: pt,
      logicalCounter: lc,
      nodeId: node,
    );
    stalePeer = stalePeer.add(k, 'val_$k', clock);
    addClocks[k] = clock;
  }

  // Remove at least 1 key at a strictly newer clock (sometimes same physicalTime
  // with higher logicalCounter, so dropping `lc` would invert causality!).
  var authoritative = stalePeer;
  final removeCount = 1 + rng.nextInt(addedKeys.length - 1);
  final toRemove = addedKeys.take(removeCount).toList();
  for (final k in toRemove) {
    final addTs = addClocks[k]!;
    final samePt = rng.nextBool();
    final removeTs = HybridLogicalClock(
      physicalTime: samePt ? addTs.physicalTime : addTs.physicalTime + 10 + rng.nextInt(1000),
      logicalCounter: samePt ? addTs.logicalCounter + 1 + rng.nextInt(3) : 1 + rng.nextInt(4),
      nodeId: nodes[rng.nextInt(nodes.length)],
    );
    authoritative = authoritative.remove(k, removeTs);
  }

  // Ensure at least one active item remains so item corruptions always mutate
  // an existing item entry.
  final keptKey = addedKeys.last;
  if (!authoritative.items.containsKey(keptKey)) {
    final addTs = addClocks[keptKey]!;
    final reAddTs = HybridLogicalClock(
      physicalTime: addTs.physicalTime + 2000,
      logicalCounter: 2,
      nodeId: 'node_a',
    );
    authoritative = authoritative.add(keptKey, 'val_${keptKey}_v2', reAddTs);
  }

  final corruption = _CorruptionKind.values[seed % _CorruptionKind.values.length];
  return _SeedCase(
    stalePeer: stalePeer,
    authoritativeSet: authoritative,
    corruption: corruption,
  );
}

Map<String, Object?> _corruptOrSetMap(
  Map<String, Object?> original,
  _CorruptionKind kind,
) {
  final copy = jsonDecode(jsonEncode(original)) as Map<String, Object?>;
  final items = copy['items'] as Map<String, Object?>;
  final tombstones = copy['tombstones'] as Map<String, Object?>;
  final firstTombKey = tombstones.keys.first;
  final firstItemKey = items.keys.first;

  switch (kind) {
    case _CorruptionKind.tombstonePtString:
      final ts = tombstones[firstTombKey]! as Map<String, Object?>;
      ts['pt'] = 'not-a-number';
    case _CorruptionKind.tombstoneLcMissing:
      final ts = tombstones[firstTombKey]! as Map<String, Object?>;
      ts.remove('lc');
    case _CorruptionKind.tombstoneNodeMissing:
      final ts = tombstones[firstTombKey]! as Map<String, Object?>;
      ts.remove('node');
    case _CorruptionKind.tombstoneValNull:
      tombstones[firstTombKey] = null;
    case _CorruptionKind.tombstoneValString:
      tombstones[firstTombKey] = 'corrupt_tombstone';
    case _CorruptionKind.tombstoneValList:
      tombstones[firstTombKey] = <Object?>[1, 2, 3];
    case _CorruptionKind.tombstonesFieldString:
      copy['tombstones'] = 'not_a_tombstones_map';
    case _CorruptionKind.itemPtString:
      final item = items[firstItemKey]! as Map<String, Object?>;
      final ts = item['ts']! as Map<String, Object?>;
      ts['pt'] = 'not-a-number';
    case _CorruptionKind.itemLcMissing:
      final item = items[firstItemKey]! as Map<String, Object?>;
      final ts = item['ts']! as Map<String, Object?>;
      ts.remove('lc');
    case _CorruptionKind.itemNodeMissing:
      final item = items[firstItemKey]! as Map<String, Object?>;
      final ts = item['ts']! as Map<String, Object?>;
      ts.remove('node');
    case _CorruptionKind.itemValMissing:
      final item = items[firstItemKey]! as Map<String, Object?>;
      item.remove('v');
  }

  return copy;
}

CampaignProfile _emptyProfile(String id) {
  final epoch = DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true);
  return CampaignProfile(
    id: id,
    name: 'Law Campaign',
    edition: const RulesetIdentifier('v2024'),
    createdAt: epoch,
    lastPlayedAt: epoch,
    roomState: const RoomNodeState.empty(),
    nodeId: 'node_a',
  );
}

void main() {
  const mapper = RoomSyncPayloadMapper();
  late LogSink? previousSink;
  late _RecordingLogSink sink;

  setUp(() {
    previousSink = LoggingService.installedSink;
    sink = _RecordingLogSink();
    LoggingService.installSink(sink);
  });

  tearDown(() {
    LoggingService.installSink(previousSink);
  });

  test(
    'OR-set corruption law: corrupted synced sets are rejected and never resurrect removed keys (150 seeds)',
    () {
      const seedCount = 150;
      final tombstoneHitsByKind = <_CorruptionKind, int>{
        for (final k in _CorruptionKind.values) k: 0,
      };
      var sideChannelNonMapChecked = 0;

      for (var seed = 0; seed < seedCount; seed++) {
        final c = _buildSeedCase(seed);
        final expectedMergedKeys =
            c.stalePeer.merge(c.authoritativeSet).items.keys.toSet();

        if (c.authoritativeSet.tombstones.isNotEmpty) {
          tombstoneHitsByKind[c.corruption] =
              tombstoneHitsByKind[c.corruption]! + 1;
        }

        // --- Path 1: OrSetDeltaSyncMessage ---
        final cleanDeltaJson = mapper.serializeOrSetDelta(
          campaignId: 'camp_$seed',
          rulesSet: c.authoritativeSet,
          originNodeId: 'node_a',
          originSeq: seed + 1,
          timestamp: 1700000005000 + seed,
        );

        // Control (a): uncorrupted delta decodes and merges cleanly.
        final cleanDeltaParsed = mapper.parsePayload(cleanDeltaJson);
        expect(
          cleanDeltaParsed,
          isA<OrSetDeltaSyncMessage>(),
          reason: 'Control (a) failed for seed=$seed: clean delta rejected',
        );
        final cleanDeltaKeys = c.stalePeer
            .merge((cleanDeltaParsed as OrSetDeltaSyncMessage).rulesSet)
            .items
            .keys
            .toSet();
        expect(
          cleanDeltaKeys,
          equals(expectedMergedKeys),
          reason: 'Control (a) merged keys mismatch for seed=$seed',
        );

        final deltaEnvelope =
            jsonDecode(cleanDeltaJson) as Map<String, Object?>;
        deltaEnvelope['payload'] = _corruptOrSetMap(
          deltaEnvelope['payload']! as Map<String, Object?>,
          c.corruption,
        );
        final corruptedDeltaJson = jsonEncode(deltaEnvelope);

        // Control (b): corruption actually changed the encoded bytes.
        expect(
          corruptedDeltaJson,
          isNot(equals(cleanDeltaJson)),
          reason: 'Control (b) failed for seed=$seed corruption=${c.corruption}',
        );

        sink.nonFatalReasons.clear();
        final corruptedDeltaParsed = mapper.parsePayload(corruptedDeltaJson);
        if (corruptedDeltaParsed is OrSetDeltaSyncMessage) {
          final mergedKeys =
              c.stalePeer.merge(corruptedDeltaParsed.rulesSet).items.keys.toSet();
          final resurrected = mergedKeys.difference(expectedMergedKeys);
          if (resurrected.isNotEmpty) {
            fail(
              'Resurrected key(s) $resurrected on OrSetDeltaSyncMessage '
              '(seed=$seed, corruption=${c.corruption.name})',
            );
          }
          fail(
            'Corrupted OrSetDeltaSyncMessage was accepted instead of rejected '
            '(seed=$seed, corruption=${c.corruption.name})',
          );
        }
        expect(
          corruptedDeltaParsed,
          isA<UnknownSyncMessage>(),
          reason: 'Expected UnknownSyncMessage for seed=$seed corruption=${c.corruption.name}',
        );
        expect(
          sink.nonFatalReasons,
          isNotEmpty,
          reason: 'Expected corrupted OrSetDeltaSyncMessage to log nonFatal '
              '(seed=$seed, corruption=${c.corruption.name})',
        );

        // --- Path 2: FullProfileSyncMessage pinned_rules_crdt side channel ---
        final profile = _emptyProfile('camp_$seed');
        final cleanFullJson = mapper.serializeFullProfileSync(
          profile: profile,
          originNodeId: 'node_a',
          originSeq: seed + 1,
          timestamp: 1700000005000 + seed,
          trackedRulesSet: c.authoritativeSet,
        );

        // Control (a): uncorrupted full profile decodes side channel cleanly.
        final cleanFullParsed = mapper.parsePayload(cleanFullJson);
        expect(
          cleanFullParsed,
          isA<FullProfileSyncMessage>(),
          reason: 'Control (a) failed for seed=$seed: clean full profile rejected',
        );
        expect(
          (cleanFullParsed as FullProfileSyncMessage).pinnedRulesDelta,
          isNotNull,
          reason: 'Control (a) failed for seed=$seed: clean side channel null',
        );

        final fullEnvelope = jsonDecode(cleanFullJson) as Map<String, Object?>;
        fullEnvelope['pinned_rules_crdt'] = _corruptOrSetMap(
          fullEnvelope['pinned_rules_crdt']! as Map<String, Object?>,
          c.corruption,
        );
        final corruptedFullJson = jsonEncode(fullEnvelope);
        expect(
          corruptedFullJson,
          isNot(equals(cleanFullJson)),
          reason: 'Control (b) failed on side channel for seed=$seed',
        );

        sink.nonFatalReasons.clear();
        final corruptedFullParsed = mapper.parsePayload(corruptedFullJson);
        if (corruptedFullParsed is FullProfileSyncMessage &&
            corruptedFullParsed.pinnedRulesDelta != null) {
          final mergedKeys = c.stalePeer
              .merge(corruptedFullParsed.pinnedRulesDelta!)
              .items
              .keys
              .toSet();
          final resurrected = mergedKeys.difference(expectedMergedKeys);
          if (resurrected.isNotEmpty) {
            fail(
              'Resurrected key(s) $resurrected on pinned_rules_crdt side channel '
              '(seed=$seed, corruption=${c.corruption.name})',
            );
          }
          fail(
            'Corrupted pinned_rules_crdt side channel was accepted instead of rejected '
            '(seed=$seed, corruption=${c.corruption.name})',
          );
        }
        expect(
          sink.nonFatalReasons,
          isNotEmpty,
          reason: 'Expected corrupted pinned_rules_crdt to log nonFatal '
              '(seed=$seed, corruption=${c.corruption.name})',
        );

        // Also check non-Map pinned_rules_crdt side channel logs and does not merge.
        if (seed < 10) {
          final nonMapEnvelope =
              jsonDecode(cleanFullJson) as Map<String, Object?>;
          nonMapEnvelope['pinned_rules_crdt'] = 'not_a_map';
          sink.nonFatalReasons.clear();
          final parsedNonMap = mapper.parsePayload(jsonEncode(nonMapEnvelope));
          expect(parsedNonMap, isA<FullProfileSyncMessage>());
          expect((parsedNonMap as FullProfileSyncMessage).pinnedRulesDelta, isNull);
          expect(
            sink.nonFatalReasons,
            isNotEmpty,
            reason: 'Non-Map pinned_rules_crdt must log nonFatal (seed=$seed)',
          );
          sideChannelNonMapChecked++;
        }
      }

      // Control (c): every corruption kind hit at least one set with a tombstone.
      for (final kind in _CorruptionKind.values) {
        expect(
          tombstoneHitsByKind[kind],
          greaterThanOrEqualTo(1),
          reason: 'Control (c) failed: ${kind.name} never hit a set with tombstones',
        );
      }
      expect(sideChannelNonMapChecked, equals(10));
      stdout.writeln(
        'OR-set corruption law control counts ($seedCount seeds): '
        '${tombstoneHitsByKind.entries.map((e) => '${e.key.name}=${e.value}').join(', ')}, '
        'sideChannelNonMap=$sideChannelNonMapChecked',
      );
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test('control: a lenient decoder that drops a broken tombstone resurrects the removed key', () {
    const t1 = HybridLogicalClock(
      physicalTime: 1000,
      logicalCounter: 0,
      nodeId: 'node_a',
    );
    const t2 = HybridLogicalClock(
      physicalTime: 2000,
      logicalCounter: 0,
      nodeId: 'node_a',
    );
    final stalePeer = const CrdtOrSet<String>.empty().add('k', 'v', t1);
    final removed = stalePeer.remove('k', t2);
    expect(stalePeer.merge(removed).items.containsKey('k'), isFalse);

    // Simulate the old lenient decoder dropping a corrupted tombstone map:
    final lenientDecoded = CrdtOrSet<String>(
      items: removed.items,
      tombstones: const <String, HybridLogicalClock>{},
    );
    expect(
      stalePeer.merge(lenientDecoded).items.containsKey('k'),
      isTrue,
      reason: 'Control must demonstrate resurrection when a tombstone is dropped',
    );
  });
}
