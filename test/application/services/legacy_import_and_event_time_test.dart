import 'dart:convert';
import 'dart:typed_data';

import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_store_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/rules/dice/dice_roll_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/legacy_vault_import.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/party_loot_writer.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_loot_item.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/migration/party_ledger_legacy_import.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_event_helpers.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_loot_limits.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/campaign_profile_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

class _NoopBlobStore implements BlobStorePort {
  @override
  Future<bool> has(String sha256Hex) async => false;
  @override
  Future<bool> addOwner(String sha256Hex, String campaignId) async => false;
  @override
  Future<void> put(BlobRef ref, Uint8List bytes,
      {required String campaignId}) async {}
  @override
  Future<StoredBlob> get(String sha256Hex) =>
      Future.error(BlobNotFoundException(sha256Hex));
  @override
  Future<void> releaseCampaign(String campaignId) async {}
  @override
  Future<void> clearAll() async {}
}

class _InMemoryCampaignRepo implements ICampaignRepository {
  final Map<String, CampaignProfile> _store = {};
  String? _activeId;
  int updateProfileCalls = 0;

  _InMemoryCampaignRepo([List<CampaignProfile> initial = const []]) {
    for (final p in initial) {
      _store[p.id] = p;
      _activeId ??= p.id;
    }
  }

  @override
  String? get activeProfileId => _activeId;

  @override
  CampaignProfile? get activeProfile =>
      _activeId == null ? null : _store[_activeId!];

  @override
  List<CampaignProfile> get allProfiles => _store.values.toList();

  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => allProfiles;

  @override
  Future<CampaignProfile?> getProfile(String id) async => _store[id];

  @override
  Future<CampaignProfile?> getActiveProfile() async => activeProfile;

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) async {
    updateProfileCalls++;
    final current = _store[id]!;
    final updated = transform(current);
    _store[id] = updated;
    return updated;
  }

  @override
  Future<void> putProfile(CampaignProfile profile) async {
    _store[profile.id] = profile;
  }

  @override
  Future<void> deleteProfile(String id) async {
    _store.remove(id);
  }

  @override
  Future<void> setActiveProfileId(String id) async {
    _activeId = id;
  }

  @override
  Stream<CampaignProfile?> watchActiveProfile() => const Stream.empty();

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => const Stream.empty();
}

CampaignProfile _baseProfile(
  String id,
  String roomCode, {
  List<PartyEvent> changeLog = const [],
}) {
  return CampaignProfile(
    id: id,
    name: 'Test Campaign',
    rulesetId: 'dnd5e_2024',
    nodeId: 'test-node',
    createdAt: DateTime.utc(2026, 12, 9, 12, 0),
    lastPlayedAt: DateTime.utc(2026, 12, 9, 12, 0),
    partyPurse: const PartyPurse.empty(),
    roomState: RoomNodeState(roomId: roomCode, roomCode: roomCode),
    changeLog: changeLog,
  );
}

PartyLootItem _decodeItem(String rawJson) {
  return PartyLootItem.fromMap(
    Map<String, dynamic>.from(jsonDecode(rawJson) as Map),
  );
}

Map<String, Object?> _rawLootDoc({
  String id = 'loot_ring_1',
  String name = 'Silver Ring',
  String? claimedByPlayer,
  bool isArchived = false,
  bool requiresAttunement = false,
  bool isAttuned = false,
  int count = 1,
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'category': 'gem',
    'count': count,
    'gpValue': 50.0,
    'description': 'A plain silver band.',
    'sourceTableOrMonster': 'Goblin Hoard',
    'createdAt': '2026-12-01T10:00:00.000Z',
    'expiresAt': '2027-01-01T10:00:00.000Z',
    'claimedByPlayer': claimedByPlayer,
    'isIdentified': true,
    'isArchived': isArchived,
    'requiresAttunement': requiresAttunement,
    'isAttuned': isAttuned,
  };
}

