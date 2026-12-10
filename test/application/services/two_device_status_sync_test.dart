import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_session_state.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/campaign_profile_service.dart';
import '../../test_doubles/fake_blob_store.dart';
import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

class _InMemoryCampaignRepo implements ICampaignRepository {
  final Map<String, CampaignProfile> profiles = {};
  CampaignProfile? _activeProfile;
  final _activeController = StreamController<CampaignProfile?>.broadcast();
  final _allController = StreamController<List<CampaignProfile>>.broadcast();

  @override
  CampaignProfile? get activeProfile => _activeProfile;

  @override
  String? get activeProfileId => _activeProfile?.id;

  @override
  List<CampaignProfile> get allProfiles => profiles.values.toList();

  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => allProfiles;

  @override
  Future<CampaignProfile?> getProfile(String id) async => profiles[id];

  @override
  Future<CampaignProfile?> getActiveProfile() async => _activeProfile;

  @override
  Future<void> putProfile(CampaignProfile profile) async {
    profiles[profile.id] = profile;
    if (_activeProfile?.id == profile.id || _activeProfile == null) {
      _activeProfile = profile;
      _activeController.add(profile);
    }
    _allController.add(allProfiles);
  }

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) async {
    final current = profiles[id];
    if (current == null) throw StateError('Profile not found: $id');
    final updated = transform(current);
    await putProfile(updated);
    return updated;
  }

  @override
  Future<void> deleteProfile(String id) async {
    profiles.remove(id);
    if (_activeProfile?.id == id) {
      _activeProfile = null;
      _activeController.add(null);
    }
    _allController.add(allProfiles);
  }

  @override
  Future<void> setActiveProfileId(String id) async {
    _activeProfile = profiles[id];
    _activeController.add(_activeProfile);
  }

  @override
  Stream<CampaignProfile?> watchActiveProfile() => _activeController.stream;

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => _allController.stream;

  Future<void> dispose() async {
    await _activeController.close();
    await _allController.close();
  }
}

Character _makeHero(String name, {int? currentHp}) {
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
  return currentHp == null
      ? c
      : c.copyWith(resources: c.resources.copyWith(currentHp: currentHp));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Fix 5.1: two-device character status syncs link, update, and removal without Firestore',
      () async {
    SharedPreferences.setMockInitialValues({});
    final harness = HiveTestHarness();
    await harness.setUpInMemory();
    final recon = RoomStateReconciliationService();

    final replicaA = ReplicaId('device_a_dm');
    final clockA = StatefulHlcClock(replicaId: replicaA);
    final repoA = _InMemoryCampaignRepo();
    final regA = CampaignRegistryService.newInstance();
    final profSvcA = CampaignProfileService.newInstance(
      repository: repoA,
      replicaId: replicaA,
      clock: clockA,
      registryService: regA,
      blobStoreProvider: () => FakeBlobStore(),
    );

    final replicaB = ReplicaId('device_b_player');
    final clockB = StatefulHlcClock(replicaId: replicaB);
    final repoB = _InMemoryCampaignRepo();
    final regB = CampaignRegistryService.newInstance();
    final profSvcB = CampaignProfileService.newInstance(
      repository: repoB,
      replicaId: replicaB,
      clock: clockB,
      registryService: regB,
      blobStoreProvider: () => FakeBlobStore(),
    );

    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
    configureTestServices(
      repository: repoA,
      replicaId: replicaA,
      clock: clockA,
    );

    final partyA = PartyRoomService(
      nowMsProvider: () => DateTime.utc(2026, 12, 10).millisecondsSinceEpoch, replicaId: replicaA,
      clock: clockA,
      registry: regA,
      campaignProfileService: profSvcA,
      diceRoomService: createBoundTestDiceRoomService(),
    );
    final partyB = PartyRoomService(
      nowMsProvider: () => DateTime.utc(2026, 12, 10).millisecondsSinceEpoch, replicaId: replicaB,
      clock: clockB,
      registry: regB,
      campaignProfileService: profSvcB,
      diceRoomService: createBoundTestDiceRoomService(),
    );

    addTearDown(() async {
      await repoA.dispose();
      await repoB.dispose();
      resetTestServices();
      sl.reset();
      await harness.tearDown();
    });

    Future<void> syncBtoA(String profileId) async {
      final fromB = await repoB.getProfile(profileId);
      final toA = await repoA.getProfile(profileId);
      expect(fromB, isNotNull);
      expect(toA, isNotNull);
      final res = recon.reconcileProfileSafely(local: toA!, remote: fromB!);
      expect(res.fieldFaults, isEmpty);
      await repoA.putProfile(res.profile);
    }

    const roomCode = 'TWO51';
    await partyA.createCampaign(
      customRoomCode: roomCode,
      campaignName: 'Two Device Status Room',
      playerName: 'DM',
    );
    final profileA = await partyA.profileForRoom(roomCode, allowCreate: false);
    final profileId = profileA.id;

    // Seed B with the same initial profile and lobby (peer-to-peer join baseline, no Firebase)
    await repoB.putProfile(profileA);
    await repoB.setActiveProfileId(profileId);
    final lobbyA = await partyA.getLobby(roomCode);
    partyB.cacheLobbyForTesting(lobbyA);

    final emittedA = <PartySessionState>[];
    final subA = partyA.streamSession(roomCode).listen((s) {
      if (s != null) emittedA.add(s);
    });
    addTearDown(subA.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // 1. Device B links character and updates HP + condition
    final heroB = _makeHero('Thalia Stormwind', currentHp: 7);
    final slugB = heroB.id.slug;
    await partyB.linkCharacterToCampaign(
      roomCode: roomCode,
      character: heroB,
      isNewImport: true,
    );
    final damagedHeroB = heroB.copyWith(
      resources: heroB.resources.copyWith(currentHp: 4),
      conditions: const [CharacterCondition(conditionName: 'Blinded')],
    );
    await partyB.updateCharacterTelemetry(
      roomCode: roomCode,
      character: damagedHeroB,
    );

    // 2. Sync B -> A (no Firestore)
    await syncBtoA(profileId);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(emittedA, isNotEmpty);
    final afterUpdateA = emittedA.last;
    expect(afterUpdateA.characterRoster, contains('Thalia Stormwind'));
    expect(afterUpdateA.partyTelemetry[slugB]?.currentHp, equals(4));
    expect(afterUpdateA.partyTelemetry[slugB]?.conditions, equals(['Blinded']));
    expect(afterUpdateA.partyTelemetry['Thalia Stormwind']?.currentHp, equals(4));
    expect(
      afterUpdateA.partyTelemetry['Thalia Stormwind']?.conditions,
      equals(['Blinded']),
    );

    // 3. Device B removes character from roster and syncs B -> A
    await partyB.removeCharacterFromRoster(
      roomCode: roomCode,
      characterName: 'Thalia Stormwind',
      playerName: 'Player B',
    );
    await syncBtoA(profileId);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final afterRemoveA = emittedA.last;
    expect(afterRemoveA.partyTelemetry.containsKey(slugB), isFalse);
    expect(afterRemoveA.partyTelemetry.containsKey('Thalia Stormwind'), isFalse);
  });
}
