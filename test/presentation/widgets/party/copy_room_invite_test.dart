import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';

import 'package:dangerously_nerdy_5e_toolkit/application/services/room_connection_telemetry.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/invite_link.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party/campaign_dialogs/create_campaign_dialog.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party/campaign_dialogs/share_dm_passkey_dialog.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party/copy_room_invite.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/room_banner_widget.dart';

import '../../../test_doubles/fake_room_document_port.dart';
import '../../../test_doubles/hive_test_harness.dart';
import '../../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final harness = HiveTestHarness();
  String? copiedText;
  late DiceRoomService diceService;

  setUp(() async {
    copiedText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<Object?, Object?>?;
        copiedText = args?['text'] as String?;
      }
      return null;
    });
    SharedPreferences.setMockInitialValues({});
    await harness.setUpInMemory();
    sl.reset();
    final replica = ReplicaId('copy_room_invite_test_replica');
    final clock = StatefulHlcClock(replicaId: replica);
    final registry = CampaignRegistryService.newInstance();
    CampaignRegistryService.instance = registry;
    final campRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: LocalCharacterRepository(),
    );
    final noopTransport = NoOpP2pTransportPort();
    final noopOrch = NoOpRoomSyncOrchestrator();
    final noopStarter = NoOpRoomSessionStarter();
    sl.registerSingleton<ICampaignRepository>(campRepo);
    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
    sl.registerSingleton<IP2pTransportPort>(noopTransport);
    sl.registerSingleton<RoomSyncOrchestrator>(noopOrch);
    sl.registerSingleton<RoomSessionStarter>(noopStarter);
    configureTestServices(
      repository: campRepo,
      replicaId: replica,
      clock: clock,
      registryService: registry,
      transport: noopTransport,
      orchestrator: noopOrch,
      sessionStarter: noopStarter,
    );
    diceService = DiceRoomService();
    diceService.leaveRoom();
    final partyService = PartyRoomService.newInstance(
      replicaId: replica,
      clock: clock,
      registry: registry,
      diceRoomService: diceService,
    );
    PartyRoomService.setCustomInstanceForTesting(partyService);
    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      diceService.leaveRoom();
      campRepo.dispose();
      PartyRoomService.resetCustomInstanceForTesting();
      CampaignRegistryService.resetInstanceForTesting();
      sl.reset();
      await harness.tearDown();
    });
  });

  group('Fix 4.4: Copy invite link and create/passkey dialog copy', () {
    testWidgets(
      'ShareDmPasskeyDialog copies Invite link and HostKey for room with secret',
      (tester) async {
        final secret = JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
        final membership = CampaignMembership(
          roomCode: secret.roomId,
          campaignName: 'Secret Vault',
          role: CampaignRole.host,
          hostKey: 'host-key-1234',
          characterId: 'DM',
          lastPlayed: DateTime.utc(2026, 12, 26),
          joinSecret: secret,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ShareDmPasskeyDialog(membership: membership)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Copy Passkey'));
        await tester.pumpAndSettle();

        expect(copiedText, isNotNull);
        expect(copiedText, startsWith('Invite: '));
        expect(
          copiedText,
          contains('#join=JOIN-23456789ABCDEFGHJKLMNPQRST&kind=campaign'),
        );
        expect(copiedText, contains('\nHostKey: host-key-1234'));
      },
    );

    testWidgets(
      'ShareDmPasskeyDialog keeps Room and HostKey format for old room without secret',
      (tester) async {
        final membership = CampaignMembership(
          roomCode: 'ROOM-OLD123',
          campaignName: 'Legacy Vault',
          role: CampaignRole.host,
          hostKey: 'host-key-legacy',
          characterId: 'DM',
          lastPlayed: DateTime.utc(2026, 12, 26),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ShareDmPasskeyDialog(membership: membership)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Copy Passkey'));
        await tester.pumpAndSettle();

        expect(copiedText, equals('Room: ROOM-OLD123\nHostKey: host-key-legacy'));
      },
    );

    testWidgets(
      'CreateCampaignDialog success snack bar does not show room code and prompts Copy invite link',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => CreateCampaignDialog.show(
                    context,
                    initialCampaignName: 'Dragon Spire',
                  ),
                  child: const Text('Open Create'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open Create'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Create Campaign'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Campaign "Dragon Spire" created. Use Copy invite link to invite your players.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'RoomBannerWidget shows Copy invite link for secret room and Copy room code for old room',
      (tester) async {
        final secret = JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
        diceService.joinRoomBySecret(
          secret: secret,
          playerName: 'Alden',
          remember: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RoomBannerWidget(
                roomService: diceService,
                telemetryStream: const Stream<RoomConnectionTelemetry>.empty(),
                initialTelemetry: const RoomConnectionTelemetry(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final inviteCopyBtn = find.byTooltip('Copy invite link');
        expect(inviteCopyBtn, findsOneWidget);
        await tester.tap(inviteCopyBtn);
        await tester.pumpAndSettle();

        expect(
          copiedText,
          contains('#join=JOIN-23456789ABCDEFGHJKLMNPQRST&kind=dice'),
        );
        expect(
          find.text('Invite link copied. Paste it into your group chat.'),
          findsOneWidget,
        );

        // Now switch to an old room without a secret
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
            .clearSnackBars();
        diceService.joinRoom('ROOM-OLD123', 'Alden', remember: false);
        await tester.pumpAndSettle();

        final oldCopyBtn = find.byTooltip('Copy room code');
        expect(oldCopyBtn, findsOneWidget);
        await tester.tap(oldCopyBtn);
        await tester.pumpAndSettle();

        expect(copiedText, equals('ROOM-OLD123'));
        expect(find.text('Room code copied.'), findsOneWidget);
        expect(find.textContaining('Copied "ROOM-OLD123"'), findsNothing);
      },
    );

    testWidgets(
      'copyRoomInvite helper handles campaign kind with and without secret',
      (tester) async {
        final secret = JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => copyRoomInvite(
                        context,
                        roomCode: secret.roomId,
                        kind: InviteKind.campaign,
                        joinSecret: secret,
                      ),
                      child: const Text('Copy New'),
                    ),
                    ElevatedButton(
                      onPressed: () => copyRoomInvite(
                        context,
                        roomCode: 'ROOM-LEGACY',
                        kind: InviteKind.campaign,
                        joinSecret: null,
                      ),
                      child: const Text('Copy Old'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Copy New'));
        await tester.pumpAndSettle();
        expect(
          copiedText,
          contains('#join=JOIN-23456789ABCDEFGHJKLMNPQRST&kind=campaign'),
        );
        expect(
          find.text('Invite link copied. Paste it into your group chat.'),
          findsOneWidget,
        );

        ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
            .clearSnackBars();
        await tester.tap(find.text('Copy Old'));
        await tester.pumpAndSettle();
        expect(copiedText, equals('ROOM-LEGACY'));
        expect(find.text('Room code copied.'), findsOneWidget);
      },
    );
  });
}
