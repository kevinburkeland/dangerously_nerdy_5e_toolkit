import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/rules/dice/dice_roll_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/rules/dice/remote_roll_validator.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dice_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';

const _mutations = <String>[
  'missing_id',
  'empty_id',
  'long_id',
  'wrong_type_id',
  'missing_roomCode',
  'empty_roomCode',
  'lowercase_roomCode',
  'untrimmed_roomCode',
  'missing_playerName',
  'empty_playerName',
  'untrimmed_playerName',
  'long_playerName',
  'missing_timestamp',
  'zero_timestamp',
  'string_timestamp',
  'double_timestamp',
  'wrong_expireAt',
  'missing_expireAt',
  'long_formulaString',
  'wrong_type_formulaString',
  'total_below_min',
  'total_above_max',
  'wrong_type_total',
  'too_many_individualRolls',
  'wrong_elem_individualRolls',
  'empty_droppedRolls',
  'too_many_droppedRolls',
  'empty_details',
  'too_many_details',
  'long_detail_item',
  'wrong_type_isCrit',
  'wrong_type_isFumble',
  'extra_key',
];

String _expectedFieldFor(String mutation) {
  if (mutation.endsWith('_id')) return 'id';
  if (mutation.endsWith('_roomCode')) return 'roomCode';
  if (mutation.endsWith('_playerName')) return 'playerName';
  if (mutation.endsWith('_timestamp')) return 'timestamp';
  if (mutation.endsWith('_expireAt')) return 'expireAt';
  if (mutation.endsWith('_formulaString')) return 'formulaString';
  if (mutation.contains('total')) return 'total';
  if (mutation.endsWith('_individualRolls')) return 'individualRolls';
  if (mutation.endsWith('_droppedRolls')) return 'droppedRolls';
  if (mutation.contains('detail')) return 'details';
  if (mutation.endsWith('_isCrit')) return 'isCrit';
  if (mutation.endsWith('_isFumble')) return 'isFumble';
  return 'unexpectedExtraKey';
}

RoomRoll _generateValidRoll(Random rng, int seed) {
  final idLen = seed % 10 == 0
      ? 1
      : (seed % 10 == 1
          ? DiceRollLimits.maxRollIdLength
          : 1 + rng.nextInt(32));
  final id = List.filled(idLen, 'a').join();
  final roomCode = 'ROOM-${100 + rng.nextInt(900)}';
  final nameLen = seed % 10 == 2
      ? 1
      : (seed % 10 == 3
          ? DiceRollLimits.maxPlayerNameLength
          : 1 + rng.nextInt(20));
  final playerName = List.filled(nameLen, 'N').join();
  final ts = 1700000000000 + rng.nextInt(10000000);
  final formulaLen = seed % 10 == 4
      ? 0
      : (seed % 10 == 5
          ? DiceRollLimits.maxFormulaLength
          : 1 + rng.nextInt(40));
  final formula = List.filled(formulaLen, 'd').join();
  final total = seed % 10 == 6
      ? DiceRollLimits.minRollTotal
      : (seed % 10 == 7
          ? DiceRollLimits.maxRollTotal
          : rng.nextInt(2000) - 500);
  final diceCount = seed % 10 == 8
      ? 0
      : (seed % 10 == 9 ? DiceRollLimits.maxDicePerRoll : rng.nextInt(12));
  final indiv = List.generate(diceCount, (_) => 1 + rng.nextInt(20));
  final dropped = rng.nextBool()
      ? null
      : List.generate(1 + rng.nextInt(4), (_) => 1 + rng.nextInt(20));
  final details = rng.nextBool()
      ? null
      : List.generate(1 + rng.nextInt(5), (i) => 'detail-$i');
  return RoomRoll(
    id: id,
    roomCode: roomCode,
    playerName: playerName,
    timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
    formulaString: formula,
    total: total,
    individualRolls: indiv,
    droppedRolls: dropped,
    details: details,
    isCrit: rng.nextBool(),
    isFumble: rng.nextBool(),
  );
}

