import 'package:vtt_engine_core/vtt_engine_core.dart';

/// Maximum allowed clock skew into the future for an incoming or imported [PartyEvent].
/// Matches [DiceRollLimits.maxRollFutureSkew] (5 minutes).
const Duration kMaxEventFutureSkew = Duration(minutes: 5);

/// Returns true when [event] is dated strictly after `nowMs + maxFutureSkew`.
bool isEventTooFarInFuture(
  PartyEvent event, {
  required int nowMs,
  Duration maxFutureSkew = kMaxEventFutureSkew,
}) {
  return event.timestamp.millisecondsSinceEpoch >
      nowMs + maxFutureSkew.inMilliseconds;
}

/// Drops any [PartyEvent] in [remote.changeLog] dated after `nowMs + maxFutureSkew`,
/// returning the filtered profile and the list of dropped events.
({CampaignProfile profile, List<PartyEvent> dropped})
    filterIncomingFutureEvents(
  CampaignProfile remote, {
  required int nowMs,
  Duration maxFutureSkew = kMaxEventFutureSkew,
}) {
  if (remote.changeLog.isEmpty) {
    return (profile: remote, dropped: const <PartyEvent>[]);
  }
  final kept = <PartyEvent>[];
  final dropped = <PartyEvent>[];
  for (final ev in remote.changeLog) {
    if (isEventTooFarInFuture(ev, nowMs: nowMs, maxFutureSkew: maxFutureSkew)) {
      dropped.add(ev);
    } else {
      kept.add(ev);
    }
  }
  if (dropped.isEmpty) {
    return (profile: remote, dropped: const <PartyEvent>[]);
  }
  return (
    profile: remote.copyWith(changeLog: kept),
    dropped: dropped,
  );
}
