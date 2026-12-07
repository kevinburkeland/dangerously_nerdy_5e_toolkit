import 'dart:async';

import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/campaign_membership.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/character_sheet_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

class _CountingCampaignRepository implements ICampaignRepository {
  final LocalCampaignRepository inner;
  int updateProfileCalls = 0;

  _CountingCampaignRepository(this.inner);

  @override
  String? get activeProfileId => inner.activeProfileId;

  @override
  CampaignProfile? get activeProfile => inner.activeProfile;

  @override
  List<CampaignProfile> get allProfiles => inner.allProfiles;

  @override
  Future<List<CampaignProfile>> loadAllProfiles() => inner.loadAllProfiles();

  @override
  Future<CampaignProfile?> getProfile(String id) => inner.getProfile(id);

  @override
  Future<CampaignProfile?> getActiveProfile() => inner.getActiveProfile();

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) {
    updateProfileCalls++;
    return inner.updateProfile(id, transform);
  }

  @override
  Future<void> putProfile(CampaignProfile profile) => inner.putProfile(profile);

  @override
  Future<void> deleteProfile(String id) => inner.deleteProfile(id);

  @override
  Future<void> setActiveProfileId(String id) => inner.setActiveProfileId(id);

  @override
  Stream<CampaignProfile?> watchActiveProfile() => inner.watchActiveProfile();

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => inner.watchAllProfiles();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late LocalCampaignRepository localRepo;
  late _CountingCampaignRepository countingRepo;
  late LocalCharacterRepository charRepo;
  late ReplicaId replica;
  late StatefulHlcClock clock;
  late PartyRoomService partyService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    replica = ReplicaId('step4_events_sync_replica');
    clock = StatefulHlcClock(replicaId: replica);
    charRepo = LocalCharacterRepository();
    localRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: charRepo,
    );
    countingRepo = _CountingCampaignRepository(localRepo);
    sl.registerSingleton<ICampaignRepository>(countingRepo);
    sl.registerSingleton<ICharacterRepository<Character>>(charRepo);
    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
    configureTestServices(
      repository: countingRepo,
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
    localRepo.dispose();
    PartyRoomService.resetCustomInstanceForTesting();
    resetTestServices();
    sl.reset();
    await harness.tearDown();
  });

  group('Fix 4.1: Party actions log events in synced CampaignProfile.changeLog', () {
    test('depositCoins writes coinDeposit event into profile changeLog in one updateProfile call', () async {
      const roomCode = 'EV41A';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Event Sync A',
        playerName: 'DM',
      );
      final beforeCalls = countingRepo.updateProfileCalls;

      await partyService.depositCoins(
        roomCode: roomCode,
        playerName: 'Lyra Vale',
        gp: 40,
      );

      final deltaCalls = countingRepo.updateProfileCalls - beforeCalls;
      expect(deltaCalls, equals(1), reason: 'depositCoins and its coinDeposit event must share one updateProfile call');

      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      expect(
        profile.changeLog.any((e) => e.type == 'coinDeposit' && e.details.contains('40 GP')),
        isTrue,
        reason: 'profile.changeLog must contain the coinDeposit event',
      );
    });

    test('logging 205 events keeps the newest 200 in profile.changeLog', () async {
      const roomCode = 'EV41B';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Event Cap Campaign',
        playerName: 'DM',
      );

      for (var i = 1; i <= 205; i++) {
        await partyService.logEvent(
          roomCode: roomCode,
          type: 'info',
          playerName: 'Lyra',
          details: 'Event #$i',
        );
      }

      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      expect(profile.changeLog.length, equals(CampaignProfile.maxChangeLogEvents));
      expect(profile.changeLog.last.details, equals('Event #205'));
    });
  });

  group('Fix 4.2: streamEvents reads synced campaign and updates on active profile changes', () {
    test('remote event merged into active profile makes streamEvents emit it; other room does not emit', () async {
      const roomA = 'EV42A';
      const roomB = 'EV42B';
      await partyService.createCampaign(
        customRoomCode: roomA,
        campaignName: 'Room A',
        playerName: 'DM',
      );
      final profileA = await partyService.profileForRoom(roomA, allowCreate: false);
      await countingRepo.setActiveProfileId(profileA.id);

      final emissions = <List<PartyEvent>>[];
      final sub = partyService.streamEvents(roomA).listen(emissions.add);
      addTearDown(sub.cancel);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final countAfterInitial = emissions.length;

      // Simulate remote profile update for Room A containing a new event
      final remoteEvent = PartyEvent(
        id: 'evt_remote_42',
        roomCode: roomA,
        type: 'coinDeposit',
        playerName: 'Bren',
        details: 'Bren deposited +15 GP',
        timestamp: DateTime.now().toUtc().add(const Duration(seconds: 5)),
      );
      await countingRepo.updateProfile(
        profileA.id,
        (current) => current.withEvent(remoteEvent),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(emissions.length, greaterThan(countAfterInitial));
      expect(
        emissions.last.any((e) => e.id == 'evt_remote_42'),
        isTrue,
        reason: 'streamEvents must emit remote event from synced profile',
      );

      // Now switch active profile to a different room and update it: roomA stream must NOT emit
      final profileB = CampaignProfile.initial(
        id: 'camp_other_room',
        name: 'Room B',
        nodeId: replica.value,
      ).copyWith(
        roomState: RoomNodeState(
          roomId: 'room_$roomB',
          roomCode: roomB,
          titleRegister: CrdtLwwRegister<String>(
            value: 'Room B',
            timestamp: clock.nextTimestamp(),
          ),
          descriptionRegister: const CrdtLwwRegister<String>(
            value: '',
            timestamp: HybridLogicalClock.genesis,
          ),
        ),
      );
      await countingRepo.putProfile(profileB);
      await countingRepo.setActiveProfileId(profileB.id);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final countBeforeOtherRoom = emissions.length;
      await countingRepo.updateProfile(
        profileB.id,
        (current) => current.withEvent(
          PartyEvent(
            id: 'evt_other_room',
            roomCode: roomB,
            type: 'info',
            playerName: 'Other',
            details: 'Other room event',
            timestamp: DateTime.now().toUtc().add(const Duration(seconds: 10)),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        emissions.length,
        equals(countBeforeOtherRoom),
        reason: 'Profile changes for another room must not emit for roomA',
      );
    });
  });

  group('Fix 4.3: character sheet change logged once per campaign', () {
    test('adding a feat to a linked character logs exactly one featAdded event in the room profile', () async {
      const roomCode = 'EV43A';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Sheet Sync Campaign',
        playerName: 'DM',
      );

      final draft = CharacterDraft()
        ..characterName = 'Lyra Vale'
        ..rulesEdition = DmRulesEdition.v2024
        ..speciesRef = const EntityReference.empty(
          refType: EntityType.species,
          slug: 'elf',
          displayName: 'Elf',
        )
        ..backgroundRef = const EntityReference.empty(
          refType: EntityType.background,
          slug: 'sage',
          displayName: 'Sage',
        )
        ..startingClassRef = const EntityReference.empty(
          refType: EntityType.classDefinition,
          slug: 'wizard',
          displayName: 'Wizard',
        )
        ..startingClassHitDie = 'd6'
        ..baseScores = const AbilityScores(
          strength: 8,
          dexterity: 14,
          constitution: 12,
          intelligence: 16,
          wisdom: 12,
          charisma: 10,
        );
      final character = buildCharacterFromDraft(draft);
      await charRepo.saveCharacter(character);

      await partyService.linkCharacterToCampaign(
        roomCode: roomCode,
        character: character,
      );
      await CampaignRegistryService().saveMembership(
        CampaignMembership(
          roomCode: roomCode,
          campaignName: 'Sheet Sync Campaign',
          role: CampaignRole.player,
          characterId: character.id.slug,
          lastPlayed: DateTime.utc(2026, 12, 7),
        ),
      );

      final controller = CharacterSheetController(
        character: character,
        replicaId: replica,
        persistenceService: charRepo,
      );
      addTearDown(controller.dispose);

      await controller.addFeat(
        const EntityReference.empty(
          refType: EntityType.feat,
          slug: 'alert',
          displayName: 'Alert',
        ),
      );

      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      final featEvents = profile.changeLog.where((e) => e.type == 'featAdded').toList();
      expect(
        featEvents,
        hasLength(1),
        reason: 'Adding a feat to a linked character must log exactly one featAdded event per campaign',
      );
      expect(featEvents.first.roomCode, equals(roomCode));
    });
  });
}