void _applyMutation(Map<String, Object?> map, String mutation) {
  switch (mutation) {
    case 'missing_id':
      map.remove('id');
    case 'empty_id':
      map['id'] = '';
    case 'long_id':
      map['id'] = 'x' * (DiceRollLimits.maxRollIdLength + 1);
    case 'wrong_type_id':
      map['id'] = 12345;
    case 'missing_roomCode':
      map.remove('roomCode');
    case 'empty_roomCode':
      map['roomCode'] = '';
    case 'lowercase_roomCode':
      map['roomCode'] = 'room-abc';
    case 'untrimmed_roomCode':
      map['roomCode'] = ' ROOM-ABC ';
    case 'missing_playerName':
      map.remove('playerName');
    case 'empty_playerName':
      map['playerName'] = '';
    case 'untrimmed_playerName':
      map['playerName'] = ' Alice ';
    case 'long_playerName':
      map['playerName'] = 'A' * (DiceRollLimits.maxPlayerNameLength + 1);
    case 'missing_timestamp':
      map.remove('timestamp');
    case 'zero_timestamp':
      map['timestamp'] = 0;
    case 'string_timestamp':
      map['timestamp'] = '2026-12-04T00:00:00Z';
    case 'double_timestamp':
      map['timestamp'] = 1700000000000.5;
    case 'wrong_expireAt':
      map['expireAt'] = (map['timestamp'] as int) + 1000;
    case 'missing_expireAt':
      map.remove('expireAt');
    case 'long_formulaString':
      map['formulaString'] = 'f' * (DiceRollLimits.maxFormulaLength + 1);
    case 'wrong_type_formulaString':
      map['formulaString'] = 99;
    case 'total_below_min':
      map['total'] = DiceRollLimits.minRollTotal - 1;
    case 'total_above_max':
      map['total'] = DiceRollLimits.maxRollTotal + 1;
    case 'wrong_type_total':
      map['total'] = '15';
    case 'too_many_individualRolls':
      map['individualRolls'] =
          List<int>.filled(DiceRollLimits.maxDicePerRoll + 1, 1);
    case 'wrong_elem_individualRolls':
      map['individualRolls'] = ['not-an-int'];
    case 'empty_droppedRolls':
      map['droppedRolls'] = <int>[];
    case 'too_many_droppedRolls':
      map['droppedRolls'] =
          List<int>.filled(DiceRollLimits.maxDicePerRoll + 1, 1);
    case 'empty_details':
      map['details'] = <String>[];
    case 'too_many_details':
      map['details'] =
          List<String>.filled(DiceRollLimits.maxRollDetailsCount + 1, 'x');
    case 'long_detail_item':
      map['details'] = ['d' * (DiceRollLimits.maxRollDetailLength + 1)];
    case 'wrong_type_isCrit':
      map['isCrit'] = 'true';
    case 'wrong_type_isFumble':
      map['isFumble'] = 0;
    case 'extra_key':
      map['unexpectedExtraKey'] = 'bad';
  }
}

