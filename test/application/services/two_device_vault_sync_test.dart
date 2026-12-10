import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Fix 6.1: two-device vault and history sync add, claim, and archive without Firestore',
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

      Future<void> syncFromTo(
        _InMemoryCampaignRepo source,
        _InMemoryCampaignRepo target,
        String profileId,
      ) async {
        final remote = await source.getProfile(profileId);
        final local = await target.getProfile(profileId);
        expect(remote, isNotNull);
        expect(local, isNotNull);
        final res = recon.reconcileProfileSafely(local: local!, remote: remote!);
        expect(res.fieldFaults, isEmpty);
        await target.putProfile(res.profile);
      }

      const roomCode = 'VLT61';
      await partyA.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Two Device Vault Room',
        playerName: 'DM',
      );
      final profileA = await partyA.profileForRoom(roomCode, allowCreate: false);
      final profileId = profileA.id;
      await repoA.setActiveProfileId(profileId);

      // Seed B with the initial profile and lobby (peer-to-peer join baseline, no Firebase)
      await repoB.putProfile(profileA);
      await repoB.setActiveProfileId(profileId);
      final lobbyA = await partyA.getLobby(roomCode);
      partyB.cacheLobbyForTesting(lobbyA);

      final lootA = <List<PartyLootItem>>[];
      final trashA = <List<PartyLootItem>>[];
      final eventsA = <List<PartyEvent>>[];
      final lootB = <List<PartyLootItem>>[];
      final eventsB = <List<PartyEvent>>[];

      final subLootA = partyA.streamLoot(roomCode).listen(lootA.add);
      final subTrashA =
          partyA.streamLoot(roomCode, includeArchived: true).listen(trashA.add);
      final subEventsA = partyA.streamEvents(roomCode).listen(eventsA.add);
      final subLootB = partyB.streamLoot(roomCode).listen(lootB.add);
      final subEventsB = partyB.streamEvents(roomCode).listen(eventsB.add);
      addTearDown(() async {
        await subLootA.cancel();
        await subTrashA.cancel();
        await subEventsA.cancel();
        await subLootB.cancel();
        await subEventsB.cancel();
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // 1. Device B adds an item; sync B -> A
      final item = PartyLootItem(
        id: 'loot_two_dev_1',
        name: 'Silver Ring',
        category: 'gem',
        count: 1,
        gpValue: 25.0,
        description: 'A finely wrought silver ring.',
        createdAt: DateTime.utc(2026, 12, 7, 12, 0),
        expiresAt: DateTime.utc(2027, 12, 7, 12, 0),
      );
      await partyB.addLootItem(
        roomCode: roomCode,
        playerName: 'Player B',
        item: item,
      );
      await syncFromTo(repoB, repoA, profileId);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(lootA, isNotEmpty);
      expect(lootA.last.any((i) => i.id == 'loot_two_dev_1' && i.name == 'Silver Ring'), isTrue);
      expect(eventsA, isNotEmpty);
      expect(
        eventsA.last.any((e) => e.type == 'itemAdd' && e.playerName == 'Player B'),
        isTrue,
      );

      // 2. Device A claims it; sync A -> B
      await partyA.claimLootItem(
        roomCode: roomCode,
        lootId: 'loot_two_dev_1',
        playerName: 'Lyra Vale',
      );
      await syncFromTo(repoA, repoB, profileId);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(lootB, isNotEmpty);
      final claimedOnB = lootB.last.firstWhere((i) => i.id == 'loot_two_dev_1');
      expect(claimedOnB.claimedByPlayer, equals('Lyra Vale'));
      expect(eventsB, isNotEmpty);
      expect(
        eventsB.last.any((e) => e.type == 'itemClaim' && e.playerName == 'Lyra Vale'),
        isTrue,
      );

      // 3. Device B archives it; sync B -> A; A's trash shows it
      await partyB.archiveLootItem(
        roomCode: roomCode,
        lootId: 'loot_two_dev_1',
        playerName: 'Player B',
      );
      await syncFromTo(repoB, repoA, profileId);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(lootA.last.any((i) => i.id == 'loot_two_dev_1'), isFalse);
      final archivedOnA = trashA.last.firstWhere((i) => i.id == 'loot_two_dev_1');
      expect(archivedOnA.isArchived, isTrue);
      expect(archivedOnA.archivedBy, equals('Player B'));
      expect(
        eventsA.last.any((e) => e.type == 'itemArchive' && e.playerName == 'Player B'),
        isTrue,
      );
    },
  );
}
