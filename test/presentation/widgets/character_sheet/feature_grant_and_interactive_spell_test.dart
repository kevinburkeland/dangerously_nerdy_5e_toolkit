import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/character_sheet_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/character_sheet/interactive_spell_tile.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import '../../../test_doubles/service_test_configurator.dart';

final _testReplica = ReplicaId('test_runner_replica');

void main() {
  setUp(() {
    configureTestCampaignProfileService();
    configureTestDiceRoomService();
  });

  tearDown(() {
    resetTestServices();
  });
  group('Feature Grant Combat Injection & CharacterSheetController Tests', () {
    late Character warlockWithAgonizing;
    late Character warlockWithoutAgonizing;
    late Spell eldritchBlast;

    setUp(() {
      eldritchBlast = Spell.singleEdition(
        id: const EntityId(slug: 'eldritch-blast', ruleset: RulesetVersion.v2024),
        name: 'Eldritch Blast',
        level: 0,
        school: 'evocation',
        castingTime: const CastingTime(
            cost: 1,
            actionType: ActionType.action,
            triggerCondition: '1 Action'),
        duration: const SpellDuration(
            type: DurationType.instantaneous, rawText: 'Instantaneous'),
        range: '120 ft',
        components: const SpellComponents(v: true, s: true),
        descriptionMarkdown:
            'Make a ranged spell attack against the target. On a hit, the target takes 1d10 force damage.',
        damageMath: const [
          EvaluationMath(diceFormula: '1d10', damageType: DamageType.force),
        ],
        customProperties: const {
          'isSpellAttack': true,
          'rollFormula': '1d10',
        },
      );

      warlockWithAgonizing = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'warlock-agonizing', ruleset: RulesetVersion.v2024),
        name: 'Malakor',
        speciesRef: const EntityReference<DomainEntity>.empty(
          refType: EntityType.species,
          slug: 'elf',
          displayName: 'Elf',
        ),
        backgroundRef: const EntityReference<DomainEntity>.empty(
          refType: EntityType.background,
          slug: 'acolyte',
          displayName: 'Acolyte',
        ),
        resources: const CharacterResourcePool(),
        progression: const CharacterProgression(
          classes: [
            ClassLevelProgression(
              classRef: EntityReference<DomainEntity>.empty(
                refType: EntityType.classDefinition,
                slug: 'warlock',
                displayName: 'Warlock',
              ),
              level: 2,
              hitDie: 'd8',
              isStartingClass: true,
              selectedFeatureOptions: {
                'invocations': ['agonizing_blast'],
              },
            ),
          ],
        ),
        baseScores: const AbilityScores(
          charisma: 16, // Modifier +3
          constitution: 14,
          dexterity: 12,
        ),
        feats: [
          const EntityReference<DomainEntity>.empty(
            refType: EntityType.feat,
            slug: 'alert',
            displayName: 'Alert',
          ),
        ],
      );

      warlockWithoutAgonizing = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'warlock-plain', ruleset: RulesetVersion.v2024),
        name: 'Novice Warlock',
        speciesRef: const EntityReference<DomainEntity>.empty(
          refType: EntityType.species,
          slug: 'human',
          displayName: 'Human',
        ),
        resources: const CharacterResourcePool(),
        progression: const CharacterProgression(
          classes: [
            ClassLevelProgression(
              classRef: EntityReference<DomainEntity>.empty(
                refType: EntityType.classDefinition,
                slug: 'warlock',
                displayName: 'Warlock',
              ),
              level: 2,
              hitDie: 'd8',
              isStartingClass: true,
              selectedFeatureOptions: {},
            ),
          ],
        ),
        baseScores: const AbilityScores(
          charisma: 16, // Modifier +3
        ),
      );
    });

    test('Evaluates capability flags accurately from selected feature options',
        () {
      final ctrlWith =
          CharacterSheetController(replicaId: _testReplica, character: warlockWithAgonizing);
      final ctrlWithout =
          CharacterSheetController(replicaId: _testReplica, character: warlockWithoutAgonizing);

      expect(ctrlWith.hasCapabilityFlag('eldritchBlastChaDamage'), isTrue);
      expect(ctrlWithout.hasCapabilityFlag('eldritchBlastChaDamage'), isFalse);
      expect(ctrlWith.hasCapabilityFlag('non_existent_flag'), isFalse);
    });

    test(
        'Injects Charisma modifier into Eldritch Blast damage roll when Agonizing Blast is active',
        () async {
      final ctrlWith =
          CharacterSheetController(replicaId: _testReplica, character: warlockWithAgonizing);
      final ctrlWithout =
          CharacterSheetController(replicaId: _testReplica, character: warlockWithoutAgonizing);

      // Level 2 Warlock with Cha 16 (+3 mod) & Agonizing Blast: 1d10 + 3
      configureTestDiceRoomService();
      final rollWith = await ctrlWith.castSpell(eldritchBlast);
      expect(rollWith, isNotNull);
      expect(rollWith!.formulaString, equals('1d10 + 3'));
      expect(rollWith.total, inInclusiveRange(4, 13));

      // Level 2 Warlock without Agonizing Blast: 1d10
      final rollWithout = await ctrlWithout.castSpell(eldritchBlast);
      expect(rollWithout, isNotNull);
      expect(rollWithout!.formulaString, equals('1d10'));
      expect(rollWithout.total, inInclusiveRange(1, 10));
    });

    test(
        'Calculates spell attack roll using character evaluated spellAttackBonus',
        () {
      final ctrlWith =
          CharacterSheetController(replicaId: _testReplica, character: warlockWithAgonizing);
      // Level 2 (prof +2) + Cha 16 (+3) = +5 spell attack bonus
      expect(ctrlWith.stats.spellAttackBonus, equals(5));

      final atkRoll = ctrlWith.rollSpellAttack(eldritchBlast);
      expect(atkRoll.formulaString, equals('1d20 + 5'));
      expect(atkRoll.total, inInclusiveRange(6, 25));
    });
  });

  group('InteractiveSpellTile Widget Tests', () {
    late Character warlock;
    late CharacterSheetController controller;
    late Spell eldritchBlast;

    setUp(() {
      eldritchBlast = Spell.singleEdition(
        id: const EntityId(slug: 'eldritch-blast', ruleset: RulesetVersion.v2024),
        name: 'Eldritch Blast',
        level: 0,
        school: 'evocation',
        castingTime: const CastingTime(
            cost: 1,
            actionType: ActionType.action,
            triggerCondition: '1 Action'),
        duration: const SpellDuration(
            type: DurationType.instantaneous, rawText: 'Instantaneous'),
        range: '120 ft',
        components: const SpellComponents(v: true, s: true),
        descriptionMarkdown:
            'A beam of crackling energy streaks toward a creature within range.',
        damageMath: const [
          EvaluationMath(diceFormula: '1d10', damageType: DamageType.force),
        ],
        customProperties: const {
          'isSpellAttack': true,
          'rollFormula': '1d10',
        },
      );

      warlock = Character(
        languages: const [],
        baseSpeedFeet: null,
        id: const EntityId(slug: 'warlock-hero', ruleset: RulesetVersion.v2024),
        name: 'Malakor',
        speciesRef: const EntityReference<DomainEntity>.empty(
          refType: EntityType.species,
          slug: 'elf',
          displayName: 'Elf',
        ),
        resources: const CharacterResourcePool(),
        progression: const CharacterProgression(
          classes: [
            ClassLevelProgression(
              classRef: EntityReference<DomainEntity>.empty(
                refType: EntityType.classDefinition,
                slug: 'warlock',
                displayName: 'Warlock',
              ),
              level: 2,
              hitDie: 'd8',
              isStartingClass: true,
              selectedFeatureOptions: {
                'invocations': ['agonizing_blast'],
              },
            ),
          ],
        ),
        baseScores: const AbilityScores(
          charisma: 16,
        ),
      );

      controller = CharacterSheetController(replicaId: _testReplica, character: warlock);
    });

    testWidgets(
        'Renders spell title, +Atk bonus, formula with Cha bonus, and minimum touch target size',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveSpellTile(
              spell: eldritchBlast,
              controller: controller,
              isCantrip: true,
            ),
          ),
        ),
      );

      expect(find.text('Eldritch Blast'), findsOneWidget);
      expect(find.textContaining('+5 Atk'), findsOneWidget);
      expect(find.textContaining('1d10 + 3'), findsOneWidget);
      expect(find.text('ROLL'), findsOneWidget);

      // Verify minimum touch target for the reference modal button
      final infoFinder = find.byTooltip('Spell Details');
      expect(infoFinder, findsOneWidget);
      final renderBox = tester.renderObject<RenderBox>(infoFinder);
      expect(renderBox.size.width, greaterThanOrEqualTo(48.0));
      expect(renderBox.size.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets(
        'Tapping spell tile executes attack and damage rolls, displaying SnackBar',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveSpellTile(
              spell: eldritchBlast,
              controller: controller,
              isCantrip: true,
            ),
          ),
        ),
      );

      // Tap on the tile to execute spell roll
      await tester.tap(find.text('Eldritch Blast'));
      await tester.pump();

      // Expect a SnackBar showing Attack and Damage results
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('Eldritch Blast: Attack'), findsOneWidget);
      expect(find.textContaining('Damage'), findsOneWidget);
    });

    testWidgets(
        'Tapping details info button opens modal bottom sheet with semantics header and description',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveSpellTile(
              spell: eldritchBlast,
              controller: controller,
              isCantrip: true,
            ),
          ),
        ),
      );

      // Tap info icon button
      await tester.tap(find.byTooltip('Spell Details'));
      await tester.pumpAndSettle();

      // Check modal bottom sheet contents
      expect(find.text('Eldritch Blast'), findsAtLeastNWidgets(1));
      expect(find.text('Cantrip • EVOCATION'), findsOneWidget);
      expect(find.text('1 Action'), findsOneWidget);
      expect(find.text('120 ft'), findsOneWidget);
      expect(find.text('Instantaneous'), findsOneWidget);
      expect(find.textContaining('A beam of crackling energy'), findsOneWidget);

      // Check action button in modal
      final actionButtonFinder = find.text('Roll Eldritch Blast');
      expect(actionButtonFinder, findsOneWidget);

      // Tap roll button from inside the modal sheet
      await tester.tap(actionButtonFinder);
      await tester.pumpAndSettle();

      // Verify modal dismissed and SnackBar shown
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

}