void main() {
  group('Fix 4.1 Remote Roll Validation Law', () {
    test(
      'Fix 4.1 law (330 seeds): accepts iff unmutated, round-trips toJsonMap, refusal names field',
      () {
        final counts = <String, int>{for (final m in _mutations) m: 0};
        const totalSeeds = 330;

        for (var seed = 0; seed < totalSeeds; seed++) {
          final rng = Random(seed + 4100);
          final roll = _generateValidRoll(rng, seed);
          final raw = Map<String, Object?>.from(roll.toJsonMap());

          final applyMut = seed % 2 == 1;
          String? chosenMutation;
          if (applyMut) {
            chosenMutation = _mutations[(seed ~/ 2) % _mutations.length];
            counts[chosenMutation] = (counts[chosenMutation] ?? 0) + 1;
            _applyMutation(raw, chosenMutation);
          }

          final res = checkRemoteRoll(raw);
          if (!applyMut) {
            expect(
              res,
              isA<RemoteRollAccepted>(),
              reason: 'seed=$seed valid roll refused: $res',
            );
            final accepted = res as RemoteRollAccepted;
            expect(
              accepted.roll.toJsonMap(),
              equals(raw),
              reason: 'seed=$seed accepted roll toJsonMap mismatch',
            );
          } else {
            final expectedField = _expectedFieldFor(chosenMutation!);
            expect(
              res,
              isA<RemoteRollRefused>(),
              reason:
                  'seed=$seed change=$chosenMutation field=$expectedField was accepted',
            );
            final refused = res as RemoteRollRefused;
            expect(
              refused.field,
              equals(expectedField),
              reason:
                  'seed=$seed change=$chosenMutation expected field=$expectedField got=${refused.field}',
            );
          }
        }

        // ignore: avoid_print
        print('Fix 4.1 mutation draw counts: $counts');
        for (final entry in counts.entries) {
          expect(
            entry.value,
            greaterThan(0),
            reason: 'Mutation ${entry.key} was never drawn',
          );
        }
      },
    );

    test('Fix 4.1 control (330 seeds): with changes off, every generated valid roll is accepted', () {
      for (var seed = 0; seed < 330; seed++) {
        final rng = Random(seed + 4100);
        final roll = _generateValidRoll(rng, seed);
        final raw = Map<String, Object?>.from(roll.toJsonMap());
        final res = checkRemoteRoll(raw);
        expect(res, isA<RemoteRollAccepted>(), reason: 'seed=$seed refused: $res');
      }
    });

    test('Fix 4.1 example: largest single DiceEntry UI roll (100d1000) passes checkRemoteRoll', () {
      final entry = DiceEntry(
        dieType: DieType.custom,
        count: 100,
        customSides: 1000,
      );
      final rollResult = DiceRollResult.rollPool(
        diceEntries: [entry],
        modifier: 1000,
      );
      final roomRoll = RoomRoll.fromDiceRollResult(
        id: 'max-ui-roll-1',
        roomCode: 'ROOM-MAX',
        playerName: 'Archmage',
        result: rollResult,
      );
      final raw = Map<String, Object?>.from(roomRoll.toJsonMap());
      final res = checkRemoteRoll(raw);
      expect(res, isA<RemoteRollAccepted>());
    });

    test('Fix 5.4 law (200 seeds): serializeDiceRollHistory round-trips valid rolls and counts refused items', () {
      const mapper = RoomSyncPayloadMapper();
      for (var seed = 0; seed < 200; seed++) {
        final rng = Random(seed + 5400);
        final count = seed == 0
            ? 0
            : (seed == 1 ? DiceRollLimits.maxRollsKept : rng.nextInt(15));
        const roomCode = 'ROOM-HIST';
        final rolls = List<RoomRoll>.generate(count, (i) {
          final r = _generateValidRoll(rng, seed * 100 + i);
          return RoomRoll(
            id: 's${seed}_$i',
            roomCode: roomCode,
            playerName: r.playerName,
            timestamp: r.timestamp,
            formulaString: r.formulaString,
            total: r.total,
            individualRolls: r.individualRolls,
            droppedRolls: r.droppedRolls,
            details: r.details,
            isCrit: r.isCrit,
            isFumble: r.isFumble,
          );
        });

        final serialized = mapper.serializeDiceRollHistory(
          roomCode: roomCode,
          rolls: rolls,
          originNodeId: 'node-origin',
          originSeq: seed + 1,
          timestamp: 1700000000000 + seed,
        );
        final parsed = mapper.parsePayload(serialized);
        expect(
          parsed,
          isA<DiceRollHistorySyncMessage>(),
          reason: 'seed=$seed clean history was refused',
        );
        final hist = parsed as DiceRollHistorySyncMessage;
        expect(hist.refusedCount, equals(0), reason: 'seed=$seed refusedCount');
        expect(
          hist.rolls.map((r) => r.toJsonMap()).toList(),
          equals(rolls.map((r) => r.toJsonMap()).toList()),
          reason: 'seed=$seed round-trip mismatch',
        );

        // Now mutate a subset of items in the serialized payload and verify filtering.
        if (count > 0) {
          final envelope = jsonDecode(serialized) as Map<String, dynamic>;
          final list = (envelope['payload'] as List<dynamic>)
              .map((e) => Map<String, Object?>.from(e as Map))
              .toList();
          final expectedKeptIds = <String>[];
          var mutatedCount = 0;
          for (var i = 0; i < list.length; i++) {
            if (rng.nextInt(3) == 0) {
              // Avoid mutating roomCode to another valid uppercase roomCode, which refuses whole message.
              var mut = _mutations[rng.nextInt(_mutations.length)];
              while (mut == 'missing_roomCode' ||
                  mut == 'empty_roomCode' ||
                  mut == 'lowercase_roomCode' ||
                  mut == 'untrimmed_roomCode') {
                mut = _mutations[rng.nextInt(_mutations.length)];
              }
              _applyMutation(list[i], mut);
              mutatedCount++;
            } else {
              expectedKeptIds.add(list[i]['id'] as String);
            }
          }
          envelope['payload'] = list;
          final parsedMut = mapper.parsePayload(jsonEncode(envelope));
          expect(
            parsedMut,
            isA<DiceRollHistorySyncMessage>(),
            reason: 'seed=$seed partially mutated history was refused whole',
          );
          final histMut = parsedMut as DiceRollHistorySyncMessage;
          expect(
            histMut.refusedCount,
            equals(mutatedCount),
            reason: 'seed=$seed refusedCount mismatch',
          );
          expect(
            histMut.rolls.map((r) => r.id).toList(),
            equals(expectedKeptIds),
            reason: 'seed=$seed kept roll ids mismatch',
          );
        }
      }
    });

    test('Fix 5.4: history with maxRollsKept + 1 items is refused whole', () {
      const mapper = RoomSyncPayloadMapper();
      final rolls = List<Map<String, dynamic>>.generate(
        DiceRollLimits.maxRollsKept + 1,
        (i) => RoomRoll(
          id: 'over-$i',
          roomCode: 'ROOM-OVER',
          playerName: 'Tester',
          timestamp: DateTime.fromMillisecondsSinceEpoch(1700000000000 + i),
          formulaString: '1d20',
          total: 10,
          individualRolls: const [10],
          isCrit: false,
          isFumble: false,
        ).toJsonMap(),
      );
      final raw = jsonEncode({
        'type': 'dice_roll_history',
        'origin_node_id': 'node-a',
        'origin_seq': 1,
        'timestamp': 1700000000000,
        'roomCode': 'ROOM-OVER',
        'payload': rolls,
      });
      expect(mapper.parsePayload(raw), isA<UnknownSyncMessage>());
    });
  });
}
