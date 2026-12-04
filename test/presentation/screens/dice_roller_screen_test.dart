import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_connection_telemetry.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_room_lobby.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/dice_roller_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/service_test_configurator.dart';


class _MockDiceP2pTransport implements IP2pTransportPort {
  final StreamController<String> _incomingController = StreamController<String>.broadcast();
  @override
  TransportState get currentState => TransportState.offline;
  @override
  Map<String, int> get peerLastSeen => const {};
  @override
  Future<void> initializeRoom(String roomCode, String localNodeId) async {}
  @override
  Future<void> broadcastPayload(String jsonPayload) async {}
  @override
  Stream<String> watchIncomingPayloads() => _incomingController.stream;
  @override
  Future<void> disconnect() async {}
  @override
  Duration get heartbeatTtl => const Duration(seconds: 15);
  @override
  Future<void> prepareSession() async {}
  @override
  Future<bool> probeViability(String roomCode, String localNodeId) async => false;
}

class _FakeDiceRoomSessionStarter extends Fake implements RoomSessionStarter {
  @override
  void start({required bool isHost}) {}
}

class _FakeDiceRoomSyncOrchestrator extends Fake implements RoomSyncOrchestrator {
  @override
  bool get isSynchronizing => false;
  @override
  Stream<RoomConnectionTelemetry> watchTelemetry() => const Stream.empty();
  @override
  RoomConnectionTelemetry get currentTelemetry =>
      const RoomConnectionTelemetry(state: TransportState.offline, peerCount: 0);
  @override
  void stopSynchronization() {}
}

class _MockDiceCampaignRepo implements ICampaignRepository {
  @override
  CampaignProfile? get activeProfile => null;
  @override
  String? get activeProfileId => null;
  @override
  List<CampaignProfile> get allProfiles => [];
  @override
  Future<void> deleteProfile(String id) async {}
  @override
  Future<CampaignProfile?> getActiveProfile() async => null;
  @override
  Future<CampaignProfile?> getProfile(String id) async => null;
  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => [];
  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) async => throw UnimplementedError();
  @override
  Future<void> putProfile(CampaignProfile profile) async {}
  @override
  Future<void> setActiveProfileId(String id) async {}
  @override
  Stream<CampaignProfile?> watchActiveProfile() => const Stream.empty();
  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => const Stream.empty();
}

class _FakeDicePartyRoomService extends Fake implements PartyRoomService {
  @override
  final IRoomDocumentPort roomDocPort = RecordingRoomDocumentPort();

  @override
  PartyRoomLobby? getCachedLobby(String roomCode) => null;

  @override
  Future<void> syncAllExistingCampaignsToFirestore() async {}

  @override
  Future<CampaignProfile> openRoomProfile(
    String roomCode, [
    String? lobbyCampaignId,
    String? lobbyRulesetId,
  ]) async {
    return CampaignProfile.placeholder(
      id: "campaign_\$roomCode",
      roomCode: roomCode,
      name: "Test Campaign",
      stagingTitle: "Test Campaign Staging",
      createdAt: DateTime.now(),
      lastPlayedAt: DateTime.now(),
    );
  }
}

