import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/character_builder/level_up_wizard_dialog.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/spellbook/spell_comparison_dialog.dart';

void main() {
  group('LevelUpWizardDialog Spell Level Separation & Info Button Tests', () {
    testWidgets(
        'Separates leveled spells into distinct sections by spell level (1st-Level, 2nd-Level)',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Level 2 Wizard leveling to Level 3 (unlocks 2nd-level spells)
      final wizard = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'wizard-lvl-2', ruleset: RulesetVersion.v2024),
        name: 'Arcane Apprentice',
        speciesRef: const EntityReference.empty(
            refType: EntityType.species, slug: 'human', displayName: 'Human'),
        backgroundRef: const EntityReference.empty(
            refType: EntityType.background,
            slug: 'acolyte',
            displayName: 'Acolyte'),
        progression: const CharacterProgression(
          classes: [
            ClassLevelProgression(
              classRef: EntityReference.empty(
                  refType: EntityType.classDefinition,
                  slug: 'wizard',
                  displayName: 'Wizard'),
              level: 2,
              hitDie: 'd6',
              isStartingClass: true,
            ),
          ],
        ),
        cantrips: [
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_fire_bolt',
              displayName: 'Fire Bolt'),
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_mage_hand',
              displayName: 'Mage Hand'),
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_prestidigitation',
              displayName: 'Prestidigitation'),
        ],
        spellsPrepared: [
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_magic_missile',
              displayName: 'Magic Missile'),
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_shield',
              displayName: 'Shield'),
        ],
        baseScores: const AbilityScores(
            strength: 8,
            dexterity: 14,
            constitution: 14,
            intelligence: 16,
            wisdom: 12,
            charisma: 10),
        resources:
            const CharacterResourcePool(currentHp: 14, currentHitDice: {'d6': 2}),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LevelUpWizardDialog(character: wizard),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Advance from Step 1 to Step 5 (Spells)
      for (int i = 0; i < 4; i++) {
        await tester.tap(find.text('Next Step'));
        await tester.pumpAndSettle();
      }

      // Verify we are on Step 5
      expect(
          find.textContaining('Step 5 of 6: Spells & Invocations Management'),
          findsOneWidget);

      // Verify overall leveled spells header with max level
      expect(find.textContaining('Available Leveled Spells (Up to Level 2)'),
          findsOneWidget);

      // Verify distinct level groups exist
      expect(find.text('1st-Level Spells'), findsOneWidget);
      expect(find.text('2nd-Level Spells'), findsOneWidget);
      expect(find.text('LEVEL 1'), findsOneWidget);
      expect(find.text('LEVEL 2'), findsOneWidget);

      // Verify spell chips exist under their respective levels
      expect(find.textContaining('Burning Hands (L1)'), findsOneWidget);
      expect(find.textContaining('Misty Step (L2)'), findsOneWidget);
      expect(find.textContaining('Scorching Ray (L2)'), findsOneWidget);
    });

    testWidgets(
        'Tapping spell info button opens SpellComparisonDialog without selecting spell',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final wizard = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'wizard-lvl-2', ruleset: RulesetVersion.v2024),
        name: 'Arcane Apprentice',
        speciesRef: const EntityReference.empty(
            refType: EntityType.species, slug: 'human', displayName: 'Human'),
        progression: const CharacterProgression(
          classes: [
            ClassLevelProgression(
              classRef: EntityReference.empty(
                  refType: EntityType.classDefinition,
                  slug: 'wizard',
                  displayName: 'Wizard'),
              level: 2,
              hitDie: 'd6',
              isStartingClass: true,
            ),
          ],
        ),
        cantrips: [
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_fire_bolt',
              displayName: 'Fire Bolt'),
        ],
        spellsPrepared: [
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_shield',
              displayName: 'Shield'),
        ],
        baseScores: const AbilityScores(intelligence: 16),
        resources:
            const CharacterResourcePool(currentHp: 14, currentHitDice: {'d6': 2}),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LevelUpWizardDialog(character: wizard),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (int i = 0; i < 4; i++) {
        await tester.tap(find.text('Next Step'));
        await tester.pumpAndSettle();
      }

      expect(find.textContaining('Quota for Level 3: 0/2 New Leveled Spell(s)'),
          findsOneWidget);

      // Find info button for Burning Hands
      final infoBtnFinder =
          find.byKey(const Key('spell_info_btn_spell_burning_hands'));
      await tester.ensureVisible(infoBtnFinder);
      expect(infoBtnFinder, findsOneWidget);

      // Tap info button
      await tester.tap(infoBtnFinder);
      await tester.pumpAndSettle();

      // Verify SpellComparisonDialog opened
      expect(find.byType(SpellComparisonDialog), findsOneWidget);
      expect(find.text('Burning Hands'), findsWidgets);

      // Close the modal dialog
      final closeBtnFinder = find.byTooltip('Close comparison dialog');
      expect(closeBtnFinder, findsOneWidget);
      await tester.tap(closeBtnFinder);
      await tester.pumpAndSettle();

      // Verify dialog is dismissed
      expect(find.byType(SpellComparisonDialog), findsNothing);

      // Crucial: verify spell was NOT selected by tapping info button!
      expect(find.textContaining('Quota for Level 3: 0/2 New Leveled Spell(s)'),
          findsOneWidget);

      // Now tap the spell chip body to select Burning Hands
      await tester
          .ensureVisible(find.textContaining('Burning Hands (L1)').first);
      await tester.tap(find.textContaining('Burning Hands (L1)').first);
      await tester.pumpAndSettle();

      // Quota is now 1/2
      expect(find.textContaining('Quota for Level 3: 1/2 New Leveled Spell(s)'),
          findsOneWidget);
      // Level 1 header shows "1 selected"
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets(
        'Replaceable spell section displays info button for known spells',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final warlock = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'warlock-test-swap', ruleset: RulesetVersion.v2024),
        name: 'Warlock Swapper',
        speciesRef: const EntityReference.empty(
            refType: EntityType.species,
            slug: 'tiefling',
            displayName: 'Tiefling'),
        progression: const CharacterProgression(
          classes: [
            ClassLevelProgression(
              classRef: EntityReference.empty(
                  refType: EntityType.classDefinition,
                  slug: 'warlock',
                  displayName: 'Warlock'),
              level: 1,
              hitDie: 'd8',
              isStartingClass: true,
            ),
          ],
        ),
        cantrips: [
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_eldritch_blast',
              displayName: 'Eldritch Blast'),
        ],
        spellsKnown: [
          const EntityReference<Spell>.empty(
              refType: EntityType.spell,
              slug: 'spell_hellish_rebuke',
              displayName: 'Hellish Rebuke'),
        ],
        baseScores: const AbilityScores(charisma: 16),
        resources:
            const CharacterResourcePool(currentHp: 10, currentHitDice: {'d8': 1}),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LevelUpWizardDialog(character: warlock),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (int i = 0; i < 4; i++) {
        await tester.tap(find.text('Next Step'));
        await tester.pumpAndSettle();
      }

      // Verify replaceable spell info button
      final infoBtnFinder =
          find.byKey(const Key('replaceable_spell_info_spell_hellish_rebuke'));
      expect(infoBtnFinder, findsOneWidget);

      await tester.tap(infoBtnFinder);
      await tester.pumpAndSettle();

      expect(find.byType(SpellComparisonDialog), findsOneWidget);
      expect(find.text('Hellish Rebuke'), findsWidgets);

      await tester.tap(find.byTooltip('Close comparison dialog'));
      await tester.pumpAndSettle();

      expect(find.byType(SpellComparisonDialog), findsNothing);
    });
  });
}
