import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../ports/log_sink.dart';

/// Refusal details returned by a [CharacterStatusValidator].
typedef CharacterStatusRefusal = ({String field, String reason});

/// Pure validator hook used by [writeCharacterStatus] before writing to the repository.
typedef CharacterStatusValidator = CharacterStatusRefusal? Function({
  required String characterSlug,
  required String statusJson,
});

/// Writes an encoded character status into [CampaignProfile.partyStatus].
///
/// Validates [statusJson] with [validateStatus] before opening any repository
/// transform. If refused, logs once via [logSink] and returns `false` without
/// writing or throwing.
///
/// Returns `false` without invoking [ICampaignRepository.updateProfile] when
/// the stored status for [characterSlug] already equals [statusJson]. Also
/// re-checks inside the serialized [updateProfile] transform so concurrent
/// identical writes remain no-ops.
Future<bool> writeCharacterStatus({
  required ICampaignRepository repo,
  required String profileId,
  required String characterSlug,
  required String statusJson,
  required HybridLogicalClock Function() nextTimestamp,
  required CharacterStatusValidator validateStatus,
  required LogSink logSink,
}) async {
  final refusal = validateStatus(
    characterSlug: characterSlug,
    statusJson: statusJson,
  );
  if (refusal != null) {
    logSink.nonFatal(
      FormatException(
        'Refused character status write: field=${refusal.field} (${refusal.reason})',
      ),
      StackTrace.current,
      sanitizedReason:
          'Refused party character status write for $characterSlug: field=${refusal.field} (${refusal.reason})',
    );
    return false;
  }

  final existing = await repo.getProfile(profileId);
  if (existing != null && existing.partyStatusOf(characterSlug) == statusJson) {
    return false;
  }
  var wrote = false;
  await repo.updateProfile(profileId, (current) {
    if (current.partyStatusOf(characterSlug) == statusJson) {
      wrote = false;
      return current;
    }
    wrote = true;
    return current.withPartyStatus(
      characterSlug,
      statusJson,
      nextTimestamp(),
    );
  });
  return wrote;
}
