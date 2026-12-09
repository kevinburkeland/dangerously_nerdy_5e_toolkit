import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/application/rules/dice/dice_roll_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/party_event_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

CampaignProfile _makeProfile(List<PartyEvent> events) {
  return CampaignProfile(
    id: 'camp-skew',
    name: 'Skew Law Campaign',
    rulesetId: 'dnd5e_2024',
    nodeId: 'test-node',
    createdAt: DateTime.utc(2026, 12, 9, 12, 0),
    lastPlayedAt: DateTime.utc(2026, 12, 9, 12, 0),
    partyPurse: const PartyPurse.empty(),
    roomState: RoomNodeState(roomId: 'ROOM-SKW', roomCode: 'ROOM-SKW'),
    changeLog: events,
  );
}

void main() {
  const int nowMs = 1796817600000; // 2026-12-09T12:00:00.000Z
  const maxSkew = DiceRollLimits.maxRollFutureSkew;
  final cutoffMs = nowMs + maxSkew.inMilliseconds;

  test('Fix 2.5 law (300 seeds): future-dated remote events are refused', () {
    const int dayMs = 24 * 60 * 60 * 1000;
    for (var seed = 0; seed < 300; seed++) {
      final rng = Random(seed);
      final localCount = rng.nextInt(151); // 0..150
      final remoteCount = rng.nextInt(251); // 0..250

      final localEvents = <PartyEvent>[];
      for (var i = 0; i < localCount; i++) {
        final offsetSec = rng.nextInt(30 * 24 * 60 * 60);
        final offsetMs = offsetSec * 1000 + rng.nextInt(1000);
        final ts = DateTime.fromMillisecondsSinceEpoch(
          nowMs - offsetMs,
          isUtc: rng.nextBool(),
        );
        localEvents.add(PartyEvent(
          id: 'loc_${seed}_$i',
          roomCode: 'ROOM-SKW',
          type: 'lootAdded',
          playerName: 'PlayerA',
          details: 'Local $i',
          timestamp: ts,
        ));
      }

      final remoteEvents = <PartyEvent>[];
      for (var i = 0; i < remoteCount; i++) {
        // -30d .. +30d
        final offsetSec = rng.nextInt(60 * 24 * 60 * 60) - 30 * 24 * 60 * 60;
        final offsetMs = offsetSec * 1000 + rng.nextInt(1000);
        final ts = DateTime.fromMillisecondsSinceEpoch(
          nowMs + offsetMs,
          isUtc: rng.nextBool(),
        );
        remoteEvents.add(PartyEvent(
          id: 'rem_${seed}_$i',
          roomCode: 'ROOM-SKW',
          type: 'lootAdded',
          playerName: 'PlayerB',
          details: 'Remote $i',
          timestamp: ts,
        ));
      }

      final local = _makeProfile(localEvents);
      final remote = _makeProfile(remoteEvents);

      final filtered = filterIncomingFutureEvents(remote, nowMs: nowMs);
      final merged = CampaignProfile.join(local, filtered.profile);

      // Law (a): no stored event is dated after now + allowance
      for (final ev in merged.changeLog) {
        if (ev.timestamp.millisecondsSinceEpoch > cutoffMs) {
          fail(
            'Law (a) violated on seed=$seed: event ${ev.id} at '
            '${ev.timestamp.toIso8601String()} exceeds cutoff $cutoffMs',
          );
        }
      }

      // Law (b): stored log equals joinChangeLog(local, accepted remote)
      final acceptedRemote = remoteEvents
          .where((e) => e.timestamp.millisecondsSinceEpoch <= cutoffMs)
          .toList();
      final expected = CampaignProfile.join(
        local,
        _makeProfile(acceptedRemote),
      ).changeLog;
      expect(
        merged.changeLog,
        equals(expected),
        reason: 'Law (b) violated on seed=$seed',
      );
    }
  });

  test('Fix 2.5 reviewer example: 200 future remote events leave all 150 local events', () {
    const int dayMs = 24 * 60 * 60 * 1000;
    final localEvents = List<PartyEvent>.generate(
      150,
      (i) => PartyEvent(
        id: 'real_$i',
        roomCode: 'ROOM-SKW',
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Real $i',
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          nowMs - (150 - i) * 1000,
          isUtc: true,
        ),
      ),
    );
    final futureRemoteEvents = List<PartyEvent>.generate(
      200,
      (i) => PartyEvent(
        id: 'future_$i',
        roomCode: 'ROOM-SKW',
        type: 'lootAdded',
        playerName: 'FastClock',
        details: 'Future $i',
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          nowMs + dayMs + i * 1000,
          isUtc: true,
        ),
      ),
    );

    final filtered = filterIncomingFutureEvents(
      _makeProfile(futureRemoteEvents),
      nowMs: nowMs,
    );
    final merged = CampaignProfile.join(
      _makeProfile(localEvents),
      filtered.profile,
    );
    final realIdsLeft =
        merged.changeLog.where((e) => e.id.startsWith('real_')).length;
    expect(realIdsLeft, 150);
  });
}
