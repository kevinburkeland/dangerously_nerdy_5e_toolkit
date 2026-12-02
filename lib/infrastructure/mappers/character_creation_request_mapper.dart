import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../models/domain/character_draft.dart';
import '../../services/logging_service.dart';

/// Maps a mutable UI [CharacterDraft] into a validated [CharacterCreationRequest]
/// for [Dnd5eCharacterFactory].
CharacterCreationRequest toCharacterCreationRequest(CharacterDraft draft) {
  if (!draft.isReadyForCompilation) {
    final missing = <String>[];
    if (!draft.hasValidSpecies) missing.add('Species');
    if (!draft.hasValidClass) missing.add('Class');
    if (!draft.hasValidBackground) missing.add('Background');
    if (!draft.hasValidScores) missing.add('Base Scores');
    if (draft.characterName == null || draft.characterName!.trim().isEmpty) {
      missing.add('Character Name');
    }
    throw StateError(
      'Cannot compile character from draft. Missing mandatory field(s): ${missing.join(", ")}',
    );
  }

  final ruleset = draft.rulesEdition == RulesetEdition.v2014
      ? RulesetVersion.v2014
      : RulesetVersion.v2024;
  final startingClassRef = draft.startingClassRef!;

  return CharacterCreationRequest(
    characterName: draft.characterName!.trim(),
    ruleset: ruleset,
    rulesEdition: draft.rulesEdition,
    speciesRef: draft.speciesRef!,
    subraceRef: draft.subraceRef,
    backgroundRef: draft.backgroundRef,
    startingClassRef: startingClassRef,
    startingClassSlug: startingClassRef.slug,
    startingClassDisplayName: startingClassRef.displayName,
    startingClassHitDie: draft.startingClassHitDie ?? 'd8',
    baseScores: draft.baseScores!,
    bonusScores: draft.bonusScores,
    speciesBonusScores: draft.speciesBonusScores,
    backgroundBonusScores: draft.backgroundBonusScores,
    skillProficiencies: Map.unmodifiable(draft.selectedSkills),
    savingThrowProficiencies: Set.unmodifiable(draft.savingThrowProficiencies),
    toolProficiencies: List.unmodifiable(draft.toolProficiencies),
    languages: List.unmodifiable(draft.languages),
    startingEquipment: List.unmodifiable(draft.startingEquipment),
    takesStartingWealth: draft.takesStartingWealth,
    startingPurse: draft.startingPurse,
    cantrips: List.unmodifiable(draft.cantrips),
    spellsKnown: List.unmodifiable(draft.spellsKnown),
    spellsPrepared: List.unmodifiable(draft.spellsPrepared),
    originFeats: List.unmodifiable(draft.originFeats),
    baseSpeedFeet: draft.baseSpeedFeet,
    startingSubclassRef: draft.startingSubclassRef,
    selectedFeatureOptions: Map.unmodifiable(draft.selectedFeatureOptions),
  );
}

/// Compiles a [CharacterDraft] via [Dnd5eCharacterFactory.createWithDiagnostics]
/// and reports any non-fatal skipped subrace grants to [LoggingService].
Character buildCharacterFromDraft(CharacterDraft draft) {
  final request = toCharacterCreationRequest(draft);
  final result = Dnd5eCharacterFactory.createWithDiagnostics(request);
  for (final skipped in result.skippedSubraceGrants) {
    LoggingService().logNonFatal(
      StateError(skipped.error),
      StackTrace.current,
      reason: 'Failed to deserialize subraceRef feature grant',
    );
  }
  return result.character;
}
