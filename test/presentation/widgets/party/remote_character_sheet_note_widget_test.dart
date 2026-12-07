import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_session_state.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_telemetry_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/character_persistence_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/theme/app_theme.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party/campaign_dialogs/manage_party_roster_dialog.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/widgets/party_room/party_active_character_banner.dart';
import '../../../test_doubles/fake_room_document_port.dart';
import '../../../test_doubles/hive_test_harness.dart';
import '../../../test_doubles/service_test_configurator.dart';

const String _expectedNote =
    "This character's full sheet is on the player's device. You can see their status here.";

class _RouteCountingObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) {
      pushCount++;
    }
    super.didPush(route, previousRoute);
  }
}

Character _makeLocalCharacter(String name) {
  final draft = CharacterDraft()
    ..characterName = name
    ..rulesEdition = DmRulesEdition.v2024
    ..speciesRef = const EntityReference.empty(
      refType: EntityType.species,
      slug: 'human',
      displayName: 'Human',
    )
    ..backgroundRef = const EntityReference.empty(
      refType: EntityType.background,
      slug: 'soldier',
      displayName: 'Soldier',
    )
    ..startingClassRef = const EntityReference.empty(
      refType: EntityType.classDefinition,
      slug: 'fighter',
      displayName: 'Fighter',
    )
    ..startingClassHitDie = 'd10'
    ..baseScores = const AbilityScores(
      strength: 16,
      dexterity: 12,
      constitution: 14,
      intelligence: 10,
      wisdom: 10,
      charisma: 10,
    );
  return buildCharacterFromDraft(draft);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late ReplicaId replica;
  late StatefulHlcClock clock;
  late LocalCampaignRepository campRepo;
  late PartyRoomService partyService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    replica = ReplicaId('fix46_widget_replica');
    clock = StatefulHlcClock(replicaId: replica);
    campRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: LocalCharacterRepository(),
    );
    sl.registerSingleton<ICampaignRepository>(campRepo);
    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
    sl.registerSingleton<ReplicaId>(replica);
    sl.registerSingleton<StatefulHlcClock>(clock);
    configureTestServices(
      repository: campRepo,
      replicaId: replica,
      clock: clock,
    );
    partyService = PartyRoomService.newInstance(
      replicaId: replica,
      clock: clock,
      diceRoomService: createBoundTestDiceRoomService(),
    );
    PartyRoomService.setCustomInstanceForTesting(partyService);
  });

  tearDown(() async {
    campRepo.dispose();
    PartyRoomService.resetCustomInstanceForTesting();
    resetTestServices();
    sl.reset();
    await harness.tearDown();
  });

  testWidgets(
      'Fix 4.6 banner: remote character not stored locally shows note SnackBar and pushes no route',
      (tester) async {
    final observer = _RouteCountingObserver();
    final now = DateTime.utc(2026, 12, 6);
    final remoteTelemetry = CharacterTelemetryDto(
      id: 'remote-hero',
      name: 'Remote Hero',
      speciesSlug: 'elf',
      classPointers: const [
        ClassLevelPointerDto(classSlug: 'wizard', level: 3),
      ],
      currentHp: 18,
      maxHp: 20,
      armorClass: 13,
      level: 3,
    );
    final session = PartySessionState(
      roomCode: 'RM46',
      campaignName: 'Test Room',
      hostKeyHash: '',
      characterRoster: const ['Remote Hero'],
      partyTelemetry: {
        'remote-hero': remoteTelemetry,
        'Remote Hero': remoteTelemetry,
      },
      lastUpdated: now,
      expiresAt: now.add(const Duration(days: 30)),
    );

    final theme = AppTheme.darkTheme;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        navigatorObservers: [observer],
        home: Scaffold(
          body: PartyActiveCharacterBanner(
            session: session,
            tabletop: theme.extension<TabletopColors>()!,
            isDark: true,
            roomCode: 'RM46',
            playerName: 'Remote Hero',
            isDmOrCoDm: true,
            currentMembership: CampaignMembership(
              roomCode: 'RM46',
              campaignName: 'Test Room',
              role: CampaignRole.host,
              characterId: 'remote-hero',
              lastPlayed: now,
            ),
            partyService: partyService,
            diceService: createBoundTestDiceRoomService(),
            onPlayerNameChanged: (_) {},
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sheetButton = find.text('Sheet');
    expect(sheetButton, findsOneWidget);
    await tester.tap(sheetButton);
    await tester.pumpAndSettle();

    expect(find.text(_expectedNote), findsOneWidget);
    expect(observer.pushCount, equals(0));
  });

  testWidgets(
      'Fix 4.6 banner control: local character opens its sheet',
      (tester) async {
    final localChar = _makeLocalCharacter('Local Hero');
    await CharacterPersistenceService().saveCharacter(localChar);

    final observer = _RouteCountingObserver();
    final now = DateTime.utc(2026, 12, 6);
    final telemetry = localChar.toTelemetryDto();
    final session = PartySessionState(
      roomCode: 'RM46C',
      campaignName: 'Test Room',
      hostKeyHash: '',
      characterRoster: const ['Local Hero'],
      partyTelemetry: {
        localChar.id.slug: telemetry,
        'Local Hero': telemetry,
      },
      lastUpdated: now,
      expiresAt: now.add(const Duration(days: 30)),
    );

    final theme = AppTheme.darkTheme;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        navigatorObservers: [observer],
        home: Scaffold(
          body: PartyActiveCharacterBanner(
            session: session,
            tabletop: theme.extension<TabletopColors>()!,
            isDark: true,
            roomCode: 'RM46C',
            playerName: 'Local Hero',
            isDmOrCoDm: true,
            currentMembership: CampaignMembership(
              roomCode: 'RM46C',
              campaignName: 'Test Room',
              role: CampaignRole.host,
              characterId: localChar.id.slug,
              lastPlayed: now,
            ),
            partyService: partyService,
            diceService: createBoundTestDiceRoomService(),
            onPlayerNameChanged: (_) {},
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sheetButton = find.text('Sheet');
    expect(sheetButton, findsOneWidget);
    await tester.tap(sheetButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(_expectedNote), findsNothing);
    expect(observer.pushCount, greaterThanOrEqualTo(1));
  });

  testWidgets(
      'Fix 4.6 roster dialog: remote character not stored locally shows note SnackBar and pushes no route',
      (tester) async {
    final observer = _RouteCountingObserver();
    final theme = AppTheme.darkTheme;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        navigatorObservers: [observer],
        home: const Scaffold(
          body: ManagePartyRosterDialog(
            roomCode: 'RM46R',
            currentName: 'DM',
            initialRoster: ['Remote Hero'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sheetButton = find.byTooltip('View Character Sheet');
    expect(sheetButton, findsOneWidget);
    await tester.tap(sheetButton);
    await tester.pumpAndSettle();

    expect(find.text(_expectedNote), findsOneWidget);
    expect(observer.pushCount, equals(0));
  });

  testWidgets(
      'Fix 4.6 roster dialog control: local character opens its sheet',
      (tester) async {
    final localChar = _makeLocalCharacter('Local Hero');
    await CharacterPersistenceService().saveCharacter(localChar);

    final observer = _RouteCountingObserver();
    final theme = AppTheme.darkTheme;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        navigatorObservers: [observer],
        home: const Scaffold(
          body: ManagePartyRosterDialog(
            roomCode: 'RM46RC',
            currentName: 'DM',
            initialRoster: ['Local Hero'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sheetButton = find.byTooltip('View Character Sheet');
    expect(sheetButton, findsOneWidget);
    await tester.tap(sheetButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(_expectedNote), findsNothing);
    expect(observer.pushCount, greaterThanOrEqualTo(1));
  });
}
