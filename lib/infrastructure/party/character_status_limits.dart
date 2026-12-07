/// Named size and range limits for synced party character status payloads.
///
/// Every status built by [CharacterTelemetryDtoX.toTelemetryDto] fits well
/// within these bounds, and a status built at every limit simultaneously fits
/// more than four times inside [CampaignProfile.maxPartyStatusLength].
class CharacterStatusLimits {
  const CharacterStatusLimits._();

  static const int maxStatusNameLength = 128;
  static const int maxStatusStringFieldLength = 128;
  static const int maxStatusRulesEditionLength = 32;
  static const int maxStatusClassEntries = 20;
  static const int maxStatusConditions = 50;
  static const int maxStatusFeats = 100;
  static const int maxStatusEquipped = 100;
  static const int maxStatusSpellSlotKeys = 32;

  static const int minHp = 0;
  static const int maxHp = 999;
  static const int minMaxHp = 1;
  static const int maxMaxHp = 999;
  static const int minTempHp = 0;
  static const int maxTempHp = 999;
  static const int minAc = 1;
  static const int maxAc = 50;
  static const int minSpeed = 0;
  static const int maxSpeed = 300;
  static const int minLevel = 1;
  static const int maxLevel = 20;
  static const int minPassivePerception = 1;
  static const int maxPassivePerception = 35;
  static const int minExhaustion = 0;
  static const int maxExhaustion = 6;
  static const int minDeathSaves = 0;
  static const int maxDeathSaves = 3;
  static const int minSpellSlotValue = 0;
  static const int maxSpellSlotValue = 99;
}
