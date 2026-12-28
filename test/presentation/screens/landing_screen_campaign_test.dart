import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/landing_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/theme/app_theme.dart';

import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget createWidgetUnderTest() {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: const LandingScreen(),
    );
  }

  group('LandingScreen Campaign Carousel & Hub Section', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final replicaId = ReplicaId('landing_screen_replica');
      final partyService = PartyRoomService.newInstance(
        replicaId: replicaId,
        clock: StatefulHlcClock(replicaId: replicaId),
      );
      PartyRoomService.setCustomInstanceForTesting(partyService);
      addTearDown(PartyRoomService.resetCustomInstanceForTesting);
    });

    testWidgets('Displays empty campaign placeholder when no campaigns exist',
        (tester) async {
      final registry = CampaignRegistryService();
      registry.membershipsNotifier.value = [];

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.text('ACTIVE CAMPAIGNS & PARTY ROOMS'), findsOneWidget);
      expect(find.text('No Active Campaigns Connected'), findsOneWidget);
      expect(find.text('Create New Campaign'), findsOneWidget);
      expect(find.text('Join Campaign'), findsOneWidget);
    });

    testWidgets(
        'Renders campaign cards with role badges and room codes when present',
        (tester) async {
      final registry = CampaignRegistryService();
      final c1 = CampaignMembership(
        roomCode: 'ROOM-SHDW01',
        campaignName: 'Shadows of the Vampire',
        role: CampaignRole.host,
        hostKey: 'secret-key-1',
        characterId: 'DM Kevin',
        lastPlayed: DateTime.now(),
      );

      final c2 = CampaignMembership(
        roomCode: 'ROOM-CITY02',
        campaignName: 'Sunken City Heist',
        role: CampaignRole.player,
        characterId: 'Dain',
        lastPlayed: DateTime.now().subtract(const Duration(hours: 3)),
      );

      registry.membershipsNotifier.value = [c1, c2];

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      expect(find.text('Shadows of the Vampire'), findsOneWidget);
      expect(find.text('ROOM-SHDW01'), findsOneWidget);
      expect(find.text('DM'), findsOneWidget);

      expect(find.text('Sunken City Heist'), findsOneWidget);
      expect(find.text('ROOM-CITY02'), findsOneWidget);
      expect(find.text('Player'), findsOneWidget);
    });

    testWidgets('Tapping Create New Campaign opens CreateCampaignDialog',
        (tester) async {
      final registry = CampaignRegistryService();
      registry.membershipsNotifier.value = [];

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create New Campaign'));
      await tester.pumpAndSettle();

      expect(find.text('Create New Campaign'), findsWidgets);
      expect(find.text('Campaign / Party Name'), findsOneWidget);
    });

    testWidgets('Tapping Join Campaign opens JoinCampaignDialog',
        (tester) async {
      final registry = CampaignRegistryService();
      registry.membershipsNotifier.value = [];

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Join Campaign'));
      await tester.pumpAndSettle();

      expect(find.text('Join Existing Campaign'), findsOneWidget);
      expect(find.text('Invite link or room code'), findsOneWidget);
    });
  });
}
