import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/dm_dashboard_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/dm_dashboard/dm_scratchpad_and_purse_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

class _StubDmDashboardController extends Fake implements DmDashboardController {
  @override
  List<Character> get partyCharacters => const [];

  @override
  PartyPurse get partyPurse => const PartyPurse.empty();

  @override
  PartyPurse get totalPartyWealth => const PartyPurse.empty();
}

void main() {
  testWidgets(
    'Fix 3.5: DM scratchpad notes box shows device-only label and helper text',
    (WidgetTester tester) async {
      final notesController = TextEditingController();
      addTearDown(notesController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DmScratchpadAndPurseCard(
                controller: _StubDmDashboardController(),
                notesController: notesController,
                onPersistNotes: ({bool immediate = false}) {},
                onModifyPurseCoin: (_, _) {},
                onOpenCharacterSheet: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('DM Scratchpad & Session Notes (only on this device)'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Never sent to players. Kept only in this browser and in your DM backup.',
        ),
        findsOneWidget,
      );
    },
  );
}
