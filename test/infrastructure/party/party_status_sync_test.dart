import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/ports/log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_room_lobby.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_session_state.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_telemetry_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

class _CountingCampaignRepository implements ICampaignRepository {
  final LocalCampaignRepository inner;
  int updateProfileCalls = 0;
  int putProfileCalls = 0;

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
  Future<void> putProfile(CampaignProfile profile) {
    putProfileCalls++;
    return inner.putProfile(profile);
  }

  @override
  Future<void> deleteProfile(String id) => inner.deleteProfile(id);

  @override
  Future<void> setActiveProfileId(String id) => inner.setActiveProfileId(id);

  @override
  Stream<CampaignProfile?> watchActiveProfile() => inner.watchActiveProfile();

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() =>
      inner.watchAllProfiles();
}

class _CapturingLogSink implements LogSink {
  final List<String> nonFatalReasons = [];

  @override
  void info(String sanitizedMessage) {}

  @override
  void warning(String sanitizedMessage, [Object? error]) {}

  @override
  void nonFatal(
    Object? exception,
    StackTrace? stackTrace, {
    required String sanitizedReason,
  }) {
    nonFatalReasons.add(sanitizedReason);
  }

  @override
  void fatal(
    Object? exception,
    StackTrace stackTrace, {
    required String sanitizedReason,
  }) {}
}

