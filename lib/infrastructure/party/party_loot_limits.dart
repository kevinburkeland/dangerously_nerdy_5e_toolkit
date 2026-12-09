import '../../application/services/party_event_filter.dart';
import 'character_status_limits.dart';

/// Named size and range limits for synced party vault ([PartyLootItem]) payloads.
///
/// Chosen to cover every app writer (`AddLootItemDialog` clamps count 1..9999
/// and gpValue 0..9,999,999; `TreasureHoardView` produces SRD gem/art/magic
/// items within the same bounds), and an item built at every limit fits more
/// than twice inside `CampaignProfile.maxPartyLootItemLength` (8,192).
class PartyLootLimits {
  const PartyLootLimits._();

  /// Maximum allowed clock skew into the future for an incoming or imported party event.
  static const Duration maxEventFutureSkew = kMaxEventFutureSkew;

  static const int maxLootIdLength = 128;
  static const int maxLootNameLength = 128;
  static const int maxLootDescriptionLength = 2000;
  static const int maxLootPlayerNameLength =
      CharacterStatusLimits.maxStatusNameLength;
  static const int maxLootSourceLength = 128;
  static const int maxLootDateLength = 40;

  static const int minLootCount = 1;
  static const int maxLootCount = 9999;
  static const double minLootGpValue = 0.0;
  static const double maxLootGpValue = 9999999.0;

  static const Set<String> allowedCategories = {
    'currency',
    'gem',
    'art',
    'magicItem',
    'gear',
  };
}
