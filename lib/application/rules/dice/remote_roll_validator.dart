import 'package:meta/meta.dart';
import 'package:vtt_engine_core/models/room_roll.dart';

import 'dice_roll_limits.dart';

/// Result of checking a raw remote `dice_roll` payload map.
@immutable
sealed class RemoteRollCheckResult {
  const RemoteRollCheckResult();
}

/// A remote roll whose raw fields all passed validation.
@immutable
final class RemoteRollAccepted extends RemoteRollCheckResult {
  final RoomRoll roll;

  const RemoteRollAccepted(this.roll);
}

/// A remote roll refused because one of its raw fields failed validation.
@immutable
final class RemoteRollRefused extends RemoteRollCheckResult {
  final String field;
  final String reason;

  const RemoteRollRefused({
    required this.field,
    required this.reason,
  });
}

const _allowedKeys = <String>{
  'id',
  'roomCode',
  'playerName',
  'timestamp',
  'expireAt',
  'formulaString',
  'total',
  'individualRolls',
  'droppedRolls',
  'details',
  'isCrit',
  'isFumble',
};

/// Validates the raw JSON map of a remote `dice_roll` payload without calling
/// `RoomRoll.fromMap`, preventing invented defaults from reaching the UI.
RemoteRollCheckResult checkRemoteRoll(Map<String, Object?> raw) {
  for (final key in raw.keys) {
    if (!_allowedKeys.contains(key)) {
      return RemoteRollRefused(field: key, reason: 'unexpected key');
    }
  }

  final id = raw['id'];
  if (id is! String || id.isEmpty || id.length > DiceRollLimits.maxRollIdLength) {
    return const RemoteRollRefused(
      field: 'id',
      reason: 'must be a non-empty String of at most 128 characters',
    );
  }

  final roomCode = raw['roomCode'];
  if (roomCode is! String ||
      roomCode.isEmpty ||
      roomCode != roomCode.trim().toUpperCase()) {
    return const RemoteRollRefused(
      field: 'roomCode',
      reason: 'must be a non-empty trimmed uppercase String',
    );
  }

  final playerName = raw['playerName'];
  if (playerName is! String ||
      playerName.isEmpty ||
      playerName != playerName.trim() ||
      playerName.length > DiceRollLimits.maxPlayerNameLength) {
    return const RemoteRollRefused(
      field: 'playerName',
      reason: 'must be a trimmed String of 1 to 80 characters',
    );
  }

  final rawTimestamp = raw['timestamp'];
  final int timestamp;
  final bool skipExpireCheck;
  if (rawTimestamp is int && rawTimestamp > 0) {
    timestamp = rawTimestamp;
    skipExpireCheck = false;
  } else {
    timestamp = RoomRoll.fromMap(Map<String, dynamic>.from(raw))
        .timestamp
        .millisecondsSinceEpoch;
    skipExpireCheck = true;
  }

  final expireAt = raw['expireAt'];
  final expectedExpireAt =
      timestamp + DiceRollLimits.rollHistoryWindow.inMilliseconds;
  if (!skipExpireCheck && (expireAt is! int || expireAt != expectedExpireAt)) {
    return const RemoteRollRefused(
      field: 'expireAt',
      reason: 'must be an int equal to timestamp + 24h',
    );
  }

  final formulaString = raw['formulaString'];
  if (formulaString is! String ||
      formulaString.length > DiceRollLimits.maxFormulaLength) {
    return const RemoteRollRefused(
      field: 'formulaString',
      reason: 'must be a String of at most 200 characters',
    );
  }

  final total = raw['total'];
  if (total is! int ||
      total < DiceRollLimits.minRollTotal ||
      total > DiceRollLimits.maxRollTotal) {
    return const RemoteRollRefused(
      field: 'total',
      reason: 'must be an int within allowed roll total bounds',
    );
  }

  final rawIndividual = raw['individualRolls'];
  if (rawIndividual is! List ||
      rawIndividual.length > DiceRollLimits.maxDicePerRoll) {
    return const RemoteRollRefused(
      field: 'individualRolls',
      reason: 'must be a List of ints within maxDicePerRoll',
    );
  }
  final individualRolls = <int>[];
  for (final item in rawIndividual) {
    if (item is! int) {
      return const RemoteRollRefused(
        field: 'individualRolls',
        reason: 'every item must be an int',
      );
    }
    individualRolls.add(item);
  }

  List<int>? droppedRolls;
  if (raw.containsKey('droppedRolls')) {
    final rawDropped = raw['droppedRolls'];
    if (rawDropped is! List ||
        rawDropped.isEmpty ||
        rawDropped.length > DiceRollLimits.maxDicePerRoll) {
      return const RemoteRollRefused(
        field: 'droppedRolls',
        reason: 'when present, must be a non-empty List of ints within maxDicePerRoll',
      );
    }
    droppedRolls = <int>[];
    for (final item in rawDropped) {
      if (item is! int) {
        return const RemoteRollRefused(
          field: 'droppedRolls',
          reason: 'every item must be an int',
        );
      }
      droppedRolls.add(item);
    }
  }

  List<String>? details;
  if (raw.containsKey('details')) {
    final rawDetails = raw['details'];
    if (rawDetails is! List ||
        rawDetails.isEmpty ||
        rawDetails.length > DiceRollLimits.maxRollDetailsCount) {
      return const RemoteRollRefused(
        field: 'details',
        reason: 'when present, must be a non-empty List of at most 50 Strings',
      );
    }
    details = <String>[];
    for (final item in rawDetails) {
      if (item is! String || item.length > DiceRollLimits.maxRollDetailLength) {
        return const RemoteRollRefused(
          field: 'details',
          reason: 'every item must be a String within maxRollDetailLength',
        );
      }
      details.add(item);
    }
  }

  final isCrit = raw['isCrit'];
  if (isCrit is! bool) {
    return const RemoteRollRefused(
      field: 'isCrit',
      reason: 'must be a bool',
    );
  }

  final isFumble = raw['isFumble'];
  if (isFumble is! bool) {
    return const RemoteRollRefused(
      field: 'isFumble',
      reason: 'must be a bool',
    );
  }

  return RemoteRollAccepted(
    RoomRoll(
      id: id,
      roomCode: roomCode,
      playerName: playerName,
      timestamp: DateTime.fromMillisecondsSinceEpoch(timestamp),
      formulaString: formulaString,
      total: total,
      individualRolls: List<int>.unmodifiable(individualRolls),
      droppedRolls:
          droppedRolls != null ? List<int>.unmodifiable(droppedRolls) : null,
      details: details != null ? List<String>.unmodifiable(details) : null,
      isCrit: isCrit,
      isFumble: isFumble,
    ),
  );
}
