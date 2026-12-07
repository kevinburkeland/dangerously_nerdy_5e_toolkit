import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/character_builder/steps/basics_step.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

void main() {
  testWidgets(
    'Fix 2.2: BuilderBasicsStep character name field enforces maxStatusNameLength',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BuilderBasicsStep(
                nameController: controller,
                selectedRuleset: RulesetVersion.v2024,
                onRandomNameSelected: (_) {},
                onRulesEditionChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      final longName = 'A' * 200;
      await tester.enterText(find.byType(TextField), longName);
      await tester.pump();

      expect(
        controller.text.length,
        equals(CharacterStatusLimits.maxStatusNameLength),
      );
      expect(
        controller.text,
        equals('A' * CharacterStatusLimits.maxStatusNameLength),
      );
    },
  );
}
