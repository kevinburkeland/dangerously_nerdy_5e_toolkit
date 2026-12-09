import 'dart:async';

import 'package:dangerously_nerdy_5e_toolkit/application/ports/log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/legacy_vault_import.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/party_loot_writer.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart'
    show DmRulesEdition;
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/character_draft.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/character_creation_request_mapper.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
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

PartyLootItem _makeItem(
  String id, {
  String name = 'Silver Ring',
  String category = 'gem',
  bool requiresAttunement = false,
  bool isArchived = false,
  String? archivedBy,
  DateTime? archivedAt,
  String? claimedByPlayer,
  DateTime? createdAt,
}) {
  final created = createdAt ?? DateTime.utc(2026, 12, 7, 12, 0);
  return PartyLootItem(
    id: id,
    name: name,
    category: category,
    count: 1,
    gpValue: 50,
    requiresAttunement: requiresAttunement,
    isArchived: isArchived,
    archivedBy: archivedBy,
    archivedAt: archivedAt,
    claimedByPlayer: claimedByPlayer,
    createdAt: created,
    expiresAt: created.add(const Duration(days: 30)),
  );
}

Character _makeCharacter(String name) {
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
  return buildCharacterFromDraft(draft);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HiveTestHarness harness;
  late LocalCampaignRepository localRepo;
  late _CountingCampaignRepository countingRepo;
  late LocalCharacterRepository charRepo;
  late RecordingRoomDocumentPort docPort;
  late ReplicaId replica;
  late StatefulHlcClock clock;
  late PartyRoomService partyService;
  late _CapturingLogSink logSink;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    harness = HiveTestHarness();
    await harness.setUpInMemory();
    replica = ReplicaId('step5_vault_sync_replica');
    clock = StatefulHlcClock(replicaId: replica);
    charRepo = LocalCharacterRepository();
    localRepo = LocalCampaignRepository(
      replicaId: replica,
      clock: clock,
      characterRepo: charRepo,
    );
    countingRepo = _CountingCampaignRepository(localRepo);
    docPort = RecordingRoomDocumentPort();
    logSink = _CapturingLogSink();
    LoggingService.installSink(logSink);
    sl.registerSingleton<ICampaignRepository>(countingRepo);
    sl.registerSingleton<ICharacterRepository<Character>>(charRepo);
    sl.registerSingleton<IRoomDocumentPort>(docPort);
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

  group('Fix 5.2: Vault changes write to synced campaign with event in one transform', () {
    test('after addLootItem, profile has encoded partyLootItemOf and itemAdd event from one updateProfile call', () async {
      const roomCode = 'VLT52A';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Sync A',
        playerName: 'DM',
      );
      final beforeCalls = countingRepo.updateProfileCalls;
      final item = _makeItem('loot_52a', name: 'Silver Ring');

      final res = await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'Lyra',
        item: item,
      );

      expect(res.status, equals(LootWriteStatus.written));
      expect(
        countingRepo.updateProfileCalls - beforeCalls,
        equals(1),
        reason: 'addLootItem must write item and itemAdd event in one updateProfile call',
      );
      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      expect(profile.partyLootItemOf('loot_52a'), equals(encodeLootItem(item)));
      expect(profile.changeLog.any((e) => e.type == 'itemAdd' && e.details.contains('Silver Ring')), isTrue);
    });

    test('same toggleAttunement twice writes once', () async {
      const roomCode = 'VLT52B';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Attune',
        playerName: 'DM',
      );
      await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: _makeItem('loot_att', name: 'Ring of Warmth', requiresAttunement: true),
      );

      final first = await partyService.toggleAttunement(
        roomCode: roomCode,
        lootId: 'loot_att',
        isAttuned: true,
        playerName: 'Lyra',
      );
      final second = await partyService.toggleAttunement(
        roomCode: roomCode,
        lootId: 'loot_att',
        isAttuned: true,
        playerName: 'Lyra',
      );

      expect(first.status, equals(LootWriteStatus.written));
      expect(second.status, equals(LootWriteStatus.unchanged));
      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      expect(profile.changeLog.where((e) => e.type == 'itemAttune').length, equals(1));
    });

    test('claim on an item claimed by another name writes nothing, sends one ClaimConflictEvent, and leaves first claim', () async {
      const roomCode = 'VLT52C';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Claim Conflict',
        playerName: 'DM',
      );
      await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: _makeItem('loot_clm', name: 'Azurite'),
      );
      await partyService.claimLootItem(
        roomCode: roomCode,
        lootId: 'loot_clm',
        playerName: 'Lyra',
      );

      final conflicts = <ClaimConflictEvent>[];
      final sub = partyService.claimConflictStream.listen(conflicts.add);
      addTearDown(sub.cancel);

      final secondClaim = await partyService.claimLootItem(
        roomCode: roomCode,
        lootId: 'loot_clm',
        playerName: 'Bren',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(secondClaim.status, equals(LootWriteStatus.alreadyClaimed));
      expect(conflicts, hasLength(1));
      expect(conflicts.first.winnerPlayer, equals('Lyra'));
      expect(conflicts.first.attemptedPlayer, equals('Bren'));

      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      final checked = checkLootItem(
        lootId: 'loot_clm',
        itemJson: profile.partyLootItemOf('loot_clm')!,
      ) as PartyLootAccepted;
      expect(checked.item.claimedByPlayer, equals('Lyra'));
      expect(profile.changeLog.where((e) => e.type == 'claimConflict'), isEmpty);
    });

    test('unclaim removes local character inventory instance and restoreLootItem rejects wrong host key', () async {
      const roomCode = 'VLT52D';
      final lyra = _makeCharacter('Lyra Vale');
      await charRepo.saveCharacter(lyra);

      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Unclaim & HostKey',
        playerName: 'DM',
      );
      await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: _makeItem('loot_unc', name: 'Silver Ring'),
      );
      await partyService.claimLootItem(
        roomCode: roomCode,
        lootId: 'loot_unc',
        playerName: 'Lyra Vale',
      );
      expect(
        (await charRepo.loadCharacters()).first.inventory.any((i) => i.instanceId == 'loot_loot_unc'),
        isTrue,
      );

      await partyService.claimLootItem(
        roomCode: roomCode,
        lootId: 'loot_unc',
        playerName: null,
      );
      expect(
        (await charRepo.loadCharacters()).first.inventory.any((i) => i.instanceId == 'loot_loot_unc'),
        isFalse,
      );

      await partyService.archiveLootItem(
        roomCode: roomCode,
        lootId: 'loot_unc',
        playerName: 'DM',
      );
      final beforeCalls = countingRepo.updateProfileCalls;
      await expectLater(
        () => partyService.restoreLootItem(
          roomCode: roomCode,
          lootId: 'loot_unc',
          hostKey: 'wrong-key',
          playerName: 'Rogue',
        ),
        throwsA(isA<UnauthorizedHostActionException>()),
      );
      expect(countingRepo.updateProfileCalls, equals(beforeCalls));
    });
  });

  group('Fix 5.3: Vault cap of 200 items drops oldest archived first, else returns vaultFull', () {
    test('200 items with 2 archived: adding one purges oldest archived and logs itemPurge', () async {
      const roomCode = 'VLT53A';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Cap Trash',
        playerName: 'DM',
      );
      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      final baseTime = DateTime.utc(2026, 12, 1);

      await countingRepo.updateProfile(profile.id, (current) {
        var working = current;
        for (var i = 0; i < 198; i++) {
          final item = _makeItem('active_$i', name: 'Item $i', createdAt: baseTime.add(Duration(minutes: i)));
          working = working.withPartyLootItem(item.id, encodeLootItem(item), clock.nextTimestamp());
        }
        final olderTrash = _makeItem(
          'trash_old',
          name: 'Old Torch',
          isArchived: true,
          archivedBy: 'DM',
          archivedAt: baseTime.add(const Duration(hours: 1)),
        );
        final newerTrash = _makeItem(
          'trash_new',
          name: 'New Rope',
          isArchived: true,
          archivedBy: 'DM',
          archivedAt: baseTime.add(const Duration(hours: 5)),
        );
        working = working.withPartyLootItem(olderTrash.id, encodeLootItem(olderTrash), clock.nextTimestamp());
        working = working.withPartyLootItem(newerTrash.id, encodeLootItem(newerTrash), clock.nextTimestamp());
        return working;
      });

      final res = await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: _makeItem('brand_new', name: 'Star Ruby'),
      );

      expect(res.status, equals(LootWriteStatus.written));
      expect(res.purgedLootId, equals('trash_old'));
      final after = await partyService.profileForRoom(roomCode, allowCreate: false);
      expect(after.partyLoot.items.length, equals(CampaignProfile.maxPartyLootItems));
      expect(after.partyLootItemOf('trash_old'), isNull);
      expect(after.partyLootItemOf('trash_new'), isNotNull);
      expect(after.partyLootItemOf('brand_new'), isNotNull);
      expect(
        after.changeLog.where((e) => e.type == 'itemPurge' && e.details.contains('Old Torch')),
        hasLength(1),
      );
    });

    test('200 active items with none archived: adding one writes nothing and returns vaultFull', () async {
      const roomCode = 'VLT53B';
      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Vault Cap Full',
        playerName: 'DM',
      );
      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      await countingRepo.updateProfile(profile.id, (current) {
        var working = current;
        for (var i = 0; i < CampaignProfile.maxPartyLootItems; i++) {
          final item = _makeItem('full_$i', name: 'Item $i');
          working = working.withPartyLootItem(item.id, encodeLootItem(item), clock.nextTimestamp());
        }
        return working;
      });

      final res = await partyService.addLootItem(
        roomCode: roomCode,
        playerName: 'DM',
        item: _makeItem('overflow_1', name: 'Too Many'),
      );
      expect(res.status, equals(LootWriteStatus.vaultFull));
      final after = await partyService.profileForRoom(roomCode, allowCreate: false);
      expect(after.partyLootItemOf('overflow_1'), isNull);
    });
  });

  group('Fix 5.4: streamLoot reads synced campaign, omits refused items, and updates live', () {
    test('item added on another device emits on streamLoot; invalid item omitted and logged once; other room does not emit', () async {
      const roomA = 'VLT54A';
      const roomB = 'VLT54B';
      await partyService.createCampaign(
        customRoomCode: roomA,
        campaignName: 'Vault Stream A',
        playerName: 'DM',
      );
      final profileA = await partyService.profileForRoom(roomA, allowCreate: false);
      await countingRepo.setActiveProfileId(profileA.id);

      final emissions = <List<PartyLootItem>>[];
      final sub = partyService.streamLoot(roomA).listen(emissions.add);
      addTearDown(sub.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final remoteValid = _makeItem('remote_ok', name: 'Moonstone');
      final badJson = '{"id":"remote_bad","name":"${'X' * (PartyLootLimits.maxLootNameLength + 5)}","category":"gem","count":1,"gpValue":10,"isIdentified":true,"requiresAttunement":false,"isAttuned":false,"isArchived":false,"createdAt":"2026-12-07T00:00:00.000Z","expiresAt":"2027-01-06T00:00:00.000Z"}';

      await countingRepo.updateProfile(
        profileA.id,
        (c) => c
            .withPartyLootItem('remote_ok', encodeLootItem(remoteValid), clock.nextTimestamp())
            .withPartyLootItem('remote_bad', badJson, clock.nextTimestamp()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(emissions.last.map((i) => i.id), equals(['remote_ok']));

      // Trigger two more rebuilds; refused item must still be logged only once
      await countingRepo.updateProfile(profileA.id, (c) => c);
      await countingRepo.updateProfile(profileA.id, (c) => c);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final badLogs = logSink.nonFatalReasons.where((r) => r.contains('remote_bad')).toList();
      expect(badLogs, hasLength(1));

      // Other room profile must not emit for roomA
      final profileB = CampaignProfile.initial(
        id: 'camp_vlt_other',
        name: 'Room B',
        nodeId: replica.value,
      ).copyWith(
        roomState: RoomNodeState(
          roomId: 'room_$roomB',
          roomCode: roomB,
          titleRegister: CrdtLwwRegister<String>(value: 'Room B', timestamp: clock.nextTimestamp()),
          descriptionRegister: const CrdtLwwRegister<String>(value: '', timestamp: HybridLogicalClock.genesis),
        ),
      );
      await countingRepo.putProfile(profileB);
      await countingRepo.setActiveProfileId(profileB.id);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final countBeforeOther = emissions.length;
      await countingRepo.updateProfile(
        profileB.id,
        (c) => c.withPartyLootItem('other_item', encodeLootItem(_makeItem('other_item')), clock.nextTimestamp()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(emissions.length, equals(countBeforeOther));
    });
  });

  group('Fix 5.5: Lost claim race notifies and drops local character item', () {
    test('device A claims for Lyra Vale, newer claim for Bren merges in -> one ClaimConflictEvent and Lyra drops item', () async {
      const roomCode = 'VLT55A';
      final lyra = _makeCharacter('Lyra Vale');
      await charRepo.saveCharacter(lyra);

      await partyService.createCampaign(
        customRoomCode: roomCode,
        campaignName: 'Claim Race Room',
        playerName: 'DM',
      );
      final profile = await partyService.profileForRoom(roomCode, allowCreate: false);
      await countingRepo.setActiveProfileId(profile.id);

      final lootSub = partyService.streamLoot(roomCode).listen((_) {});
      addTearDown(lootSub.cancel);

      final conflicts = <ClaimConflictEvent>[];
      final conflictSub = partyService.claimConflictStream.listen(conflicts.add);
      addTearDown(conflictSub.cancel);

      final item = _makeItem('loot_race_1', name: 'Cloak of Elvenkind');
      await partyService.addLootItem(roomCode: roomCode, playerName: 'DM', item: item);
      await partyService.claimLootItem(roomCode: roomCode, lootId: 'loot_race_1', playerName: 'Lyra Vale');

      expect(
        (await charRepo.loadCharacters()).first.inventory.any((i) => i.instanceId == 'loot_loot_race_1'),
        isTrue,
      );

      // Simulate remote profile with newer claim for Bren
      final brenWins = item.copyWith(claimedByPlayer: 'Bren');
      await countingRepo.updateProfile(
        profile.id,
        (c) => c.withPartyLootItem('loot_race_1', encodeLootItem(brenWins), clock.nextTimestamp()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(conflicts, hasLength(1));
      expect(conflicts.first.winnerPlayer, equals('Bren'));
      expect(conflicts.first.attemptedPlayer, equals('Lyra Vale'));
      expect(
        (await charRepo.loadCharacters()).first.inventory.any((i) => i.instanceId == 'loot_loot_race_1'),
        isFalse,
      );

      // Unrelated profile change sends nothing more
      await countingRepo.updateProfile(
        profile.id,
        (c) => c.withPartyLootItem('other_loot', encodeLootItem(_makeItem('other_loot')), clock.nextTimestamp()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(conflicts, hasLength(1));
    });
  });

  group('Fix 5.6: One-time legacy Firestore vault and history import', () {
    test('imports valid old loot (stripping conflict fields) and events in one call, skips invalid and existing/tombstoned ids, and is idempotent', () async {
      final profile = CampaignProfile.initial(
        id: 'camp_legacy_imp',
        name: 'Legacy Import',
        nodeId: replica.value,
      )
          .withPartyLootItem('already_present', encodeLootItem(_makeItem('already_present', name: 'Original Name')), clock.nextTimestamp())
          .withPartyLootItem('tombstoned_id', encodeLootItem(_makeItem('tombstoned_id')), clock.nextTimestamp())
          .withoutPartyLootItem('tombstoned_id', clock.nextTimestamp());
      await countingRepo.putProfile(profile);

      final rawLoot = <Map<String, dynamic>>[
        {
          'id': 'old_1',
          'name': 'Bag of Holding',
          'category': 'gear',
          'count': 1,
          'gpValue': 500.0,
          'isIdentified': true,
          'requiresAttunement': false,
          'isAttuned': false,
          'isArchived': false,
          'hasConflict': false,
          'conflictPayload': null,
          'description': null,
          'createdAt': '2026-10-01T12:00:00.000Z',
          'expiresAt': '2026-11-01T12:00:00.000Z',
        },
        {
          'id': 'old_2',
          'name': 'Azurite',
          'category': 'gem',
          'count': 2,
          'gpValue': 10.0,
          'isIdentified': true,
          'requiresAttunement': false,
          'isAttuned': false,
          'isArchived': false,
          'createdAt': '2026-10-02T12:00:00.000Z',
          'expiresAt': '2026-11-02T12:00:00.000Z',
        },
        {
          'id': 'old_bad_name',
          'name': 'N' * 300,
          'category': 'gear',
          'count': 1,
          'gpValue': 0.0,
          'isIdentified': true,
          'requiresAttunement': false,
          'isAttuned': false,
          'isArchived': false,
          'createdAt': '2026-10-03T12:00:00.000Z',
          'expiresAt': '2026-11-03T12:00:00.000Z',
        },
        {
          'id': 'already_present',
          'name': 'Overwritten Name',
          'category': 'gear',
          'count': 1,
          'gpValue': 1.0,
          'isIdentified': true,
          'requiresAttunement': false,
          'isAttuned': false,
          'isArchived': false,
          'createdAt': '2026-10-04T12:00:00.000Z',
          'expiresAt': '2026-11-04T12:00:00.000Z',
        },
        {
          'id': 'tombstoned_id',
          'name': 'Resurrected?',
          'category': 'gear',
          'count': 1,
          'gpValue': 1.0,
          'isIdentified': true,
          'requiresAttunement': false,
          'isAttuned': false,
          'isArchived': false,
          'createdAt': '2026-10-05T12:00:00.000Z',
          'expiresAt': '2026-11-05T12:00:00.000Z',
        },
      ];
      final rawEvents = <Map<String, dynamic>>[
        {
          'id': 'old_evt_1',
          'roomCode': 'LEG1',
          'type': 'itemAdd',
          'playerName': 'DM',
          'details': 'Added Bag of Holding',
          'timestamp': '2026-10-01T12:00:00.000Z',
        },
        {
          'id': 'old_evt_2',
          'roomCode': 'LEG1',
          'type': 'coinDeposit',
          'playerName': 'Lyra',
          'details': 'Deposited 10 GP',
          'timestamp': '2026-10-02T12:00:00.000Z',
        },
      ];

      final beforeCalls = countingRepo.updateProfileCalls;
      final firstRun = await importLegacyVaultAndHistory(
        repo: countingRepo,
        profileId: profile.id,
        rawLootDocs: rawLoot,
        rawEventDocs: rawEvents,
        nowMs: DateTime.utc(2026, 12, 7, 12, 0).millisecondsSinceEpoch,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: logSink,
      );

      expect(countingRepo.updateProfileCalls - beforeCalls, equals(1));
      expect(firstRun.importedLoot, equals(2));
      expect(firstRun.skippedLoot, equals(3));
      expect(firstRun.importedEvents, equals(2));
      expect(firstRun.skippedEvents, equals(0));

      final afterFirst = (await countingRepo.getProfile(profile.id))!;
      expect(afterFirst.partyLootItemOf('old_1'), isNotNull);
      expect(afterFirst.partyLootItemOf('old_2'), isNotNull);
      expect(afterFirst.partyLootItemOf('old_bad_name'), isNull);
      expect(afterFirst.partyLootItemOf('tombstoned_id'), isNull);
      final keptExisting = checkLootItem(
        lootId: 'already_present',
        itemJson: afterFirst.partyLootItemOf('already_present')!,
      ) as PartyLootAccepted;
      expect(keptExisting.item.name, equals('Original Name'));
      expect(afterFirst.changeLog.map((e) => e.id), containsAll(['old_evt_1', 'old_evt_2']));

      // Second run is a no-op with 0 updateProfile calls
      final callsBeforeSecond = countingRepo.updateProfileCalls;
      final secondRun = await importLegacyVaultAndHistory(
        repo: countingRepo,
        profileId: profile.id,
        rawLootDocs: rawLoot,
        rawEventDocs: rawEvents,
        nowMs: DateTime.utc(2026, 12, 7, 12, 0).millisecondsSinceEpoch,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: logSink,
      );
      expect(secondRun.didWrite, isFalse);
      expect(countingRepo.updateProfileCalls, equals(callsBeforeSecond));
    });
  });

  group('Fix 5.7: PartyLootItem ignores legacy conflict keys on fromMap and omits them on toMap', () {
    test('old loot map with hasConflict and conflictPayload parses and toMap has neither key', () {
      final oldMap = <String, dynamic>{
        'id': 'old_conflict_1',
        'name': 'Silver Ring',
        'category': 'gem',
        'count': 1,
        'gpValue': 25.0,
        'isIdentified': true,
        'requiresAttunement': false,
        'isAttuned': false,
        'isArchived': false,
        'hasConflict': true,
        'conflictPayload': {'name': 'Other Ring'},
        'createdAt': '2026-10-20T12:00:00.000Z',
        'expiresAt': '2026-11-20T12:00:00.000Z',
      };

      final parsed = PartyLootItem.fromMap(oldMap);
      expect(parsed.id, equals('old_conflict_1'));
      expect(parsed.name, equals('Silver Ring'));

      final outMap = parsed.toMap();
      expect(outMap.containsKey('hasConflict'), isFalse);
      expect(outMap.containsKey('conflictPayload'), isFalse);
    });
  });
}
