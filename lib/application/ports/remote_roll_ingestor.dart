import 'package:vtt_engine_core/models/room_roll.dart';

/// Pure Dart port for ingesting remote dice rolls and querying recent local rolls.
abstract class IRemoteRollIngestor {
  void ingestRemoteRoll(RoomRoll roll);

  /// Ingests a batch of validated remote rolls, emitting and persisting at most once.
  void ingestRemoteRolls(List<RoomRoll> rolls);

  /// Returns recent cached rolls for [roomCode] inside the history window,
  /// newest first, capped at maxRollsKept.
  List<RoomRoll> recentRolls(String roomCode);
}
