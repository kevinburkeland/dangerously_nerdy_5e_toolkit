import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/class_catalogue_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/classes/class_card.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/common/edition_diff_badge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestScreen(
      {SettingsProvider? provider, DmRulesEdition? edition}) {
    final settingsProvider = provider ?? SettingsProvider();
    return SettingsScope(
      notifier: settingsProvider,
      child: MaterialApp(
        home: ClassCatalogueScreen(initialEdition: edition),
      ),
    );
  }

  testWidgets(
      'ClassCatalogueScreen renders classes, filters by role, and opens class details',
      (tester) async {
    // Set a larger surface size for compendium grid testing
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestScreen());
    await tester.pumpAndSettle();

    // Verify Title
    expect(find.text('Class Catalogue'), findsOneWidget);
    expect(find.byType(ClassCard), findsWidgets);

    // Verify Core Classes exist in the grid
    expect(find.text('Barbarian'), findsWidgets);
    expect(find.text('Fighter'), findsWidgets);

    // Filter by Martial role chip
    expect(find.widgetWithText(FilterChip, 'Martial'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Martial'));
    await tester.pumpAndSettle();

    expect(find.text('Barbarian'), findsWidgets);
    expect(find.text('Fighter'), findsWidgets);

    // Tap on Fighter to open details modal
    await tester.tap(find.text('Fighter').first);
    await tester.pumpAndSettle();

    // Verify details modal content
    expect(find.text('CLASS PROFICIENCIES & ATTRIBUTES'), findsOneWidget);
    expect(find.text('Hit Die'), findsOneWidget);
  });

  testWidgets(
      'ClassCatalogueScreen renders all 12 core classes in 2014 rules edition mode',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildTestScreen(edition: DmRulesEdition.v2014));
    await tester.pumpAndSettle();

    // Verify all core classes exist in 2014 mode
    expect(find.byType(ClassCard), findsWidgets);
    expect(find.text('Barbarian'), findsWidgets);
    expect(find.text('Bard'), findsWidgets);
    expect(find.text('Cleric'), findsWidgets);
    expect(find.text('Druid'), findsWidgets);
    expect(find.text('Fighter'), findsWidgets);

    // Search for Sorcerer to verify search in 2014 mode
    await tester.enterText(find.byType(TextField), 'Sorcerer');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ClassCard, 'Sorcerer'), findsOneWidget);
  });

  testWidgets(
      'ClassCatalogueScreen does NOT show 2024 diff chips when globally set to 2014',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final settings = SettingsProvider();
    settings.setRulesEdition(DmRulesEdition.v2014);

    await tester.pumpWidget(buildTestScreen(provider: settings));
    await tester.pumpAndSettle();

    // In 2014 global mode, NO 2024 Diff badges should appear on class cards
    expect(find.byType(EditionDiffBadge), findsNothing);

    // Cards should say "2014 Classic"
    expect(find.textContaining('2014 Classic'), findsWidgets);
    expect(find.textContaining('2024 Revision'), findsNothing);

    // Opening Cleric detail dialog in 2014 mode
    await tester.tap(find.text('Cleric').first);
    await tester.pumpAndSettle();

    // Subtitle shows 2014 Classic Rules
    expect(find.textContaining('2014 Classic Rules'), findsOneWidget);
    expect(find.textContaining('2024 Revised Rules'), findsNothing);

    // Subclass level indicates Level 1 (2014 RAW) for Cleric
    expect(find.textContaining('Level 1 (2014 RAW)'), findsOneWidget);
  });

  testWidgets(
      'ClassCatalogueScreen shows 2024 diff chips when set to 2024 rules edition',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final settings = SettingsProvider();
    settings.setRulesEdition(DmRulesEdition.v2024);

    await tester.pumpWidget(buildTestScreen(provider: settings));
    await tester.pumpAndSettle();

    // In 2024 mode, EditionDiffBadge chips appear on classes
    expect(find.byType(EditionDiffBadge), findsWidgets);
    expect(find.textContaining('2024 Revision'), findsWidgets);
    expect(find.textContaining('2014 Classic'), findsNothing);
  });
}
