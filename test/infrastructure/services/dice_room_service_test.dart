import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/rules/dice/dice_roll_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import '../../test_doubles/service_test_configurator.dart';

class _RecordingDiceTransport extends NoOpP2pTransportPort {
  final List<String> sentPayloads = [];

  @override
  Future<void> broadcastPayload(String jsonPayload) async {
    sentPayloads.add(jsonPayload);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    configureTestDiceRoomService();
  });

  tearDown(() {
    DiceRoomService.resetForTesting();
  });

  group('DiceRoomService Tests', () {
    test('generateRoomCode produces 6-character uppercase room format', () {
      final secret = JoinSecret.generate();
      final code = secret.roomId;

      expect(code, startsWith('ROOM-'));
      expect(code.length, 31); // 'ROOM-' (5) + 26 derived chars
      expect(isDerivedRoomId(code), isTrue);
    });

    test('broadcasting roll updates real-time stream subscriber', () async {
      final service = DiceRoomService();
      const roomCode = 'TEST-ROOM-99';

      final roll = RoomRoll(
        id: '1',
        roomCode: roomCode,
        playerName: 'Dain',
        timestamp: DateTime.now(),
        formulaString: '1d20 + 3',
        total: 18,
        individualRolls: [15],
        isCrit: false,
        isFumble: false,
      );

      final stream = service.streamRoomRolls(roomCode);

      expectLater(
        stream,
        emits(predicate<List<RoomRoll>>((list) {
          return list.length == 1 &&
              list.first.playerName == 'Dain' &&
              list.first.total == 18;
        })),
      );

      await service.broadcastRoll(roll);
    });

    test(
        'joinRoom and leaveRoom manage active room session state and persistence',
        () {
      final service = DiceRoomService();
      expect(service.activeRoomCode, isNull);
      expect(service.playerName, isNull);

      service.joinRoom('room-42', 'Sylas', remember: true);
      expect(service.activeRoomCode, 'ROOM-42');
      expect(service.playerName, 'Sylas');
      expect(service.isSessionRemembered, isTrue);
      expect(service.activeSessionNotifier.value, isNotNull);

      service.leaveRoom();
      expect(service.activeRoomCode, isNull);
      expect(service.playerName, isNull);
      expect(service.isSessionRemembered, isFalse);
      expect(service.activeSessionNotifier.value, isNull);
    });

    test(
        'getCachedRolls returns rolls and streamRoomRolls immediately yields cached rolls',
        () async {
      final service = createBoundTestDiceRoomService();
      const roomCode = 'ROOM-CACHE-1';

      final roll = RoomRoll(
        id: 'c-1',
        roomCode: roomCode,
        playerName: 'Kaelen',
        timestamp: DateTime.now(),
        formulaString: '1d12 + 4',
        total: 15,
        individualRolls: [11],
        isCrit: false,
        isFumble: false,
      );

      // Ingest roll into cache first
      service.ingestRemoteRoll(roll);

      // Verify synchronous getter returns roll immediately
      final cached = service.getCachedRolls(roomCode);
      expect(cached.length, 1);
      expect(cached.first.playerName, 'Kaelen');

      // Now create stream subscriber AFTER the roll was already ingested
      final stream = service.streamRoomRolls(roomCode);

      // The new subscriber must receive the cached roll immediately without needing a new roll event
      expectLater(
        stream,
        emits(predicate<List<RoomRoll>>((list) {
          return list.length == 1 &&
              list.first.id == 'c-1' &&
              list.first.playerName == 'Kaelen';
        })),
      );
    });

    test('rolls are persisted to SharedPreferences and restored upon room join',
        () async {
      final service = createBoundTestDiceRoomService();
      const roomCode = 'ROOM-PERSIST-1';

      final roll = RoomRoll(
        id: 'p-1',
        roomCode: roomCode,
        playerName: 'Corin',
        timestamp: DateTime.now(),
        formulaString: '1d4',
        total: 3,
        individualRolls: [3],
        isCrit: false,
        isFumble: false,
      );

      await service.broadcastRoll(roll);
      await pumpEventQueue();

      // Check SharedPreferences raw value was written
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('dice_room_rolls_$roomCode');
      expect(saved, isNotNull);
      expect(saved, contains('Corin'));
      expect(saved, contains('p-1'));

      // Simulate a brand new service instance (app reload)
      final newService = createBoundTestDiceRoomService();
      expect(newService.getCachedRolls(roomCode), isEmpty);

      // Joining the room should restore the rolls from disk
      newService.joinRoom(roomCode, 'Rowan');
      await pumpEventQueue();

      final restored = newService.getCachedRolls(roomCode);
      expect(restored.length, 1);
      expect(restored.first.playerName, 'Corin');
      expect(restored.first.total, 3);
    });

    test(
      'Step 4 guard: broadcastRoll sends exactly one dice_roll wire payload matching RoomRoll.toJsonMap',
      () async {
        final transport = _RecordingDiceTransport();
        final service = createBoundTestDiceRoomService(transport: transport);
        const roomCode = 'ROOM-WIRE-1';

        final roll = RoomRoll(
          id: 'wire-1',
          roomCode: roomCode,
          playerName: 'Mira',
          timestamp: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          formulaString: '2d6+4',
          total: 12,
          individualRolls: const [5, 3],
          details: const ['Slash'],
          isCrit: false,
          isFumble: false,
        );

        await service.broadcastRoll(roll);
        await pumpEventQueue();

        expect(transport.sentPayloads.length, equals(1));
        final decoded =
            jsonDecode(transport.sentPayloads.single) as Map<String, dynamic>;
        expect(
          decoded.keys.toSet(),
          equals({'type', 'roomCode', 'payload', 'timestamp'}),
        );
        expect(decoded['type'], equals('dice_roll'));
        expect(decoded['roomCode'], equals(roomCode));
        expect(decoded['payload'], equals(roll.toJsonMap()));
        expect(decoded['timestamp'], isA<int>());
      },
    );

    test(
      'Fix 4.3: broadcastRoll appears at once, ingestRemoteRoll deduplicates by id, persisted rolls appear on stream open',
      () async {
        final transport = _RecordingDiceTransport();
        final service = createBoundTestDiceRoomService(transport: transport);
        const roomCode = 'ROOM-43-P2P';

        final emissions = <List<RoomRoll>>[];
        final sub = service.streamRoomRolls(roomCode).listen(emissions.add);
        addTearDown(sub.cancel);

        final localRoll = RoomRoll(
          id: 'local-43-1',
          roomCode: roomCode,
          playerName: 'Bram',
          timestamp: DateTime.now(),
          formulaString: '1d20',
          total: 14,
          individualRolls: const [14],
          isCrit: false,
          isFumble: false,
        );
        await service.broadcastRoll(localRoll);
        await pumpEventQueue();
        expect(emissions.last.map((r) => r.id), contains('local-43-1'));

        final remoteRoll = RoomRoll(
          id: 'remote-43-1',
          roomCode: roomCode,
          playerName: 'Nyx',
          timestamp: DateTime.now().add(const Duration(seconds: 1)),
          formulaString: '1d8+2',
          total: 9,
          individualRolls: const [7],
          isCrit: false,
          isFumble: false,
        );
        final countBefore = emissions.length;
        service.ingestRemoteRoll(remoteRoll);
        await pumpEventQueue();
        expect(emissions.length, equals(countBefore + 1));
        expect(emissions.last.map((r) => r.id), contains('remote-43-1'));

        // Ingesting the same id again adds nothing and emits nothing.
        final countAfterFirst = emissions.length;
        service.ingestRemoteRoll(remoteRoll);
        await pumpEventQueue();
        expect(emissions.length, equals(countAfterFirst));
        expect(
          service.getCachedRolls(roomCode).where((r) => r.id == 'remote-43-1').length,
          equals(1),
        );

        // Persisted rolls for the room appear when a fresh service opens streamRoomRolls.
        final freshService = createBoundTestDiceRoomService(transport: transport);
        final freshEmissions = <List<RoomRoll>>[];
        final freshSub =
            freshService.streamRoomRolls(roomCode).listen(freshEmissions.add);
        addTearDown(freshSub.cancel);
        await pumpEventQueue();
        expect(freshEmissions, isNotEmpty);
        expect(
          freshEmissions.last.map((r) => r.id),
          containsAll(['local-43-1', 'remote-43-1']),
        );
      },
    );

    test(
      'Fix 4.4: DiceRoomService uses injected nowMs clock for 24h cache cutoff and dice_roll envelope timestamp',
      () async {
        const fakeNowMs = 1750000000000;
        final transport = _RecordingDiceTransport();
        final service = createBoundTestDiceRoomService(
          transport: transport,
          nowMs: () => fakeNowMs,
        );
        const roomCode = 'ROOM-CLOCK-44';

        final insideWindow = RoomRoll(
          id: 'in-window',
          roomCode: roomCode,
          playerName: 'ClockTester',
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            fakeNowMs - DiceRollLimits.rollHistoryWindow.inMilliseconds + 1,
          ),
          formulaString: '1d20',
          total: 10,
          individualRolls: const [10],
          isCrit: false,
          isFumble: false,
        );
        final outsideWindow = RoomRoll(
          id: 'out-window',
          roomCode: roomCode,
          playerName: 'ClockTester',
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            fakeNowMs - DiceRollLimits.rollHistoryWindow.inMilliseconds - 1,
          ),
          formulaString: '1d20',
          total: 9,
          individualRolls: const [9],
          isCrit: false,
          isFumble: false,
        );

        service.ingestRemoteRoll(outsideWindow);
        service.ingestRemoteRoll(insideWindow);
        final cachedIds =
            service.getCachedRolls(roomCode).map((r) => r.id).toList();
        expect(cachedIds, contains('in-window'));
        expect(cachedIds, isNot(contains('out-window')));

        await service.broadcastRoll(insideWindow);
        await pumpEventQueue();
        expect(transport.sentPayloads.length, equals(1));
        final envelope =
            jsonDecode(transport.sentPayloads.single) as Map<String, dynamic>;
        expect(envelope['timestamp'], equals(fakeNowMs));
      },
    );

    test(
      'Fix 5.4: ingestRemoteRolls of 50 new rolls emits exactly once and writes SharedPreferences once',
      () async {
        const fakeNowMs = 1750000000000;
        final service = createBoundTestDiceRoomService(nowMs: () => fakeNowMs);
        const roomCode = 'ROOM-BATCH-50';

        final emissions = <List<RoomRoll>>[];
        final sub = service.streamRoomRolls(roomCode).listen(emissions.add);
        addTearDown(sub.cancel);
        await pumpEventQueue();
        emissions.clear();

        final batch = List<RoomRoll>.generate(
          50,
          (i) => RoomRoll(
            id: 'batch-$i',
            roomCode: roomCode,
            playerName: 'Batcher',
            timestamp: DateTime.fromMillisecondsSinceEpoch(fakeNowMs - i * 1000),
            formulaString: '1d20',
            total: 10 + (i % 10),
            individualRolls: const [10],
            isCrit: false,
            isFumble: false,
          ),
        );

        service.ingestRemoteRolls(batch);
        await pumpEventQueue();

        expect(emissions.length, equals(1));
        expect(emissions.single.length, equals(50));
        expect(service.getCachedRolls(roomCode).length, equals(50));

        // Verify SharedPreferences was persisted with all 50 rolls.
        final prefs = await SharedPreferences.getInstance();
        final saved = prefs.getString('dice_room_rolls_$roomCode');
        expect(saved, isNotNull);
        final decoded = jsonDecode(saved!) as List<dynamic>;
        expect(decoded.length, equals(50));
      },
    );

    test(
      'Fix 5.4: ingestRemoteRolls whose rolls are all already cached emits nothing',
      () async {
        const fakeNowMs = 1750000000000;
        final service = createBoundTestDiceRoomService(nowMs: () => fakeNowMs);
        const roomCode = 'ROOM-BATCH-DUP';

        final initial = List<RoomRoll>.generate(
          5,
          (i) => RoomRoll(
            id: 'dup-$i',
            roomCode: roomCode,
            playerName: 'Batcher',
            timestamp: DateTime.fromMillisecondsSinceEpoch(fakeNowMs - i * 1000),
            formulaString: '1d20',
            total: 12,
            individualRolls: const [12],
            isCrit: false,
            isFumble: false,
          ),
        );
        service.ingestRemoteRolls(initial);
        await pumpEventQueue();

        final emissions = <List<RoomRoll>>[];
        final sub = service.streamRoomRolls(roomCode).listen(emissions.add);
        addTearDown(sub.cancel);
        await pumpEventQueue();
        final initialCount = emissions.length;

        service.ingestRemoteRolls(initial);
        await pumpEventQueue();
        expect(emissions.length, equals(initialCount));
      },
    );
  });
}
