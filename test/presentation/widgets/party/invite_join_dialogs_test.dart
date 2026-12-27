import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';

import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/invite_link.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/dialogs/join_create_room_dialog.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party/campaign_dialogs/join_campaign_dialog.dart';

import '../../../test_doubles/fake_room_document_port.dart';
import '../../../test_doubles/hive_test_harness.dart';
import '../../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final harness = HiveTestHarness();
  late RecordingRoomDocumentPort roomDocPort;
  late DiceRoomService diceService;
  String? mockClipboardText;

  setUp(() async {
    mockClipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, Object?>{'text': mockClipboardText};
      }
      return null;
    });
    SharedPreferences.setMockInitialValues({});
    await harness.setUpInMemory();
    sl.reset();
    final replica = ReplicaId('invite_join_dialogs_test_replica');
    final clock = StatefulHlcClock(replicaId: replica);
    final registry = CampaignRegistryService.newInstance();
    CampaignRegistryService.instance = registry;
    roomDocPort = RecordingRoomDocumentPort();
    final campRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: LocalCharacterRepository(),
    );
    sl.registerSingleton<ICampaignRepository>(campRepo);
    sl.registerSingleton<IRoomDocumentPort>(roomDocPort);
    configureTestServices(
      repository: campRepo,
      replicaId: replica,
      clock: clock,
      registryService: registry,
    );
    diceService = DiceRoomService();
    diceService.leaveRoom();
    final partyService = PartyRoomService.newInstance(
      replicaId: replica,
      clock: clock,
      registry: registry,
      diceRoomService: diceService,
      roomDocumentPort: roomDocPort,
    );
    partyService.setFirebaseAvailableForTesting(true);
    PartyRoomService.setCustomInstanceForTesting(partyService);
    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      campRepo.dispose();
      PartyRoomService.resetCustomInstanceForTesting();
      CampaignRegistryService.resetInstanceForTesting();
      sl.reset();
      await harness.tearDown();
    });
  });

  group('Fix 4.3: Join dialogs invite & old-code rules', () {
    testWidgets(
      'JoinCampaignDialog shows Invite link or room code label and hint',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: JoinCampaignDialog())),
        );
        await tester.pumpAndSettle();

        expect(find.text('Invite link or room code'), findsOneWidget);
        expect(find.text('Paste the invite link from your DM'), findsOneWidget);
      },
    );

    testWidgets(
      'JoinCampaignDialog with pasted invite link does one lookup at derived id',
      (tester) async {
        final secret = JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
        final link = InviteLink.build(
          Uri.parse('https://5e.dangerouslynerdy.com'),
          InviteKind.campaign,
          secret,
        );
        roomDocPort.roomDataByCode[secret.roomId] = <String, dynamic>{
          'roomCode': secret.roomId,
          'code': secret.roomId,
          'campaignName': 'Secret Keep',
          'campaignId': 'camp_secret',
          'rulesetId': 'dnd5e_2024',
          'hostKeyHash': 'h' * 64,
          'version': 1,
          'lastUpdated': DateTime.utc(2026, 12, 26).toIso8601String(),
          'expiresAt': DateTime.utc(2027, 1, 25).toIso8601String(),
        };

        String? joinedRoom;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: JoinCampaignDialog(onJoined: (r) => joinedRoom = r),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, link);
        await tester.pumpAndSettle();

        expect(find.text('Invite link received'), findsOneWidget);

        await tester.tap(find.text('Join Room'));
        await tester.pumpAndSettle();

        expect(joinedRoom, equals(secret.roomId));
        expect(roomDocPort.getRoomDocumentCalls, equals([secret.roomId]));
      },
    );

    testWidgets(
      'JoinCampaignDialog with old code keeps legacy multi-spelling lookup (control)',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: JoinCampaignDialog())),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'OLD123');
        await tester.tap(find.text('Join Room'));
        await tester.pumpAndSettle();

        expect(roomDocPort.getRoomDocumentCalls.length, greaterThan(1));
        expect(roomDocPort.getRoomDocumentCalls, contains('ROOM-OLD123'));
      },
    );

    testWidgets(
      'JoinCampaignDialog pasted block with both Invite and Room prefers Invite',
      (tester) async {
        final secret = JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
        final link = InviteLink.build(
          Uri.parse('https://5e.dangerouslynerdy.com'),
          InviteKind.campaign,
          secret,
        );
        mockClipboardText =
            'Room: ROOM-OLD999\nInvite: $link\nHostKey: host-key-xyz';

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: JoinCampaignDialog())),
        );
        await tester.pumpAndSettle();

        // Expand DM join section and tap Paste from clipboard
        await tester.tap(find.text('I have a DM Passkey / Host Code'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Paste from clipboard'));
        await tester.pumpAndSettle();

        expect(find.text('Invite link received'), findsOneWidget);
        expect(find.text('ROOM-OLD999'), findsNothing);
      },
    );

    testWidgets(
      'JoinCreateRoomDialog with pasted invite link joins derived id',
      (tester) async {
        final secret = JoinSecret.tryParse('JOIN-23456789ABCDEFGHJKLMNPQRST')!;
        final link = InviteLink.build(
          Uri.parse('https://5e.dangerouslynerdy.com'),
          InviteKind.dice,
          secret,
        );
        String? joinedRoom;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: JoinCreateRoomDialog(
                campaigns: const [],
                initialPlayerName: 'Alden',
                onJoinRoom: (room, _) => joinedRoom = room,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Invite link or room code'),
          link,
        );
        await tester.pumpAndSettle();
        expect(find.text('Invite link received'), findsOneWidget);

        await tester.tap(find.text('Enter Room'));
        await tester.pumpAndSettle();

        expect(joinedRoom, equals(secret.roomId));
        expect(diceService.activeJoinSecret, equals(secret));
      },
    );

    testWidgets(
      'JoinCreateRoomDialog rejects typed ABC with no room document on server',
      (tester) async {
        String? joinedRoom;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: JoinCreateRoomDialog(
                campaigns: const [],
                initialPlayerName: 'Alden',
                onJoinRoom: (room, _) => joinedRoom = room,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Invite link or room code'),
          'ABC',
        );
        await tester.tap(find.text('Enter Room'));
        await tester.pumpAndSettle();

        expect(joinedRoom, isNull);
        expect(
          find.text(
            "That old room code isn't open. Paste an invite link, or press New to start a room.",
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'JoinCreateRoomDialog accepts typed old code when room document exists on server (control)',
      (tester) async {
        roomDocPort.roomDataByCode['ROOM-OLD123'] = <String, dynamic>{
          'roomCode': 'ROOM-OLD123',
        };
        String? joinedRoom;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: JoinCreateRoomDialog(
                campaigns: const [],
                initialPlayerName: 'Alden',
                onJoinRoom: (room, _) => joinedRoom = room,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Invite link or room code'),
          'ROOM-OLD123',
        );
        await tester.tap(find.text('Enter Room'));
        await tester.pumpAndSettle();

        expect(joinedRoom, equals('ROOM-OLD123'));
      },
    );
  });
}
