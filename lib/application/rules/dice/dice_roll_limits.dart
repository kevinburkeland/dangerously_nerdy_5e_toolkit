/// Named limits governing local dice roll caching, history sync, and
/// incoming remote roll validation.
abstract final class DiceRollLimits {
  /// Time window for keeping and accepting dice rolls (24 hours).
  static const Duration rollHistoryWindow = Duration(hours: 24);

  /// Maximum number of rolls kept per room and sent in one history message.
  static const int maxRollsKept = 100;

  /// Maximum allowed clock skew into the future for an incoming remote roll.
  static const Duration maxRollFutureSkew = Duration(minutes: 5);

  /// Maximum character length of a roll's `id`.
  static const int maxRollIdLength = 128;

  /// Maximum character length of a roll's `playerName` (matches `RoomRoll.toJsonMap`).
  static const int maxPlayerNameLength = 80;

  /// Maximum character length of a roll's `formulaString` (matches `RoomRoll.toJsonMap`).
  static const int maxFormulaLength = 200;

  /// Minimum accepted roll `total` (accommodates large negative custom modifiers).
  static const int minRollTotal = -1000000;

  /// Maximum accepted roll `total` (100x the largest single DiceEntry of 100d1000 = 100,000).
  static const int maxRollTotal = 10000000;

  /// Maximum items in `individualRolls` or `droppedRolls` (10x DiceEntry max count of 100).
  static const int maxDicePerRoll = 1000;

  /// Maximum items in `details` (matches `RoomRoll.toJsonMap`).
  static const int maxRollDetailsCount = 50;

  /// Maximum character length of a single `details` string (well above batch-attack breakdown lines).
  static const int maxRollDetailLength = 500;
}