void main() {
  final int fixedNowMs =
      DateTime.utc(2026, 12, 9, 12, 0).millisecondsSinceEpoch;

  group('Fix 2.1: legacy vault import stamps', () {
    test('(a) late import keeps the claim across both merge orders', () async {
      final rawDoc = _rawLootDoc();
      final repoA = _InMemoryCampaignRepo([_baseProfile('camp-1', 'ROOM-A1')]);
      final repoB = _InMemoryCampaignRepo([_baseProfile('camp-1', 'ROOM-A1')]);
      final clockA = StatefulHlcClock(
        replicaId: ReplicaId('device-a'),
        timeProvider: () => 1700000001000,
      );

      await importLegacyVaultAndHistory(
        repo: repoA,
        profileId: 'camp-1',
        rawLootDocs: [rawDoc],
        rawEventDocs: const [],
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );

      // Player claims item on device A after import
      final claimRes = await writeLootChange(
        repo: repoA,
        profileId: 'camp-1',
        lootId: 'loot_ring_1',
        nextTimestamp: clockA.nextTimestamp,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
        change: (before) => LootChangeApply(
          before!.copyWith(claimedByPlayer: 'Lyra Vale'),
        ),
        event: (_, after) => buildPartyEvent(
          roomCode: 'ROOM-A1',
          type: 'lootClaimed',
          playerName: 'Lyra Vale',
          details: 'Claimed ${after.name}',
          timestamp: DateTime.utc(2026, 12, 9, 12, 1),
        ),
      );
      expect(claimRes.status, LootWriteStatus.written);

      // Control: without B's late import
      final profileA = (await repoA.getProfile('camp-1'))!;
      final controlMerged = CampaignProfile.join(
        profileA,
        (await repoB.getProfile('camp-1'))!,
      );
      final controlItem = _decodeItem(
        controlMerged.partyLootItemOf('loot_ring_1')!,
      );
      expect(controlItem.claimedByPlayer, 'Lyra Vale');

      // Device B imports the same old doc later
      await importLegacyVaultAndHistory(
        repo: repoB,
        profileId: 'camp-1',
        rawLootDocs: [rawDoc],
        rawEventDocs: const [],
        nowMs: fixedNowMs + 4000,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );
      final profileB = (await repoB.getProfile('camp-1'))!;

      final ab = CampaignProfile.join(profileA, profileB);
      final ba = CampaignProfile.join(profileB, profileA);
      final itemAB = _decodeItem(ab.partyLootItemOf('loot_ring_1')!);
      final itemBA = _decodeItem(ba.partyLootItemOf('loot_ring_1')!);

      expect(itemAB.claimedByPlayer, 'Lyra Vale');
      expect(itemBA.claimedByPlayer, 'Lyra Vale');
    });

    test('(b) late import keeps archive and attunement across both merge orders',
        () async {
      final rawDoc = _rawLootDoc(requiresAttunement: true);
      final repoA = _InMemoryCampaignRepo([_baseProfile('camp-2', 'ROOM-A2')]);
      final repoB = _InMemoryCampaignRepo([_baseProfile('camp-2', 'ROOM-A2')]);
      final clockA = StatefulHlcClock(
        replicaId: ReplicaId('device-a'),
        timeProvider: () => 1700000001000,
      );

      await importLegacyVaultAndHistory(
        repo: repoA,
        profileId: 'camp-2',
        rawLootDocs: [rawDoc],
        rawEventDocs: const [],
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );

      await writeLootChange(
        repo: repoA,
        profileId: 'camp-2',
        lootId: 'loot_ring_1',
        nextTimestamp: clockA.nextTimestamp,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
        change: (before) => LootChangeApply(
          before!.copyWith(
            isArchived: true,
            archivedBy: 'DM',
            archivedAt: DateTime.utc(2026, 12, 9, 12, 5),
            isAttuned: true,
          ),
        ),
        event: (_, after) => buildPartyEvent(
          roomCode: 'ROOM-A2',
          type: 'lootArchived',
          playerName: 'DM',
          details: 'Archived ${after.name}',
          timestamp: DateTime.utc(2026, 12, 9, 12, 5),
        ),
      );

      await importLegacyVaultAndHistory(
        repo: repoB,
        profileId: 'camp-2',
        rawLootDocs: [rawDoc],
        rawEventDocs: const [],
        nowMs: fixedNowMs + 4000,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );

      final profileA = (await repoA.getProfile('camp-2'))!;
      final profileB = (await repoB.getProfile('camp-2'))!;
      for (final merged in [
        CampaignProfile.join(profileA, profileB),
        CampaignProfile.join(profileB, profileA),
      ]) {
        final item = _decodeItem(merged.partyLootItemOf('loot_ring_1')!);
        expect(item.isArchived, isTrue);
        expect(item.isAttuned, isTrue);
      }
    });

    test('(c) independent imports of identical doc produce equal stamps and merge without throwing',
        () async {
      final rawDoc = _rawLootDoc();
      final repoA = _InMemoryCampaignRepo([_baseProfile('camp-c', 'ROOM-AC')]);
      final repoB = _InMemoryCampaignRepo([_baseProfile('camp-c', 'ROOM-AC')]);

      await importLegacyVaultAndHistory(
        repo: repoA,
        profileId: 'camp-c',
        rawLootDocs: [rawDoc],
        rawEventDocs: const [],
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );
      await importLegacyVaultAndHistory(
        repo: repoB,
        profileId: 'camp-c',
        rawLootDocs: [rawDoc],
        rawEventDocs: const [],
        nowMs: fixedNowMs + 5000,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );

      final profileA = (await repoA.getProfile('camp-c'))!;
      final profileB = (await repoB.getProfile('camp-c'))!;
      final stampA = profileA.partyLoot.items['loot_ring_1']!.timestamp;
      final stampB = profileB.partyLoot.items['loot_ring_1']!.timestamp;
      expect(stampA, equals(stampB));
      expect(stampA.physicalTime, equals(kLegacyImportPhysicalTime));
      expect(stampA.nodeId, startsWith(kLegacyImportNodeIdPrefix));
      expect(profileA.partyLoot, equals(profileB.partyLoot));

      final ab = CampaignProfile.join(profileA, profileB);
      final ba = CampaignProfile.join(profileB, profileA);
      expect(ab.partyLoot, equals(ba.partyLoot));
    });

    test('(d) divergent imports of same id get distinct stamps and merge deterministically without throwing',
        () async {
      final rawDocA = _rawLootDoc(count: 1);
      final rawDocB = _rawLootDoc(count: 2);
      final repoA = _InMemoryCampaignRepo([_baseProfile('camp-d', 'ROOM-AD')]);
      final repoB = _InMemoryCampaignRepo([_baseProfile('camp-d', 'ROOM-AD')]);

      await importLegacyVaultAndHistory(
        repo: repoA,
        profileId: 'camp-d',
        rawLootDocs: [rawDocA],
        rawEventDocs: const [],
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );
      await importLegacyVaultAndHistory(
        repo: repoB,
        profileId: 'camp-d',
        rawLootDocs: [rawDocB],
        rawEventDocs: const [],
        nowMs: fixedNowMs + 5000,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );

      final profileA = (await repoA.getProfile('camp-d'))!;
      final profileB = (await repoB.getProfile('camp-d'))!;
      final stampA = profileA.partyLoot.items['loot_ring_1']!.timestamp;
      final stampB = profileB.partyLoot.items['loot_ring_1']!.timestamp;
      expect(stampA, isNot(equals(stampB)));
      expect(stampA.physicalTime, equals(kLegacyImportPhysicalTime));
      expect(stampB.physicalTime, equals(kLegacyImportPhysicalTime));

      final ab = CampaignProfile.join(profileA, profileB);
      final ba = CampaignProfile.join(profileB, profileA);
      expect(ab.partyLootItemOf('loot_ring_1'),
          equals(ba.partyLootItemOf('loot_ring_1')));
    });
  });

  group('Fix 2.2: legacy roster import stamps', () {
    test('late roster import keeps the removal across both merge orders', () {
      final rawDoc = <String, dynamic>{
        'roomCode': 'ROOM-R1',
        'characterRoster': ['char-alpha', 'char-beta'],
      };
      final clockA = StatefulHlcClock(
        replicaId: ReplicaId('device-a'),
        timeProvider: () => 1700000001000,
      );
      final clockB = StatefulHlcClock(
        replicaId: ReplicaId('device-b'),
        timeProvider: () => 1700000005000,
      );

      var profileA = PartyLedgerLegacyImport.importLegacyLedger(
        profile: _baseProfile('camp-r1', 'ROOM-R1'),
        rawDoc: rawDoc,
        clock: clockA,
      );
      expect(profileA.partyRoster.activeValues,
          containsAll(['char-alpha', 'char-beta']));

      // Remove char-beta on device A
      profileA = profileA.copyWith(
        partyRoster:
            profileA.partyRoster.remove('char-beta', clockA.nextTimestamp()),
      );
      expect(profileA.partyRoster.activeValues, isNot(contains('char-beta')));

      // Control without B's late import
      final control = CampaignProfile.join(
        profileA,
        _baseProfile('camp-r1', 'ROOM-R1'),
      );
      expect(control.partyRoster.activeValues, isNot(contains('char-beta')));

      // Device B imports the same doc later
      final profileB = PartyLedgerLegacyImport.importLegacyLedger(
        profile: _baseProfile('camp-r1', 'ROOM-R1'),
        rawDoc: rawDoc,
        clock: clockB,
      );

      final ab = CampaignProfile.join(profileA, profileB);
      final ba = CampaignProfile.join(profileB, profileA);
      expect(ab.partyRoster.activeValues, isNot(contains('char-beta')));
      expect(ba.partyRoster.activeValues, isNot(contains('char-beta')));
      expect(ab.partyRoster.activeValues, contains('char-alpha'));
      expect(ba.partyRoster.activeValues, contains('char-alpha'));
    });
  });

  group('Fix 2.3: full history skips old legacy events without writing', () {
    test('full log: no updateProfile call on three repeated runs', () async {
      final newerEvents = List<PartyEvent>.generate(
        CampaignProfile.maxChangeLogEvents,
        (i) => PartyEvent(
          id: 'evt_new_$i',
          roomCode: 'ROOM-E1',
          type: 'lootAdded',
          playerName: 'DM',
          details: 'Added item $i',
          timestamp: DateTime.utc(2026, 12, 9, 12, 0).add(Duration(seconds: i)),
        ),
      );
      final oldEventDocs = List<Map<String, Object?>>.generate(
        5,
        (i) => PartyEvent(
          id: 'evt_old_$i',
          roomCode: 'ROOM-E1',
          type: 'lootAdded',
          playerName: 'DM',
          details: 'Old item $i',
          timestamp: DateTime.utc(2026, 11, 1, 12, 0).add(Duration(seconds: i)),
        ).toMap(),
      );

      final repo = _InMemoryCampaignRepo([
        _baseProfile('camp-e1', 'ROOM-E1', changeLog: newerEvents),
      ]);

      for (var run = 0; run < 3; run++) {
        final res = await importLegacyVaultAndHistory(
          repo: repo,
          profileId: 'camp-e1',
          rawLootDocs: const [],
          rawEventDocs: oldEventDocs,
          nowMs: fixedNowMs,
          encodeItem: encodeLootItem,
          checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
        );
        expect(res.importedEvents, 0, reason: 'run $run importedEvents');
        expect(res.skippedEvents, 5, reason: 'run $run skippedEvents');
        expect(repo.updateProfileCalls, 0,
            reason: 'run $run updateProfileCalls');
      }
    });

    test('control: log with room imports 5 events once and 0 on second run',
        () async {
      final oldEventDocs = List<Map<String, Object?>>.generate(
        5,
        (i) => PartyEvent(
          id: 'evt_old_$i',
          roomCode: 'ROOM-E2',
          type: 'lootAdded',
          playerName: 'DM',
          details: 'Old item $i',
          timestamp: DateTime.utc(2026, 11, 1, 12, 0).add(Duration(seconds: i)),
        ).toMap(),
      );

      final repo = _InMemoryCampaignRepo([
        _baseProfile('camp-e2', 'ROOM-E2'),
      ]);

      final first = await importLegacyVaultAndHistory(
        repo: repo,
        profileId: 'camp-e2',
        rawLootDocs: const [],
        rawEventDocs: oldEventDocs,
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );
      expect(first.importedEvents, 5);
      expect(repo.updateProfileCalls, 1);

      final second = await importLegacyVaultAndHistory(
        repo: repo,
        profileId: 'camp-e2',
        rawLootDocs: const [],
        rawEventDocs: oldEventDocs,
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );
      expect(second.importedEvents, 0);
      expect(repo.updateProfileCalls, 1);
    });
  });

  group('Fix 2.4: new party events are stamped in UTC', () {
    test('buildPartyEvent stamps local and UTC inputs in UTC', () {
      final localTime = DateTime(2026, 12, 9, 14, 30, 15, 123);
      final fromLocal = buildPartyEvent(
        roomCode: 'ROOM-U1',
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Added Silver Ring',
        timestamp: localTime,
      );
      expect(fromLocal.timestamp.isUtc, isTrue);
      expect(fromLocal.timestamp.millisecondsSinceEpoch,
          localTime.millisecondsSinceEpoch);
      expect((fromLocal.toMap()['timestamp'] as String).endsWith('Z'), isTrue);

      final utcTime = DateTime.utc(2026, 12, 9, 22, 30, 15, 123);
      final fromUtc = buildPartyEvent(
        roomCode: 'ROOM-U1',
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Added Azurite',
        timestamp: utcTime,
      );
      expect(fromUtc.timestamp.isUtc, isTrue);
      expect(fromUtc.timestamp.millisecondsSinceEpoch,
          utcTime.millisecondsSinceEpoch);
      expect((fromUtc.toMap()['timestamp'] as String).endsWith('Z'), isTrue);
    });

    test('CampaignProfileService.logCampaignEvent stamps in UTC', () async {
      final repo = _InMemoryCampaignRepo([
        _baseProfile('camp-u2', 'ROOM-U2'),
      ]);
      final replica = ReplicaId('test-u2');
      final service = CampaignProfileService.newInstance(
        repository: repo,
        clock: StatefulHlcClock(replicaId: replica),
        replicaId: replica,
        registryService: CampaignRegistryService(),
        blobStoreProvider: () => _NoopBlobStore(),
      );
      await service.logCampaignEvent(
        characterId: 'char-1',
        characterName: 'Lyra Vale',
        type: 'hpChange',
        details: 'Took 5 damage',
        roomCode: 'ROOM-U2',
      );
      final updated = (await repo.getProfile('camp-u2'))!;
      expect(updated.changeLog, hasLength(1));
      final ev = updated.changeLog.single;
      expect(ev.timestamp.isUtc, isTrue);
      expect((ev.toMap()['timestamp'] as String).endsWith('Z'), isTrue);
    });

    test('zone-less legacy PartyEvent timestamp round-trips unchanged', () {
      const rawMap = <String, dynamic>{
        'id': 'evt_legacy_zoneless',
        'roomCode': 'ROOM-U3',
        'timestamp': '2026-12-07T16:26:01.000',
        'type': 'lootAdded',
        'playerName': 'DM',
        'details': 'Legacy event without zone',
      };
      final parsed = PartyEvent.fromMap(rawMap);
      expect(parsed.timestamp.isUtc, isFalse);
      expect(parsed.toMap(), equals(rawMap));
    });
  });

  group('Fix 2.5: event future skew limit and import filtering', () {
    test('PartyLootLimits.maxEventFutureSkew equals DiceRollLimits.maxRollFutureSkew', () {
      expect(
        PartyLootLimits.maxEventFutureSkew,
        equals(DiceRollLimits.maxRollFutureSkew),
      );
    });

    test('importLegacyVaultAndHistory skips old events dated after now + maxEventFutureSkew',
        () async {
      final repo = _InMemoryCampaignRepo([
        _baseProfile('camp-f1', 'ROOM-F1'),
      ]);
      final rawEvents = <Map<String, Object?>>[
        PartyEvent(
          id: 'evt_ok',
          roomCode: 'ROOM-F1',
          type: 'lootAdded',
          playerName: 'DM',
          details: 'Valid past event',
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            fixedNowMs - 1000,
            isUtc: true,
          ),
        ).toMap(),
        PartyEvent(
          id: 'evt_future',
          roomCode: 'ROOM-F1',
          type: 'lootAdded',
          playerName: 'FastClock',
          details: 'Future event',
          timestamp: DateTime.fromMillisecondsSinceEpoch(
            fixedNowMs + const Duration(minutes: 10).inMilliseconds,
            isUtc: true,
          ),
        ).toMap(),
      ];

      final res = await importLegacyVaultAndHistory(
        repo: repo,
        profileId: 'camp-f1',
        rawLootDocs: const [],
        rawEventDocs: rawEvents,
        nowMs: fixedNowMs,
        encodeItem: encodeLootItem,
        checkItem: checkLootItemForWriter,
        logSink: const ForwardingLoggingServiceSink(),
      );
      expect(res.importedEvents, 1);
      expect(res.skippedEvents, 1);
      final updated = (await repo.getProfile('camp-f1'))!;
      expect(updated.changeLog.map((e) => e.id), equals(['evt_ok']));
    });
  });
}
