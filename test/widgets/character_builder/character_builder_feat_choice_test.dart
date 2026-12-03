import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/characters/srd_feats_library.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/homebrew_extended_entities.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/character_builder_screen.dart';

void main() {
  group('CharacterBuilderScreen Feat ASI & Rider Choice Widget Tests', () {
    testWidgets(
        '2014 Variant Human bonus feat allows choosing Tenacious, selecting CON chip, and viewing rider',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const tenacious = Feat(
        id: EntityId(slug: 'tenacious', ruleset: RulesetVersion.v2014),
        name: 'Tenacious',
        category: 'General',
        descriptionMarkdown:
            '**Stat & Save Mastery.** Choose one ability score: increase the chosen score by 1, and you gain proficiency in saving throws using that chosen ability score.',
        customProperties: {
          'selectableAbilities': [
            'strength',
            'dexterity',
            'constitution',
            'intelligence',
            'wisdom',
            'charisma',
          ],
          'grantsSavingThrowProficiency': true,
          'statIncrease': 1,
          'riderDescription':
              'Gain saving throw proficiency in the chosen ability.',
        },
      );
      SrdFeatsLibrary.addCustomFeat(tenacious);
      addTearDown(() => SrdFeatsLibrary.removeCustomFeat('tenacious'));

      await tester.pumpWidget(
        const MaterialApp(
          home: CharacterBuilderScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Guided Builder tab
      await tester.tap(find.text('Guided Builder'));
      await tester.pumpAndSettle();

      // Step 1: Basics -> Switch ruleset to 2014
      expect(find.text('2024 SRD (5.2 Revised)'), findsOneWidget);
      await tester.tap(find.text('2014 SRD (5.1 Classic)'));
      await tester.pumpAndSettle();

      // Scroll down and advance Step 1 -> Step 2
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 2: Species -> Select Human (Variant)
      expect(find.text('Step 2: Choose Species / Race'), findsOneWidget);
      final variantHumanTile = find.widgetWithText(ListTile, 'Human (Variant)');
      await tester.scrollUntilVisible(variantHumanTile, 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(variantHumanTile);
      await tester.pumpAndSettle();

      // Advance Step 2 -> Step 3 (Class)
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 3: Class -> Select Fighter
      expect(
          find.text('Step 3: Choose Class & Starting Skills'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Fighter (').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 4: Class Decisions (Fighting Style for Fighter) -> Step 5 (Background)
      if (find
          .text('Fighter Decisions & Specializations')
          .evaluate()
          .isNotEmpty) {
        final defenseFinder = find.widgetWithText(ListTile, 'Defense');
        if (defenseFinder.evaluate().isNotEmpty) {
          await tester.tap(defenseFinder);
          await tester.pumpAndSettle();
        }
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Next Step'));
        await tester.pumpAndSettle();
      }

      // Step 5: Background -> Step 6 (Scores)
      expect(find.textContaining('Choose Background'), findsOneWidget);
      final acolyteFinder = find.widgetWithText(ListTile, 'Acolyte');
      await tester.scrollUntilVisible(acolyteFinder, 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(acolyteFinder);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 6: Ability Scores -> Step 7 (Feats)
      expect(find.textContaining('Ability Score Allocation'), findsOneWidget);
      await tester.tap(find.text('Auto-Assign'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 7: Variant Human Bonus Feat
      expect(find.textContaining('Bonus Feat'), findsOneWidget);

      // Scroll to find Tenacious feat card
      final tenaciousFinder = find.widgetWithText(ListTile, 'Tenacious');
      await tester.scrollUntilVisible(tenaciousFinder, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();

      // Select Tenacious
      await tester.tap(tenaciousFinder);
      await tester.pumpAndSettle();

      // Verify choice chips for abilities are rendered
      expect(find.byKey(const Key('builder_feat_ability_constitution')),
          findsOneWidget);
      expect(
          find.byKey(const Key('builder_feat_ability_wisdom')), findsOneWidget);

      // Select Constitution
      await tester
          .tap(find.byKey(const Key('builder_feat_ability_constitution')));
      await tester.pumpAndSettle();

      // Verify saving throw badge is shown
      expect(
          find.text('Grants Proficiency: CON Saving Throws'), findsOneWidget);

      // Advance Feats -> Equipment
      final nextStepBtn = find.widgetWithText(ElevatedButton, 'Next Step');
      while (nextStepBtn.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(nextStepBtn);
      await tester.pumpAndSettle();

      // Advance Equipment -> Review & Finalize
      expect(find.textContaining('Equipment'), findsOneWidget);
      while (nextStepBtn.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(nextStepBtn);
      await tester.pumpAndSettle();

      // Review & Finalize
      expect(find.textContaining('Review & Finalize'), findsOneWidget);
      final reviewFinder =
          find.textContaining('Tenacious (+1 CON, CON Save Prof)');
      while (reviewFinder.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(reviewFinder, findsOneWidget);
    });

    testWidgets(
        'Chef feat from homebrew allows picking between CON and WIS chips in builder',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Register Chef feat into SrdFeatsLibrary
      final rawChef = {
        'id': {'slug': 'chef', 'ruleset': 'v2014'},
        'name': 'Chef',
        'category': 'General',
        'descriptionMarkdown': 'Mastering culinary arts...',
        'grants': [],
        'customProperties': {
          'page': 79,
          'ability': [
            {
              'choose': {
                'from': ['con', 'wis'],
                'amount': 1,
              }
            }
          ],
          'toolProficiencies': [
            {"cook's utensils": true}
          ]
        }
      };
      final chefFeat = Feat.fromMap(rawChef);
      SrdFeatsLibrary.addCustomFeat(chefFeat);
      addTearDown(() => SrdFeatsLibrary.removeCustomFeat('chef'));

      await tester.pumpWidget(
        const MaterialApp(
          home: CharacterBuilderScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Guided Builder tab
      await tester.tap(find.text('Guided Builder'));
      await tester.pumpAndSettle();

      // Step 1: Basics -> 2014 ruleset
      await tester.tap(find.text('2014 SRD (5.1 Classic)'));
      await tester.pumpAndSettle();

      // Step 1 -> Step 2
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 2: Species -> Select Human (Variant)
      final variantHumanTile = find.widgetWithText(ListTile, 'Human (Variant)');
      await tester.scrollUntilVisible(variantHumanTile, 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(variantHumanTile);
      await tester.pumpAndSettle();

      // Step 2 -> Step 3
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 3: Class -> Select Fighter
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Fighter (').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 4: Decisions
      if (find
          .text('Fighter Decisions & Specializations')
          .evaluate()
          .isNotEmpty) {
        final defenseFinder = find.widgetWithText(ListTile, 'Defense');
        if (defenseFinder.evaluate().isNotEmpty) {
          await tester.tap(defenseFinder);
          await tester.pumpAndSettle();
        }
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Next Step'));
        await tester.pumpAndSettle();
      }

      // Step 5: Background
      final acolyteFinder = find.widgetWithText(ListTile, 'Acolyte');
      await tester.scrollUntilVisible(acolyteFinder, 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(acolyteFinder);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 6: Ability Scores -> Step 7
      await tester.tap(find.text('Auto-Assign'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      // Step 7: Bonus Feat -> Select Chef
      final chefFinder = find.widgetWithText(ListTile, 'Chef');
      await tester.scrollUntilVisible(chefFinder, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(chefFinder);
      await tester.pumpAndSettle();

      // Verify that CON and WIS choice chips are rendered (NOT STR included)
      expect(find.byKey(const Key('builder_feat_ability_constitution')),
          findsOneWidget);
      expect(
          find.byKey(const Key('builder_feat_ability_wisdom')), findsOneWidget);
      expect(
          find.byKey(const Key('builder_feat_ability_strength')), findsNothing);
      expect(find.textContaining('+1 STR (Included)'), findsNothing);

      // Select Wisdom chip
      await tester.tap(find.byKey(const Key('builder_feat_ability_wisdom')));
      await tester.pumpAndSettle();

      // Advance to review
      final nextStepBtn = find.widgetWithText(ElevatedButton, 'Next Step');
      while (nextStepBtn.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(nextStepBtn);
      await tester.pumpAndSettle();

      while (nextStepBtn.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(nextStepBtn);
      await tester.pumpAndSettle();

      // Review displays Chef with chosen ability +1 WIS
      expect(find.textContaining('Review & Finalize'), findsOneWidget);
      final reviewFinder = find.textContaining('Chef (+1 WIS)');
      while (reviewFinder.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(reviewFinder, findsOneWidget);
    });
  });
}
