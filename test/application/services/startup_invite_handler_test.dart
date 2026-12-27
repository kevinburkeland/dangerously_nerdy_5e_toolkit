import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';

import 'package:dangerously_nerdy_5e_toolkit/application/services/invite_url_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/startup_invite_handler.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/invite_link.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/landing_screen.dart';

import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

class _FakeInviteUrlPort implements InviteUrlPort {
  _FakeInviteUrlPort(this._fragment);

  String _fragment;
  int readCount = 0;
  int clearCount = 0;

  @override
  String currentFragment() {
    readCount++;
    return _fragment;
  }

  @override
  void replaceFragmentWithNothing() {
    clearCount++;
    _fragment = '';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sampleBody = '23456789ABCDEFGHJKLMNPQRST';
  final sampleSecret = JoinSecret.tryParse('JOIN-$sampleBody')!;

  group('Fix 4.2: takeInviteFromUrl unit tests', () {
    test('valid campaign invite returns it and clears once', () {
      final port = _FakeInviteUrlPort('#join=JOIN-$sampleBody&kind=campaign');
      final result = takeInviteFromUrl(port);

      expect(result.status, equals(StartupInviteStatus.valid));
      expect(result.invite, isNotNull);
      expect(result.invite!.kind, equals(InviteKind.campaign));
      expect(result.invite!.secret, equals(sampleSecret));
      expect(port.clearCount, equals(1));
      expect(port.readCount, equals(1));
    });

    test('valid dice invite returns it and clears once', () {
      final port = _FakeInviteUrlPort('#join=JOIN-$sampleBody&kind=dice');
      final result = takeInviteFromUrl(port);

      expect(result.status, equals(StartupInviteStatus.valid));
      expect(result.invite, isNotNull);
      expect(result.invite!.kind, equals(InviteKind.dice));
      expect(result.invite!.secret, equals(sampleSecret));
      expect(port.clearCount, equals(1));
      expect(port.readCount, equals(1));
    });

    test('broken join= fragment returns invalid and still clears', () {
      final port = _FakeInviteUrlPort('#join=JOIN-BROKEN&kind=campaign');
      final result = takeInviteFromUrl(port);

      expect(result.status, equals(StartupInviteStatus.invalid));
      expect(result.invite, isNull);
      expect(port.clearCount, equals(1));
      expect(port.readCount, equals(1));
    });

    test('fragment without join= does nothing', () {
      final port = _FakeInviteUrlPort('#/');
      final result = takeInviteFromUrl(port);

      expect(result.status, equals(StartupInviteStatus.none));
      expect(result.invite, isNull);
      expect(port.clearCount, equals(0));
      expect(port.readCount, equals(1));
    });
  });

  group('Fix 4.2: LandingScreen startup invite widget tests', () {
    final harness = HiveTestHarness();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await harness.setUpInMemory();
      sl.reset();
      final replica = ReplicaId('startup_invite_test_replica');
      final clock = StatefulHlcClock(replicaId: replica);
      final registry = CampaignRegistryService.newInstance();
      CampaignRegistryService.instance = registry;
      final campRepo = LocalCampaignRepository(
        replicaId: replica,
        clock: clock,
        characterRepo: LocalCharacterRepository(),
      );
      sl.registerSingleton<ICampaignRepository>(campRepo);
      sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
      configureTestServices(
        repository: campRepo,
        replicaId: replica,
        clock: clock,
        registryService: registry,
      );
      final partyService = PartyRoomService.newInstance(
        replicaId: replica,
        clock: clock,
        registry: registry,
        diceRoomService: createBoundTestDiceRoomService(),
      );
      PartyRoomService.setCustomInstanceForTesting(partyService);
      addTearDown(() async {
        campRepo.dispose();
        PartyRoomService.resetCustomInstanceForTesting();
        CampaignRegistryService.resetInstanceForTesting();
        sl.reset();
        await harness.tearDown();
      });
    });

    testWidgets(
      'Fix 4.2 startup with campaign invite opens JoinCampaignDialog and shows Invite link received',
      (tester) async {
        final port = _FakeInviteUrlPort('#join=JOIN-$sampleBody&kind=campaign');
        final startupInvite = takeInviteFromUrl(port);
        expect(port.clearCount, equals(1));

        final settings = SettingsProvider();
        await tester.pumpWidget(
          SettingsScope(
            notifier: settings,
            child: MaterialApp(
              home: LandingScreen(startupInvite: startupInvite),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Join Existing Campaign'), findsOneWidget);
        expect(find.text('Invite link received'), findsOneWidget);
        expect(find.textContaining(sampleBody), findsNothing);
      },
    );

    testWidgets(
      'Fix 4.2 startup with broken invite shows invalid snack bar',
      (tester) async {
        final port = _FakeInviteUrlPort('#join=BAD&kind=campaign');
        final startupInvite = takeInviteFromUrl(port);
        expect(port.clearCount, equals(1));

        final settings = SettingsProvider();
        await tester.pumpWidget(
          SettingsScope(
            notifier: settings,
            child: MaterialApp(
              home: LandingScreen(startupInvite: startupInvite),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(StartupInviteResult.invalidMessage), findsOneWidget);
      },
    );
  });
}