Character _makeTestCharacter({String name = 'Lyra Vale', int? currentHp}) {
  final draft = CharacterDraft()
    ..characterName = name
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
  final c = buildCharacterFromDraft(draft);
  if (currentHp != null) {
    return c.copyWith(resources: c.resources.copyWith(currentHp: currentHp));
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late ReplicaId replica;
  late StatefulHlcClock clock;
  late LocalCampaignRepository rawRepo;
  late _CountingCampaignRepository countingRepo;
  late PartyRoomService partyService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    replica = ReplicaId('party_status_sync_replica');
    clock = StatefulHlcClock(replicaId: replica);
    rawRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: LocalCharacterRepository(),
    );
    countingRepo = _CountingCampaignRepository(rawRepo);
    sl.registerSingleton<ICampaignRepository>(countingRepo);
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
    rawRepo.dispose();
    PartyRoomService.resetCustomInstanceForTesting();
    resetTestServices();
    sl.reset();
    await harness.tearDown();
  });

  test('Fix 4.2: updateCharacterTelemetry writes encoded status into CampaignProfile.partyStatus', () async {
    const roomCode = 'STAT42A';
    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Status 4.2A',
      playerName: 'DM',
    );
    final character = _makeTestCharacter(currentHp: 6);
    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      isNewImport: true,
    );

    final updated = character.copyWith(
      resources: character.resources.copyWith(currentHp: 3),
    );
    await partyService.updateCharacterTelemetry(
      roomCode: roomCode,
      character: updated,
    );

    final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
    expect(
      profile.partyStatusOf(updated.id.slug),
      equals(encodeCharacterStatus(updated.toTelemetryDto())),
    );
  });

  test('Fix 4.2: calling updateCharacterTelemetry again with unchanged character writes nothing', () async {
    const roomCode = 'STAT42B';
    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Status 4.2B',
      playerName: 'DM',
    );
    final character = _makeTestCharacter(currentHp: 6);
    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      isNewImport: true,
    );
    await partyService.updateCharacterTelemetry(
      roomCode: roomCode,
      character: character,
    );

    final beforeProfile =
        await partyService.profileForRoom(roomCode, allowCreate: false);
    final beforeHlc = beforeProfile.partyStatus.items[character.id.slug]?.timestamp;
    expect(beforeHlc, isNotNull);

    final updatesBefore = countingRepo.updateProfileCalls;
    final putsBefore = countingRepo.putProfileCalls;
    await partyService.updateCharacterTelemetry(
      roomCode: roomCode,
      character: character,
    );

    final afterProfile =
        await partyService.profileForRoom(roomCode, allowCreate: false);
    expect(afterProfile.partyStatus, equals(beforeProfile.partyStatus));
    expect(
      afterProfile.partyStatus.items[character.id.slug]?.timestamp,
      equals(beforeHlc),
    );
    expect(countingRepo.updateProfileCalls, equals(updatesBefore));
    expect(countingRepo.putProfileCalls, equals(putsBefore));
  });

  test('Fix 4.2: linkCharacterToCampaign writes roster, purse seed, and status in one updateProfile transform', () async {
    const roomCode = 'STAT42C';
    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Status 4.2C',
      playerName: 'DM',
    );
    final character = _makeTestCharacter(currentHp: 7);
    final updatesBefore = countingRepo.updateProfileCalls;

    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      isNewImport: true,
    );

    expect(countingRepo.updateProfileCalls - updatesBefore, equals(1));
    final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
    expect(profile.partyRoster.activeValues, contains(character.id.slug));
    expect(profile.memberPurses.containsKey(character.id.slug), isTrue);
    expect(
      profile.partyStatusOf(character.id.slug),
      equals(encodeCharacterStatus(character.toTelemetryDto())),
    );
  });

  test('Fix 4.3: remote profile change with new status emits updated PartySessionState on streamSession', () async {
    const roomCode = 'STAT43A';
    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Status 4.3A',
      playerName: 'DM',
    );
    final character = _makeTestCharacter(currentHp: 8);
    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      isNewImport: true,
    );

    final emitted = <PartySessionState>[];
    final sub = partyService.streamSession(roomCode).listen((s) {
      if (s != null) emitted.add(s);
    });
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final countBefore = emitted.length;

    final remoteUpdatedChar = character.copyWith(
      resources: character.resources.copyWith(currentHp: 2),
    );
    final remoteClock = StatefulHlcClock(replicaId: ReplicaId('remote_peer'));
    final currentProfile =
        await partyService.profileForRoom(roomCode, allowCreate: false);
    final merged = currentProfile.withPartyStatus(
      remoteUpdatedChar.id.slug,
      encodeCharacterStatus(remoteUpdatedChar.toTelemetryDto()),
      remoteClock.nextTimestamp(),
    );
    await countingRepo.putProfile(merged);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(emitted.length, greaterThan(countBefore));
    expect(emitted.last.partyTelemetry[character.id.slug]?.currentHp, equals(2));
    expect(emitted.last.partyTelemetry[character.name]?.currentHp, equals(2));
  });

  test('Fix 4.3: refused status is omitted from partyTelemetry and logged once across three rebuilds', () async {
    const roomCode = 'STAT43B';
    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Status 4.3B',
      playerName: 'DM',
    );
    final character = _makeTestCharacter(currentHp: 8);
    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      isNewImport: true,
    );

    final prevSink = LoggingService.installedSink;
    final sink = _CapturingLogSink();
    LoggingService.installSink(sink);
    addTearDown(() => LoggingService.installSink(prevSink));

    // Inject an invalid status JSON (hp = 1000 exceeds maxHp 999)
    final invalidJson = encodeCharacterStatus(character.toTelemetryDto())
        .replaceFirst('"hp":8', '"hp":1000');
    final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
    final badProfile = profile.withPartyStatus(
      character.id.slug,
      invalidJson,
      clock.nextTimestamp(),
    );
    // Trigger 3 rebuilds via profile updates while streamSession is subscribed
    final emitted = <PartySessionState>[];
    final sub = partyService.streamSession(roomCode).listen((s) {
      if (s != null) emitted.add(s);
    });
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    await countingRepo.putProfile(badProfile);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await countingRepo.putProfile(badProfile);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await countingRepo.putProfile(badProfile);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(emitted, isNotEmpty);
    expect(emitted.last.partyTelemetry.containsKey(character.id.slug), isFalse);
    final statusLogs =
        sink.nonFatalReasons.where((r) => r.contains('partyStatus')).toList();
    expect(statusLogs.length, equals(1));
  });

  test('Fix 4.3: status change for another room profile does not emit for this room', () async {
    const roomA = 'STAT43X';
    const roomB = 'STAT43Y';
    await partyService.createCampaign(
      customRoomCode: roomA,
      campaignName: 'Room A',
      playerName: 'DM',
    );
    await partyService.createCampaign(
      customRoomCode: roomB,
      campaignName: 'Room B',
      playerName: 'DM',
    );

    final emittedA = <PartySessionState>[];
    final sub = partyService.streamSession(roomA).listen((s) {
      if (s != null) emittedA.add(s);
    });
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final countBefore = emittedA.length;

    final charB = _makeTestCharacter(name: 'Other Hero', currentHp: 5);
    await partyService.linkCharacterToCampaign(
      roomCode: roomB,
      character: charB,
      isNewImport: true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(emittedA.length, equals(countBefore));
  });

  test('Fix 4.4: removing a character from the roster removes its partyStatus and survives merge with older copy', () async {
    const roomCode = 'STAT44';
    await partyService.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Status 4.4',
      playerName: 'DM',
    );
    final character = _makeTestCharacter(currentHp: 8);
    await partyService.linkCharacterToCampaign(
      roomCode: roomCode,
      character: character,
      isNewImport: true,
    );
    await partyService.updateCharacterTelemetry(
      roomCode: roomCode,
      character: character,
    );
    final beforeRemove =
        await partyService.profileForRoom(roomCode, allowCreate: false);
    expect(beforeRemove.partyStatusOf(character.id.slug), isNotNull);

    await partyService.removeCharacterFromRoster(
      roomCode: roomCode,
      characterName: character.name,
      playerName: 'DM',
    );

    final afterRemove =
        await partyService.profileForRoom(roomCode, allowCreate: false);
    expect(afterRemove.partyStatusOf(character.id.slug), isNull);

    final merged = CampaignProfile.join(afterRemove, beforeRemove);
    expect(merged.partyStatusOf(character.id.slug), isNull);
  });

  test('Fix 4.5: PartyRoomLobby.fromMap ignores legacy partyTelemetry and sharedCharacters and toMap omits both', () {
    final legacyDoc = <String, dynamic>{
      'roomCode': 'OLD123',
      'code': 'OLD123',
      'campaignName': 'Old Hosted Room',
      'hostKeyHash': 'abc123',
      'activePlayers': ['DM', 'Lyra'],
      'partyTelemetry': {
        'lyra': {
          'id': 'lyra',
          'n': 'Lyra',
          'name': 'Lyra',
          'sp': 'elf',
          'cl': [
            {'c': 'wizard', 'l': 3}
          ],
          'hp': 18,
          'mhp': 20,
          'thp': 0,
          'ac': 13,
          'lvl': 3,
          'pp': 12,
          'exh': 0,
          'dss': 0,
          'dsf': 0,
          're': 'v2024',
          'ts': 1700000000000,
        },
      },
      'sharedCharacters': {
        'lyra': {'name': 'Lyra'},
      },
      'version': 2,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'lastUpdated': '2026-01-01T00:00:00.000Z',
      'expiresAt': '2026-02-01T00:00:00.000Z',
    };

    final lobby = PartyRoomLobby.fromMap(legacyDoc);
    expect(lobby.roomCode, equals('OLD123'));
    final serialized = lobby.toMap();
    expect(serialized.containsKey('partyTelemetry'), isFalse);
    expect(serialized.containsKey('sharedCharacters'), isFalse);
  });
}
