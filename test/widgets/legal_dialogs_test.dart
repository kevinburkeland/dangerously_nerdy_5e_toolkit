import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/dialogs/legal_dialogs.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeUrlLauncherPlatform extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  String? launchedUrl;
  PreferredLaunchMode? launchMode;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrl = url;
    launchMode = options.mode;
    return true;
  }
}

void main() {
  Widget createTestableWidget(Widget child) {
    return MaterialApp(
      home: Scaffold(body: child),
    );
  }

  testWidgets('Privacy Policy dialog renders and closes cleanly',
      (WidgetTester tester) async {
    final fakeUrlLauncher = _FakeUrlLauncherPlatform();
    UrlLauncherPlatform.instance = fakeUrlLauncher;

    await tester.pumpWidget(createTestableWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => LegalDialogs.showPrivacyPolicy(context),
          child: const Text('Open Privacy'),
        ),
      ),
    ));

    await tester.tap(find.text('Open Privacy'));
    await tester.pumpAndSettle();

    expect(find.text('Privacy Policy'), findsAtLeastNWidgets(1));
    expect(find.textContaining('ephemeral'), findsNothing);
    expect(find.textContaining('stream-only'), findsNothing);
    expect(find.textContaining('TLS 1.3'), findsNothing);
    expect(find.textContaining('browser cache'), findsNothing);
    expect(find.textContaining('not deleted automatically'), findsOneWidget);
    expect(
      find.textContaining(
          '• Security: data sent to and from the room database uses HTTPS.'),
      findsOneWidget,
    );
    expect(find.text('Read the full Privacy Policy'), findsOneWidget);
    expect(find.text('Contact: kevin@burke.land'), findsOneWidget);

    await tester.ensureVisible(find.text('Read the full Privacy Policy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read the full Privacy Policy'));
    await tester.pumpAndSettle();
    expect(
      fakeUrlLauncher.launchedUrl,
      'https://5e.dangerouslynerdy.com/legal/PRIVACY_POLICY.md',
    );
    expect(fakeUrlLauncher.launchMode, PreferredLaunchMode.externalApplication);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Contact: kevin@burke.land'), findsNothing);
  });

  testWidgets('Terms of Service dialog renders and closes cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => LegalDialogs.showTermsOfService(context),
          child: const Text('Open Terms'),
        ),
      ),
    ));

    await tester.tap(find.text('Open Terms'));
    await tester.pumpAndSettle();

    expect(find.text('Terms of Service'), findsAtLeastNWidgets(1));
    expect(
        find.text(
            '1. Permitted Use: Granted personal, non-commercial license for TTRPG sessions.\n'
            '2. AS-IS Disclaimer: Provided "AS-IS" without warranties of uninterrupted service or stream sync latency protection.\n'
            '3. Limitation of Liability: Developers are not liable for loss of local preset data or game session disruption.\n'
            '4. DMCA & Contact: Contact kevin@burke.land for intellectual property notices.'),
        findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(
        find.text(
            '1. Permitted Use: Granted personal, non-commercial license for TTRPG sessions.\n'
            '2. AS-IS Disclaimer: Provided "AS-IS" without warranties of uninterrupted service or stream sync latency protection.\n'
            '3. Limitation of Liability: Developers are not liable for loss of local preset data or game session disruption.\n'
            '4. DMCA & Contact: Contact kevin@burke.land for intellectual property notices.'),
        findsNothing);
  });

  testWidgets(
      'Legal & SRD 5.1 / 5.2.1 Attribution dialog renders and closes cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => LegalDialogs.showAttribution(context),
          child: const Text('Open Legal'),
        ),
      ),
    ));

    await tester.tap(find.text('Open Legal'));
    await tester.pumpAndSettle();

    expect(find.text('Legal & SRD 5.1 / 5.2.1 Attribution'), findsOneWidget);
    expect(find.text('Compatibility & Legal Disclaimer'), findsOneWidget);
    expect(
        find.text(
            'System Reference Document 5.1 & 5.2.1 (SRD 5.1 & SRD 5.2.1) Attribution'),
        findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Compatibility & Legal Disclaimer'), findsNothing);
  });
}
