import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/app_settings.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/arena/arena_combatant.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/arena_simulator_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/theme/app_theme.dart';

void main() {
  Widget buildTestableScreen({
    SettingsProvider? settingsProvider,
    DmRulesEdition? initialEdition,
    List<ArenaCombatant>? initialTeamA,
    List<ArenaCombatant>? initialTeamB,
  }) {
    final provider = settingsProvider ??
        SettingsProvider(
          initialSettings: const AppSettings(
            rulesEdition: DmRulesEdition.v2024,
          ),
          autoLoad: false,
        );

    return SettingsScope(
      notifier: provider,
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          brightness: Brightness.dark,
          accent: FantasyAccent.paladinGold,
        ),
        home: ArenaSimulatorScreen(
          initialEdition: initialEdition,
          initialTeamA: initialTeamA,
          initialTeamB: initialTeamB,
        ),
      ),
    );
  }

  group('ArenaSimulatorScreen Widget Tests', () {
    testWidgets('respects global rules edition from SettingsProvider (2014)',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = SettingsProvider(
        initialSettings: const AppSettings(
          rulesEdition: DmRulesEdition.v2014,
        ),
        autoLoad: false,
      );

      await tester.pumpWidget(buildTestableScreen(settingsProvider: provider));
      await tester.pumpAndSettle();

      // Verify 2014 is active by default from global settings
      expect(provider.settings.rulesEdition, DmRulesEdition.v2014);

      // Tap 2024 toggle
      await tester.tap(find.text('2024'));
      await tester.pumpAndSettle();

      // Global setting should have updated to 2024
      expect(provider.settings.rulesEdition, DmRulesEdition.v2024);
    });
    testWidgets(
        'renders Arena screen with title, presets, and default fighters',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      expect(find.text('Monster Fighting Arena'), findsOneWidget);
      expect(find.text('Start Battle'), findsOneWidget);
      expect(find.text('Monte Carlo Odds'), findsOneWidget);
      expect(find.text('Team Crimson'), findsWidgets);
      expect(find.text('Team Cobalt'), findsWidgets);

      // Default preset has Tyrannosaurus Rex
      expect(find.text('Tyrannosaurus Rex'), findsWidgets);
    });

    testWidgets('starts battle and advances turns step by step',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Tap Start Battle
      final startBtn = find.text('Start Battle');
      expect(startBtn, findsOneWidget);
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      // Now in Battle mode, check for stage controls
      expect(find.text('Pause'), findsOneWidget);
      expect(find.text('Step'), findsOneWidget);
      expect(find.text('Skip to End'), findsOneWidget);

      // Tap Pause to freeze automatic timer
      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      expect(find.text('Play'), findsOneWidget);

      // Tap Step forward
      await tester.tap(find.text('Step'));
      await tester.pumpAndSettle();

      // Check that Combat Action Log has entries
      expect(find.byIcon(Icons.history_edu), findsOneWidget);
    });

    testWidgets(
        'Skip to End instantly concludes battle and presents victory dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Start Battle
      await tester.tap(find.text('Start Battle'));
      await tester.pumpAndSettle();

      // Tap Skip to End
      final skipBtn = find.text('Skip to End');
      expect(skipBtn, findsOneWidget);
      await tester.tap(skipBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Victory dialog should appear
      expect(find.text('Edit Roster'), findsOneWidget);
      expect(find.text('Rematch'), findsOneWidget);

      // Close dialog
      await tester.tap(find.text('Edit Roster'));
      await tester.pumpAndSettle();
      expect(find.text('Start Battle'), findsOneWidget);
    });

    testWidgets('opens Monte Carlo dialog and simulates win probabilities',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Tap Monte Carlo Odds button
      final mcBtn = find.text('Monte Carlo Odds');
      expect(mcBtn, findsOneWidget);
      await tester.tap(mcBtn);
      await tester.pump();
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 600));
      });
      await tester.pumpAndSettle();

      expect(find.text('Monte Carlo Win Probabilities'), findsOneWidget);
      expect(find.text('Total Iterations'), findsOneWidget);

      // Close dialog
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Monster Fighting Arena'), findsOneWidget);
    });

    testWidgets(
        'toggles 2014 and 2024 rules via RulesEditionToggle and opens environment descriptors dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Check RulesEditionToggle exists
      expect(find.text('2014'), findsOneWidget);
      expect(find.text('2024'), findsOneWidget);

      // Tap 2014
      await tester.tap(find.text('2014'));
      await tester.pumpAndSettle();

      // Tap 2024
      await tester.tap(find.text('2024'));
      await tester.pumpAndSettle();

      // Tap Environment Descriptors info button
      final infoBtn = find.byTooltip('Arena Rules & Descriptors Guide');
      expect(infoBtn, findsOneWidget);
      await tester.tap(infoBtn);
      await tester.pumpAndSettle();

      // Environment dialog should show
      expect(find.text('Arena Battlegrounds'), findsOneWidget);
      expect(find.text('Iron Cage Match'), findsOneWidget);
      expect(find.text('Flooded Abyss (Water Match)'), findsOneWidget);
      expect(find.text('Volcanic Caldera'), findsOneWidget);

      // Close dialog
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'renders cleanly without overflow on mobile phone screen (360x640)',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Mobile screen should show shortened title and toggle
      expect(find.text('Monster Arena'), findsOneWidget);
      expect(find.text('2014'), findsOneWidget);
      expect(find.text('2024'), findsOneWidget);

      // Start Battle to verify stage rendered without overflow on mobile
      await tester.tap(find.text('Start Battle'));
      await tester.pumpAndSettle();

      expect(find.text('Pause'), findsOneWidget);
      expect(find.text('Step'), findsOneWidget);
    });

    testWidgets(
        'Clear All Creatures removes all monsters from both teams with undo option',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Initially has monsters from default preset
      expect(find.text('Tyrannosaurus Rex'), findsWidgets);

      // Tap Clear All button in AppBar
      final clearAllBtn = find.byTooltip('Clear All Creatures');
      expect(clearAllBtn, findsOneWidget);
      await tester.tap(clearAllBtn);
      await tester.pumpAndSettle();

      // Both teams should now be empty
      expect(find.text('No monsters in Team Crimson'), findsOneWidget);
      expect(find.text('No monsters in Team Cobalt'), findsOneWidget);
      expect(find.text('Cleared all arena creatures'), findsOneWidget);

      // Tap UNDO
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();

      // Monsters should be restored
      expect(find.text('Tyrannosaurus Rex'), findsWidgets);
    });

    testWidgets('Clear Team removes creatures from one team with undo option',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableScreen());
      await tester.pumpAndSettle();

      // Tap Clear Team Crimson button
      final clearCrimsonBtn = find.byTooltip('Clear Team Crimson');
      expect(clearCrimsonBtn, findsOneWidget);
      await tester.tap(clearCrimsonBtn);
      await tester.pumpAndSettle();

      // Team Crimson is empty, Team Cobalt still has monsters
      expect(find.text('No monsters in Team Crimson'), findsOneWidget);
      expect(find.text('No monsters in Team Cobalt'), findsNothing);
      expect(
          find.text('Cleared all creatures from Team Crimson'), findsOneWidget);

      // Tap UNDO
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();

      // Team Crimson is restored
      expect(find.text('No monsters in Team Crimson'), findsNothing);
    });

    testWidgets(
        'Fix 3.2: refuses starting battle with monster missing ability scores and shows refusal message',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const unknownSb = MonsterStatBlock(
        id: 'shard_beetle',
        name: 'Shard Beetle',
        sizeDisplay: 'Medium',
        typeDisplay: 'Beast',
        alignment: 'unaligned',
        ac: 12,
        maxHp: 20,
        hitDice: '3d8+6',
        speed: '30 ft.',
        strScore: null,
        dexScore: null,
        conScore: 12,
        intScore: 6,
        wisScore: 10,
        chaScore: 8,
        crDisplay: '1',
        attackBonus: 4,
        damageDiceCount: 1,
        damageDiceSides: 6,
        damageBonus: 2,
        damageType: 'slashing',
      );
      const validSb = MonsterStatBlock(
        id: 'iron_hound',
        name: 'Iron Hound',
        sizeDisplay: 'Medium',
        typeDisplay: 'Beast',
        alignment: 'unaligned',
        ac: 13,
        maxHp: 22,
        hitDice: '3d8+8',
        speed: '30 ft.',
        strScore: 14,
        dexScore: 12,
        conScore: 12,
        intScore: 6,
        wisScore: 10,
        chaScore: 8,
        crDisplay: '1',
        attackBonus: 4,
        damageDiceCount: 1,
        damageDiceSides: 6,
        damageBonus: 2,
        damageType: 'piercing',
      );

      final teamA = [
        ArenaCombatant(
          id: 'a-1',
          monster: const Monster(
            id: EntityId(
                slug: 'shard_beetle', ruleset: RulesetVersion.homebrew),
            name: 'Shard Beetle',
            actionsMarkdown: '',
            statBlock2014: unknownSb,
            statBlock2024: unknownSb,
          ),
          team: ArenaTeam.teamA,
          displayName: 'Shard Beetle',
          maxHp: 20,
          currentHp: 20,
          ac: 12,
          initiativeBonus: 0,
        ),
      ];
      final teamB = [
        ArenaCombatant(
          id: 'b-1',
          monster: const Monster(
            id: EntityId(slug: 'iron_hound', ruleset: RulesetVersion.homebrew),
            name: 'Iron Hound',
            actionsMarkdown: '',
            statBlock2014: validSb,
            statBlock2024: validSb,
          ),
          team: ArenaTeam.teamB,
          displayName: 'Iron Hound',
          maxHp: 22,
          currentHp: 22,
          ac: 13,
          initiativeBonus: 1,
        ),
      ];

      await tester.pumpWidget(
        buildTestableScreen(initialTeamA: teamA, initialTeamB: teamB),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start Battle'));
      await tester.pumpAndSettle();

      // Refusal message names monster and unknown scores; no match started.
      expect(find.textContaining('Shard Beetle'), findsWidgets);
      expect(find.textContaining('unknown STR, DEX'), findsOneWidget);
      expect(find.text('Pause'), findsNothing);
      expect(find.text('Start Battle'), findsOneWidget);
    });
  });
}
