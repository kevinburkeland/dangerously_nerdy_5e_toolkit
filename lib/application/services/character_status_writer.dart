import 'package:vtt_engine_core/vtt_engine_core.dart';

/// Writes an encoded character status into [CampaignProfile.partyStatus].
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
}) async {
  await repo.updateProfile(profileId, (current) {
    return current.withPartyStatus(
      characterSlug,
      statusJson,
      nextTimestamp(),
    );
  });
  return true;
}
