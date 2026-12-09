import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/party_room_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/theme/app_theme.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:vtt_engine_core/ports/i_network_time_port.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/room_connection_badge.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/fake_blob_network.dart';
import '../../test_doubles/fake_blob_store.dart';
import '../../test_doubles/service_test_configurator.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_transfer_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/map/active_map_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/map/map_screen.dart';

class _MockSyncTransport implements IP2pTransportPort {
  final StreamController<String> _incoming =
      StreamController<String>.broadcast();
  bool disconnected = false;

  @override
  TransportState currentState = TransportState.connecting;

  @override
  Map<String, int> peerLastSeen = const {};

  @override
  Future<void> broadcastPayload(String jsonPayload) async {}

  @override
  Stream<String> watchIncomingPayloads() => _incoming.stream;

  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {}

  @override
  Future<void> disconnect() async {
    disconnected = true;
    await _incoming.close();
  }

  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);

  @override
  Future<void> prepareSession() async {}

  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async =>
      false;
}

class _MockTimePort implements INetworkTimePort {
  @override
  Future<int> getNetworkTimeMs() async => DateTime.now().millisecondsSinceEpoch;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget createWidgetUnderTest(
    String roomCode,
    PartyRoomService partyService,
    CampaignRegistryService registry, {
    String? initialPlayerName,
    DiceRoomService? diceService,
  }) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: PartyRoomScreen(
        roomCode: roomCode,
        initialPlayerName: initialPlayerName ?? 'DM',
        partyService: partyService,
        registry: registry,
        diceService: diceService,
      ),
    );
  }

  group('PartyRoomScreen Widget Tests', () {
    late CampaignRegistryService registry;
    late PartyRoomService partyService;
    final harness = HiveTestHarness();

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await harness.setUpInMemory();
      registry = CampaignRegistryService.newInstance();
      final repId = ReplicaId('party_room_screen_test_replica');
      final testClock = StatefulHlcClock(
        replicaId: repId,
      );
      final campRepo = LocalCampaignRepository(
        replicaId: repId,
        clock: testClock,
        characterRepo: LocalCharacterRepository(),
      );
      sl.registerSingleton<ICampaignRepository>(campRepo);
      sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());

      final net = FakeBlobNetwork();
      final chan = net.createChannel('party_test');
      final fakeStore = FakeBlobStore();
      final transfer = BlobTransferService(
        channel: chan,
        store: fakeStore,
        servableRefs: () => const [],
      );
      final mapCtrl = ActiveMapController(
        campaignRepo: campRepo,
        transfer: transfer,
        store: fakeStore,
        channel: chan,
        transportState: () => TransportState.webRtc,
      );
      sl.registerSingleton<ActiveMapController>(mapCtrl);
      final mockTransport = _MockSyncTransport();
      sl.registerSingleton<IP2pTransportPort>(mockTransport);
      final testDiceService = createBoundTestDiceRoomService();
      final orchestrator = RoomSyncOrchestrator(
        replicaId: repId,
        transportPort: mockTransport,
        payloadMapper: const RoomSyncPayloadMapper(),
        campaignRepo: campRepo,
        reconciliationService: RoomStateReconciliationService(
          networkTimeProvider: () =>
              DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
        clockSyncService: ClockSyncService(networkTimePort: _MockTimePort()),
        diceRoomService: testDiceService,
        clock: testClock,
        telemetryInterval: const Duration(milliseconds: 100),
      );
      sl.registerSingleton<RoomSyncOrchestrator>(orchestrator);
      final starter = RoomSessionStarter(orchestrator: orchestrator, maps: mapCtrl);
      sl.registerSingleton<RoomSessionStarter>(starter);
      configureTestServices(
        repository: campRepo,
        replicaId: repId,
        clock: testClock,
        registryService: registry,
        blobStore: fakeStore,
        transport: mockTransport,
        orchestrator: orchestrator,
        sessionStarter: starter,
      );


      partyService = PartyRoomService.newInstance(
        replicaId: repId,
        clock: testClock,
        registry: registry,
        diceRoomService: testDiceService,
      );
      PartyRoomService.setCustomInstanceForTesting(partyService);
      addTearDown(() async {
        orchestrator.stopSynchronization();
        campRepo.dispose();
        PartyRoomService.resetCustomInstanceForTesting();
        sl.reset();
        await harness.tearDown();
      });
    });

    testWidgets('Renders header, coin purse card, and tabs', (tester) async {
      const roomCode = 'ROOM-TEST01';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Chronicles of the Dragon',
        role: CampaignRole.host,
        hostKey: 'secret-key-1',
        characterId: 'DM Kevin',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);
      await partyService.createCampaign(
        campaignName: 'Chronicles of the Dragon',
        customRoomCode: roomCode,
        playerName: 'DM Kevin',
      );

      await partyService.depositCoins(
        roomCode: roomCode,
        playerName: 'DM',
        gp: 250,
        pp: 5,
      );

      await tester
          .pumpWidget(createWidgetUnderTest(roomCode, partyService, registry));
      await tester.pumpAndSettle();

      expect(find.text('Chronicles of the Dragon'), findsOneWidget);
      expect(find.text(roomCode), findsOneWidget);
      expect(find.text('DM'), findsWidgets);

      expect(find.text('Party Coin Vault & Reserve'), findsOneWidget);
      expect(find.text('Deposit Coins'), findsOneWidget);
      expect(find.text('Withdraw'), findsOneWidget);
      expect(find.text('Party Share Calculator'), findsOneWidget);

      // Verify coin counters
      expect(find.text('250'), findsOneWidget); // GP
      expect(find.text('5'), findsOneWidget); // PP
    });

    testWidgets('Tapping Deposit Coins opens CoinTransactionDialog',
        (tester) async {
      const roomCode = 'ROOM-TEST02';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Test Campaign',
        role: CampaignRole.player,
        characterId: 'Sylas',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);

      await tester
          .pumpWidget(createWidgetUnderTest(roomCode, partyService, registry));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Deposit Coins'));
      await tester.pumpAndSettle();

      expect(find.text('Quick Add Gold (GP):'), findsOneWidget);
      expect(find.text('+10 GP'), findsOneWidget);
      expect(find.text('+100 GP'), findsOneWidget);
    });

    testWidgets('Displays vault loot items with Claim and Attunement actions',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const roomCode = 'ROOM-TEST03';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Item Test Campaign',
        role: CampaignRole.host,
        hostKey: 'test-key',
        characterId: 'DM',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);
      await partyService.createCampaign(
        campaignName: 'Item Test Campaign',
        customRoomCode: roomCode,
        playerName: 'DM',
      );

      final ring = PartyLootItem(
        id: 'ring_protection_1',
        name: 'Ring of Protection',
        category: 'magicItem',
        count: 1,
        gpValue: 3500.0,
        requiresAttunement: true,
        createdAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 30)),
      );
      await partyService.addLootItem(
          roomCode: roomCode, playerName: 'DM', item: ring);

      await tester
          .pumpWidget(createWidgetUnderTest(roomCode, partyService, registry));
      await tester.pumpAndSettle();

      expect(find.text('Ring of Protection'), findsOneWidget);
      expect(find.text('In Vault (Unclaimed)'), findsOneWidget);
      expect(find.text('Claim'), findsOneWidget);

      // Claim item
      await tester.ensureVisible(find.text('Claim'));
      await tester.tap(find.text('Claim'));
      await tester.pumpAndSettle();

      expect(find.text('Claimed by You'), findsOneWidget);
      expect(find.text('Attune'), findsOneWidget);
    });

    testWidgets('Switching tabs to Dice Feed and Audit Log', (tester) async {
      const roomCode = 'ROOM-TEST04';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Tab Test',
        role: CampaignRole.player,
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);

      await tester
          .pumpWidget(createWidgetUnderTest(roomCode, partyService, registry));
      await tester.pumpAndSettle();

      // Switch to Dice Feed tab
      await tester.tap(find.text('Dice Feed'));
      await tester.pumpAndSettle();

      expect(find.text('Open Dice Roller'), findsOneWidget);

      // Switch to Loot & Trash Log tab
      await tester.tap(find.text('Loot & Trash Log'));
      await tester.pumpAndSettle();

      expect(find.text('Event Audit Log'), findsOneWidget);
      expect(find.text('Vault Trash & Restore'), findsOneWidget);
    });

    testWidgets('Active Character Banner, Switch Dialog, and Roster Manager',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const roomCode = 'ROOM-ROSTER01';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Fellowship Campaign',
        role: CampaignRole.host,
        hostKey: 'host-secret',
        characterId: 'Alden',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);
      await partyService.createCampaign(
        campaignName: 'Fellowship Campaign',
        customRoomCode: roomCode,
        playerName: 'DM',
      );

      await partyService.addCharacterToRoster(
        roomCode: roomCode,
        characterName: 'Alden',
        playerName: 'DM',
      );
      await partyService.addCharacterToRoster(
        roomCode: roomCode,
        characterName: 'Corin (Rogue)',
        playerName: 'DM',
      );

      await tester.pumpWidget(createWidgetUnderTest(
          roomCode, partyService, registry,
          initialPlayerName: 'Alden'));
      await tester.pumpAndSettle();

      // Check Active Character Banner
      expect(find.text('ACTIVE CHARACTER / SESSION IDENTITY'), findsOneWidget);
      expect(find.text('Alden'), findsWidgets);
      expect(find.text('Corin (Rogue)'), findsWidgets);

      // Tap Quick Roster Select chip for 'Corin (Rogue)'
      await tester.tap(find.text('Corin (Rogue)').first);
      await tester.pumpAndSettle();

      expect(find.text('Corin (Rogue)'), findsWidgets);

      // Open Switch Dialog
      await tester.tap(find.text('Switch'));
      await tester.pumpAndSettle();

      expect(find.text('Select Active Character'), findsOneWidget);
      expect(find.text('Character / Player Name'), findsOneWidget);
      expect(find.text('Confirm Identity'), findsOneWidget);

      // Cancel dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Open Party Roster Dialog via AppBar icon
      await tester.tap(find.byTooltip('Party Roster & Characters'));
      await tester.pumpAndSettle();

      expect(find.text('Party Character Roster'), findsOneWidget);
      expect(find.text('Add Character / Player'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'PartyRoomScreen embeds RoomConnectionBadge and receives telemetry',
        (tester) async {
      const roomCode = 'ROOM-CONN01';
      final transport = _MockSyncTransport();
      final orchClock = StatefulHlcClock(replicaId: ReplicaId('test_orch_screen'));
      final repoClock = StatefulHlcClock(replicaId: ReplicaId('test_repo'));
      final orchestrator = RoomSyncOrchestrator(
        replicaId: ReplicaId('test_orch_screen'),
        transportPort: transport,
        payloadMapper: const RoomSyncPayloadMapper(),
        clock: orchClock,
        campaignRepo:
            LocalCampaignRepository(
              replicaId: ReplicaId('test_repo'),
              clock: repoClock,
            ),
        reconciliationService: RoomStateReconciliationService(
          networkTimeProvider: () =>
              DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
        clockSyncService: ClockSyncService(networkTimePort: _MockTimePort()),
      );

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: PartyRoomScreen(
          roomCode: roomCode,
          initialPlayerName: 'DM',
          partyService: partyService,
          registry: registry,
          orchestrator: orchestrator,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(RoomConnectionBadge), findsOneWidget);
      expect(find.text('Connecting... (0)'), findsOneWidget);

      orchestrator.stopSynchronization();
    });

    testWidgets(
        'Live dice feed immediately renders cached rolls and persists across tab switches',
        (tester) async {
      const roomCode = 'ROOM-FEED-TEST';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Dice Feed Campaign',
        role: CampaignRole.player,
        characterId: 'Valen',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);

      final diceService = createBoundTestDiceRoomService();
      final roll1 = RoomRoll(
        id: 'feed-roll-1',
        roomCode: roomCode,
        playerName: 'Sylas',
        timestamp: DateTime.now(),
        formulaString: '1d20 + 7',
        total: 24,
        individualRolls: [17],
        isCrit: false,
        isFumble: false,
      );
      diceService.ingestRemoteRoll(roll1);

      await tester.pumpWidget(createWidgetUnderTest(
        roomCode,
        partyService,
        registry,
        initialPlayerName: 'Valen',
        diceService: diceService,
      ));
      await tester.pumpAndSettle();

      // Switch to Dice Feed tab
      await tester.tap(find.text('Dice Feed'));
      await tester.pumpAndSettle();

      // Verify roll1 is immediately visible without visiting roll app
      expect(find.text('Sylas'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);
      expect(
          find.text(
              'No dice rolls logged yet for this room.\nRoll dice to broadcast in real time!'),
          findsNothing);

      // Switch to Party Vault tab (tab 0)
      await tester.tap(find.text('Party Vault'));
      await tester.pumpAndSettle();
      expect(find.text('Party Coin Vault & Reserve'), findsOneWidget);

      // Switch back to Dice Feed tab (tab 1)
      await tester.tap(find.text('Dice Feed'));
      await tester.pumpAndSettle();

      // Verify roll1 is STILL visible and did NOT disappear
      expect(find.text('Sylas'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);

      // Ingest a second roll in real-time
      final roll2 = RoomRoll(
        id: 'feed-roll-2',
        roomCode: roomCode,
        playerName: 'Dain',
        timestamp: DateTime.now(),
        formulaString: '1d12 + 5',
        total: 16,
        individualRolls: [11],
        isCrit: false,
        isFumble: false,
      );
      diceService.ingestRemoteRoll(roll2);
      await tester.pumpAndSettle();

      // Both rolls should now be present in the live feed
      expect(find.text('Dain'), findsOneWidget);
      expect(find.text('16'), findsOneWidget);
      expect(find.text('Sylas'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);
    });

    testWidgets(
        'Active character banner renders horizontally without squishing on mobile view (360x640)',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const roomCode = 'ROOM-MOBILE01';
      final membership = CampaignMembership(
        roomCode: roomCode,
        campaignName: 'Mobile Expedition',
        role: CampaignRole.player,
        characterId: 'Elven Ranger',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(membership);

      await tester.pumpWidget(createWidgetUnderTest(
        roomCode,
        partyService,
        registry,
        initialPlayerName: 'Elven Ranger',
      ));
      await tester.pumpAndSettle();

      // Verify the title text exists
      final titleFinder = find.text('ACTIVE CHARACTER / SESSION IDENTITY');
      expect(titleFinder, findsOneWidget);

      // Verify width of title: it should have ample width (>200px) and not be squished into a narrow column
      final titleSize = tester.getSize(titleFinder);
      expect(titleSize.width, greaterThan(200));

      // Verify player name is rendered
      expect(find.text('Elven Ranger'), findsWidgets);

      // Verify action buttons wrap below and are visible and clickable
      expect(find.text('Link'), findsOneWidget);
      expect(find.text('Switch'), findsOneWidget);
      expect(find.text('Sheet'), findsOneWidget);
      expect(find.text('Claim DM'), findsOneWidget);
      expect(find.text('Roster'), findsOneWidget);

      // Tap Switch to ensure actions remain interactive on mobile
      await tester.tap(find.text('Switch'));
      await tester.pumpAndSettle();

      expect(find.text('Select Active Character'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('V7: the Map button is present for a player and for a DM; tapping it pushes a MapScreen whose canEditMap matches the role', (tester) async {
      // 1. Player role
      const playerRoom = 'ROOM-MAP-P';
      final playerMem = CampaignMembership(
        roomCode: playerRoom,
        campaignName: 'Player Campaign',
        role: CampaignRole.player,
        characterId: 'Player1',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(playerMem);

      await tester.pumpWidget(createWidgetUnderTest(playerRoom, partyService, registry));
      await tester.pumpAndSettle();

      final mapButtonFinder = find.byTooltip('Map');
      expect(mapButtonFinder, findsOneWidget);

      await tester.tap(mapButtonFinder);
      await tester.pumpAndSettle();

      final playerMapScreenFinder = find.byType(MapScreen);
      expect(playerMapScreenFinder, findsOneWidget);
      final playerMapScreen = tester.widget<MapScreen>(playerMapScreenFinder);
      expect(playerMapScreen.canEditMap, isFalse);

      // Pop back
      Navigator.pop(tester.element(playerMapScreenFinder));
      await tester.pumpAndSettle();

      // 2. DM role
      const dmRoom = 'ROOM-MAP-DM';
      final dmMem = CampaignMembership(
        roomCode: dmRoom,
        campaignName: 'DM Campaign',
        role: CampaignRole.host,
        hostKey: 'secret-dm-key',
        characterId: 'DM Kevin',
        lastPlayed: DateTime.now(),
      );
      await registry.saveMembership(dmMem);
      await partyService.createCampaign(
        campaignName: 'DM Campaign',
        customRoomCode: dmRoom,
        playerName: 'DM Kevin',
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(createWidgetUnderTest(dmRoom, partyService, registry));
      await tester.pumpAndSettle();

      final dmMapButtonFinder = find.byTooltip('Map');
      expect(dmMapButtonFinder, findsOneWidget);

      await tester.tap(dmMapButtonFinder);
      await tester.pumpAndSettle();

      final dmMapScreenFinder = find.byType(MapScreen);
      expect(dmMapScreenFinder, findsOneWidget);
      final dmMapScreen = tester.widget<MapScreen>(dmMapScreenFinder);
      expect(dmMapScreen.canEditMap, isTrue);
    });
  });
}
