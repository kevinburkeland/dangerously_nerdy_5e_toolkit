import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../domain/opaque_id.dart';

/// Maximum number of recent events shown in the Party History tab.
const int kMaxHistoryTabEvents = 100;

/// Returns up to [limit] events from [profile]'s `changeLog`, sorted newest first.
List<PartyEvent> eventsFromCampaignProfile(
  CampaignProfile? profile, {
  int limit = kMaxHistoryTabEvents,
}) {
  if (profile == null || profile.changeLog.isEmpty) {
    return const <PartyEvent>[];
  }
  final sorted = List<PartyEvent>.from(profile.changeLog)
    ..sort((a, b) {
      final cmp = b.timestamp.compareTo(a.timestamp);
      if (cmp != 0) return cmp;
      return b.id.compareTo(a.id);
    });
  if (sorted.length > limit) {
    return List.unmodifiable(sorted.sublist(0, limit));
  }
  return List.unmodifiable(sorted);
}

/// Builds a [PartyEvent] with an opaque ID and the given [timestamp].
PartyEvent buildPartyEvent({
  required String roomCode,
  required String type,
  required String playerName,
  required String details,
  required DateTime timestamp,
}) {
  return PartyEvent(
    id: newOpaqueId('evt_'),
    roomCode: roomCode.trim().toUpperCase(),
    type: type,
    playerName: playerName,
    details: details,
    timestamp: timestamp,
  );
}