void main() {

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetTestServices();
    sl.reset();
    final transport = _MockDiceP2pTransport();
    final orchestrator = _FakeDiceRoomSyncOrchestrator();
    final starter = _FakeDiceRoomSessionStarter();
    sl.registerSingleton<IP2pTransportPort>(transport);
    sl.registerSingleton<RoomSyncOrchestrator>(orchestrator);
    sl.registerSingleton<RoomSessionStarter>(starter);
    configureTestCampaignProfileService(repository: _MockDiceCampaignRepo());
    DiceRoomService.configure(
      transport: transport,
      orchestrator: orchestrator,
      sessionStarter: starter,
      nowMs: () => DateTime.now().millisecondsSinceEpoch,
    );
    PartyRoomService.setCustomInstanceForTesting(_FakeDicePartyRoomService());
  });

  tearDown(() {
    DiceRoomService().leaveRoom();
    PartyRoomService.setCustomInstanceForTesting(null);
    resetTestServices();
    sl.reset();
  });

  Widget createTestableWidget(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  testWidgets('DiceRollerScreen displays die choices and initial state',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    expect(find.text('Dice Roller'), findsOneWidget);
    expect(find.text('Select Die'), findsOneWidget);
    expect(find.text('D20'), findsWidgets);
    expect(find.text('D6'), findsOneWidget);
    expect(find.text('CUSTOM (d7)'), findsOneWidget);

    expect(find.text('Tap ROLL to roll the dice!'), findsOneWidget);
  });

  testWidgets('Tapping ROLL generates a result and populates Roll History',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Tap ROLL button
    final rollButton = find.widgetWithText(ElevatedButton, 'ROLL 1D20');
    expect(rollButton, findsOneWidget);

    await tester.ensureVisible(rollButton);
    await tester.tap(rollButton);
    await tester.pumpAndSettle();

    // Initial hint text is gone
    expect(find.text('Tap ROLL to roll the dice!'), findsNothing);

    // History section is present
    expect(find.text('Roll History'), findsOneWidget);
    expect(find.text('1 rolls'), findsOneWidget);
  });

  testWidgets('Increasing quantity updates ROLL button text',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Add quantity
    final addIcon = find.byIcon(Icons.add_circle_outline).first;
    await tester.tap(addIcon);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ElevatedButton, 'ROLL 2D20'), findsOneWidget);
  });

  testWidgets('Switching die to d6 updates ROLL button text',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    final d6Chip = find.text('D6');
    await tester.tap(d6Chip);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ElevatedButton, 'ROLL 1D6'), findsOneWidget);
  });

  testWidgets('Building a multi-dice pool combines multiple dice types',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Tap D6 (replaces initial 1d20 with 1d6)
    final d6Chip = find.text('D6');
    await tester.tap(d6Chip);
    await tester.pumpAndSettle();

    // Tap D8 (adds 1d8 to the pool -> 1d6 + 1d8)
    final d8Chip = find.text('D8');
    await tester.tap(d8Chip);
    await tester.pumpAndSettle();

    expect(
        find.widgetWithText(ElevatedButton, 'ROLL 1D6 + 1D8'), findsOneWidget);
  });

  testWidgets('Opening Custom Die dialog adds custom sided die to pool',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Tap Custom Die chip
    final customChip = find.text('CUSTOM (d7)');
    await tester.tap(customChip);
    await tester.pumpAndSettle();

    // Dialog title
    expect(find.text('Custom Sided Die'), findsOneWidget);

    // Enter 14
    final textField = find.byType(TextField);
    await tester.enterText(textField, '14');
    await tester.pumpAndSettle();

    // Tap Add Die
    final addDieButton = find.widgetWithText(ElevatedButton, 'Add Die');
    await tester.tap(addDieButton);
    await tester.pumpAndSettle();

    // Roll button now shows 1d14
    expect(find.widgetWithText(ElevatedButton, 'ROLL 1D14'), findsOneWidget);
  });

  testWidgets(
      'Joining a room in DiceRollerScreen immediately activates Live Feed without manual state trigger',
      (WidgetTester tester) async {
    final roomService = DiceRoomService();
    roomService.leaveRoom();

    await tester.pumpWidget(createTestableWidget(
      DiceRollerScreen(roomService: roomService),
    ));

    // Initially no live feed
    expect(find.textContaining('Live Feed:'), findsNothing);

    // Join room via room service
    roomService.joinRoom('ROOM-ALPHA', 'Corin');
    await tester.pumpAndSettle();

    // Live room feed appears immediately without requiring any other user interaction
    expect(find.text('Live Feed: ROOM-ALPHA'), findsOneWidget);
    expect(find.text('Real-Time Sync'), findsOneWidget);

    roomService.leaveRoom();
    await tester.pumpAndSettle();

    expect(find.textContaining('Live Feed:'), findsNothing);
  });

  testWidgets(
      'LiveRoomRollFeed renders batch roll and toggles to-hit papertrail',
      (WidgetTester tester) async {
    final roomService = DiceRoomService();
    roomService.leaveRoom();
    roomService.joinRoom('ROOM-BETA', 'Dain');

    await tester.pumpWidget(createTestableWidget(
      DiceRollerScreen(roomService: roomService),
    ));

    // Broadcast a batch attack roll with details
    final batchRoll = RoomRoll(
      id: 'batch_test_1',
      roomCode: 'ROOM-BETA',
      playerName: 'Dain',
      timestamp: DateTime.now(),
      formulaString: 'Batch Attack (2/2 Hits vs AC 14)',
      total: 18,
      individualRolls: [9, 9],
      details: [
        'Axe #1 (Small): d20 [16] + 5 = 21 vs AC 14 [HIT] -> 9 dmg',
        'Axe #2 (Small): d20 [19] + 5 = 24 vs AC 14 [HIT] -> 9 dmg',
      ],
      isCrit: false,
      isFumble: false,
    );

    await roomService.broadcastRoll(batchRoll);
    await tester.pumpAndSettle();

    expect(find.text('Batch Attack (2/2 Hits vs AC 14)'), findsOneWidget);
    expect(find.text('Papertrail (2)'), findsOneWidget);
    expect(find.text('To-Hit & Damage Papertrail:'), findsNothing);

    // Scroll to and tap Papertrail toggle
    await tester.ensureVisible(find.text('Papertrail (2)'));
    await tester.tap(find.text('Papertrail (2)'));
    await tester.pumpAndSettle();

    // Papertrail is now expanded
    expect(find.text('To-Hit & Damage Papertrail:'), findsOneWidget);
    expect(
        find.textContaining(
            'Axe #1 (Small): d20 [16] + 5 = 21 vs AC 14 [HIT] -> 9 dmg'),
        findsOneWidget);
    expect(
        find.textContaining(
            'Axe #2 (Small): d20 [19] + 5 = 24 vs AC 14 [HIT] -> 9 dmg'),
        findsOneWidget);

    // Scroll to and tap Hide
    await tester.ensureVisible(find.text('Hide'));
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();

    expect(find.text('To-Hit & Damage Papertrail:'), findsNothing);

    roomService.leaveRoom();
  });

  testWidgets(
      'Allows fully emptying dice pool by removing the initial d20 and adding a custom die',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Verify initial state
    expect(find.text('DICE POOL & MODIFIERS'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'ROLL 1D20'), findsOneWidget);

    // Tap remove (X) button on the d20 entry to fully empty the pool
    final removeD20Button = find.byTooltip('Remove d20 from pool');
    expect(removeD20Button, findsOneWidget);
    await tester.tap(removeD20Button);
    await tester.pumpAndSettle();

    // Pool should now show empty placeholder
    expect(find.text('Dice pool is empty. Select a die above to add.'),
        findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'SELECT DICE TO ROLL'),
        findsOneWidget);

    // Roll button is disabled
    final rollButton = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'SELECT DICE TO ROLL'));
    expect(rollButton.onPressed, isNull);

    // 'Reset Pool' button should now be visible since pool is empty
    expect(find.text('Reset Pool'), findsOneWidget);

    // Add a custom die to the empty pool
    final customChip = find.text('CUSTOM (d7)');
    await tester.tap(customChip);
    await tester.pumpAndSettle();

    expect(find.text('Custom Sided Die'), findsOneWidget);
    final textField = find.byType(TextField);
    await tester.enterText(textField, '100');
    await tester.pumpAndSettle();

    final addDieButton = find.widgetWithText(ElevatedButton, 'Add Die');
    await tester.tap(addDieButton);
    await tester.pumpAndSettle();

    // The pool now contains only the custom d100 die without any leftover d20
    expect(find.text('Dice pool is empty. Select a die above to add.'),
        findsNothing);
    expect(find.widgetWithText(ElevatedButton, 'ROLL 1D100'), findsOneWidget);
    expect(find.text('Quantity: 1'), findsOneWidget);
  });

  testWidgets(
      'Decreasing quantity of a 1-count die removes it and empties pool',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Tap '-' button on the single d20
    final decreaseBtn = find.byTooltip('Decrease quantity of d20');
    expect(decreaseBtn, findsOneWidget);
    await tester.tap(decreaseBtn);
    await tester.pumpAndSettle();

    // Pool is now empty
    expect(find.text('Dice pool is empty. Select a die above to add.'),
        findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'SELECT DICE TO ROLL'),
        findsOneWidget);

    // Tapping Reset Pool restores 1d20
    await tester.tap(find.text('Reset Pool'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ElevatedButton, 'ROLL 1D20'), findsOneWidget);
  });

  testWidgets('Saving preset is prevented when pool is empty',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestableWidget(const DiceRollerScreen()));

    // Remove d20 to empty pool
    await tester.tap(find.byTooltip('Remove d20 from pool'));
    await tester.pumpAndSettle();

    // Tap Save Current preset button
    await tester.ensureVisible(find.text('Save Current'));
    await tester.tap(find.text('Save Current'));
    await tester.pumpAndSettle();

    // SnackBar warning is displayed and SavePresetDialog is not opened
    expect(find.text('Cannot save preset with an empty dice pool.'),
        findsOneWidget);
    expect(find.text('Save Custom Preset'), findsNothing);
  });
}
