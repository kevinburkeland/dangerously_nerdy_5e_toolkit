import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/campaign_profile_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/campaign_sync_payload_dto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

/// All 19 fields of core's CampaignProfile (at pinned SHA ae3aed4124edddbfce22e5d2d642b57451444535):
/// 1. id
/// 2. nameRegister (and derived getter name)
/// 3. edition
/// 4. createdAt
/// 5. lastPlayedAt
/// 6. roomState (roomId, roomCode, titleRegister, descriptionRegister, entityLinks, activeEncounter)
/// 7. partyRoster (and derived getter partyCharacterIds)
/// 8. pinnedRules (and derived getter pinnedRuleIds)
/// 9. notesRegister (and derived getter notesMarkdown) -- intentionally excluded from wire
/// 10. activeMapRegister (and derived getter activeMap)
/// 11. mapGridRegister (and derived getter mapGrid)
/// 12. mapTokens
/// 13. mapTokenCells
/// 14. minionOwners
/// 15. partyStatus
/// 16. partyLoot
/// 17. partyPurse
/// 18. memberPurses
/// 19. changeLog

const int _kSeedCount = 100;
const _kDeepEq = DeepCollectionEquality();
const Set<String> _kExcludedNotesKeys = {'notesMarkdown', 'notesRegister'};

bool _isEmptyOrDefault(Object? value) {
  if (value == null) return true;
  if (value is bool) return value == false;
  if (value is num) return value == 0;
  if (value is String) return value.isEmpty;
  if (value is List) return value.isEmpty;
  if (value is Map) return value.isEmpty;
  return false;
}

CampaignProfile _buildFullSeededProfile(
  int seed, {
  bool omitMemberPurses = false,
}) {
  final rng = Random(seed ^ 0x5EED8008);
  final nodeId = 'dm_node_$seed';
  final replica = ReplicaId(nodeId);
  final baseMs = 1760000000000 + seed * 1000;

  HybridLogicalClock hlc(int offset) => HybridLogicalClock(
        physicalTime: baseMs + offset,
        logicalCounter: offset % 7,
        nodeId: nodeId,
      );

  final roster = const CrdtOrSet<String>.empty()
      .add('char_a_$seed', 'char_a_$seed', hlc(1))
      .add('char_b_$seed', 'char_b_$seed', hlc(2));
  final pinned = const CrdtOrSet<String>.empty()
      .add('rule_grapple_$seed', 'rule_grapple_$seed', hlc(3));

  final mapSha = List<String>.generate(
    64,
    (i) => ((seed + i) % 16).toRadixString(16),
  ).join();
  final activeMap = BlobRef(
    sha256Hex: mapSha,
    byteSize: 1024 + rng.nextInt(4096),
    width: 640 + rng.nextInt(640),
    height: 480 + rng.nextInt(480),
    format: seed.isEven ? BlobFormat.webp : BlobFormat.jpeg,
  );
  final grid = MapGrid(
    mapSha256Hex: mapSha,
    cellCentiPx: 3200 + rng.nextInt(2000),
    offsetXCentiPx: rng.nextInt(500),
    offsetYCentiPx: rng.nextInt(500),
    feetPerCell: 5,
    visible: true,
  );
  final tokenId =
      'tok_${List<String>.generate(32, (i) => ((seed + i * 3) % 16).toRadixString(16)).join()}';
  final token = MapToken(
    id: tokenId,
    mapSha256Hex: mapSha,
    kind: MapTokenKind.character,
    refId: 'char_a_$seed',
    label: 'S${seed % 10}',
  );
  final tokenCell = MapTokenCell(
    col: 1 + rng.nextInt(8),
    row: 1 + rng.nextInt(8),
  );

  final mapTokens =
      const CrdtOrSet<MapToken>.empty().add(token.id, token, hlc(10));
  final mapTokenCells =
      const CrdtOrSet<MapTokenCell>.empty().add(token.id, tokenCell, hlc(11));
  final minionOwners = const CrdtOrSet<String>.empty()
      .add('minion_$seed', 'char_a_$seed', hlc(12));
  final partyStatus = const CrdtOrSet<String>.empty()
      .add('char_a_$seed', '{"hp":24,"maxHp":30}', hlc(13));
  final partyLoot = const CrdtOrSet<String>.empty()
      .add('loot_$seed', '{"name":"Lantern $seed","qty":1}', hlc(14));

  final partyPurse = const PartyPurse.empty().modifyDenomination(
    'gp',
    10 + rng.nextInt(500),
    replicaId: replica,
  );
  final memberPurses = omitMemberPurses
      ? <String, PartyPurse>{}
      : <String, PartyPurse>{
          'char_a_$seed': const PartyPurse.empty().modifyDenomination(
            'sp',
            5 + rng.nextInt(100),
            replicaId: replica,
          ),
        };

  final link = RoomEntityLink(
    entityId: 'char_a_$seed',
    refType: const EntityCategory('character', 'Character'),
    displayNameRegister: CrdtLwwRegister<String>(
      value: 'Hero $seed',
      timestamp: hlc(22),
    ),
    notesRegister: CrdtLwwRegister<String?>(
      value: 'Link note $seed',
      timestamp: hlc(22),
    ),
    incarnationTimestamp: hlc(22),
  );
  final participant = EncounterParticipant(
    participantId: 'enc_p_$seed',
    entityLink: link,
    initiativeScore: 10 + rng.nextInt(10),
    currentHp: 7,
    maxHp: 7,
  );
  final roomState = RoomNodeState(
    roomId: 'room_id_$seed',
    roomCode: 'ROOM-${(100000 + seed).toString().substring(0, 6)}',
    titleRegister: CrdtLwwRegister<String>(
      value: 'Room Title $seed',
      timestamp: hlc(20),
    ),
    descriptionRegister: CrdtLwwRegister<String>(
      value: 'Room Description $seed',
      timestamp: hlc(21),
    ),
    entityLinks: [link],
    activeEncounter: const CrdtOrSet<EncounterParticipant>.empty()
        .add(participant.participantId, participant, hlc(23)),
  );

  final event = PartyEvent(
    id: 'ev_$seed',
    roomCode: roomState.roomCode,
    type: 'itemAdd',
    playerName: 'DM',
    details: 'Found Torch $seed',
    timestamp: DateTime.utc(2026, 12, 15, 12, seed % 60, 0),
  );

  return CampaignProfile.raw(
    id: 'camp_$seed',
    nameRegister: CrdtLwwRegister<String>(
      value: 'Campaign $seed',
      timestamp: hlc(30),
    ),
    edition: seed.isEven ? RulesetEdition.v2024 : RulesetEdition.v2014,
    createdAt: DateTime.utc(2026, 1, 1, 0, 0, seed % 60),
    lastPlayedAt: DateTime.utc(2026, 12, 15, 12, 0, seed % 60),
    roomState: roomState,
    partyRoster: roster,
    pinnedRules: pinned,
    notesRegister: CrdtLwwRegister<String>(
      value: 'Secret DM notes for seed $seed',
      timestamp: hlc(31),
    ),
    activeMapRegister: CrdtLwwRegister<BlobRef?>(
      value: activeMap,
      timestamp: hlc(32),
    ),
    mapGridRegister: CrdtLwwRegister<MapGrid?>(
      value: grid,
      timestamp: hlc(33),
    ),
    mapTokens: mapTokens,
    mapTokenCells: mapTokenCells,
    minionOwners: minionOwners,
    partyStatus: partyStatus,
    partyLoot: partyLoot,
    partyPurse: partyPurse,
    memberPurses: memberPurses,
    changeLog: [event],
  );
}

/// Compares a wire map against the local map with notes keys removed.
/// Returns a non-null failure message naming the differing key on mismatch.
String? compareWireAgainstLocal({
  required Map<String, Object?> wireMap,
  required Map<String, Object?> localMap,
  required String contextLabel,
}) {
  final expected = jsonDecode(jsonEncode(localMap)) as Map<String, dynamic>;
  for (final k in _kExcludedNotesKeys) {
    expected.remove(k);
  }
  final actual = jsonDecode(jsonEncode(wireMap)) as Map<String, dynamic>;

  for (final key in _kExcludedNotesKeys) {
    if (actual.containsKey(key)) {
      return '$contextLabel: wire map must not contain excluded notes key "$key"';
    }
  }

  final allKeys = <String>{...expected.keys, ...actual.keys}.toList()..sort();
  for (final key in allKeys) {
    if (!actual.containsKey(key)) {
      return '$contextLabel: wire map missing key "$key" present in local map';
    }
    if (!expected.containsKey(key)) {
      return '$contextLabel: wire map has unexpected extra key "$key"';
    }
    if (!_kDeepEq.equals(actual[key], expected[key])) {
      return '$contextLabel: value mismatch at key "$key"';
    }
  }
  return null;
}

/// Checks that every non-notes key seen in local maps was non-default in at
/// least one seed. Returns a failure message naming the uncovered key, or null.
String? checkKeyCoverage(List<Map<String, Object?>> localMaps) {
  final allKeys = <String>{};
  final nonDefaultKeys = <String>{};
  for (final map in localMaps) {
    for (final entry in map.entries) {
      if (_kExcludedNotesKeys.contains(entry.key)) continue;
      allKeys.add(entry.key);
      if (!_isEmptyOrDefault(entry.value)) {
        nonDefaultKeys.add(entry.key);
      }
    }
  }
  final uncovered = allKeys.difference(nonDefaultKeys).toList()..sort();
  if (uncovered.isNotEmpty) {
    return 'Generator never filled non-default value for local map key(s): ${uncovered.join(', ')}';
  }
  return null;
}

const List<String> _kCampaignFixtureFiles = [
  'test/fixtures/stored_formats/dm_backup.json',
  'test/fixtures/stored_formats/monster_dm_backup.json',
  'test/fixtures/legacy_storage/E1/dm_profile.json',
  'test/fixtures/legacy_storage/E2/dm_profile.json',
  'test/fixtures/legacy_storage/E3/dm_profile.json',
  'test/fixtures/legacy_storage/E4/dm_profile.json',
  'test/fixtures/legacy_storage/E5/dm_profile.json',
  'test/fixtures/legacy_storage/E6/dm_profile.json',
  'test/fixtures/legacy_storage/E7/dm_profile.json',
  'test/fixtures/legacy_storage/E8/dm_profile.json',
  'test/fixtures/legacy_storage/E9/dm_profile.json',
];

void main() {
  group('Fix 2.1: CampaignSyncPayloadDto wire-vs-local equivalence law', () {
    test(
      'Fix 2.1(a) law: wire map equals local map minus notes for every field (100 seeds)',
      () {
        final localMaps = <Map<String, Object?>>[];
        for (var seed = 1; seed <= _kSeedCount; seed++) {
          final profile = _buildFullSeededProfile(seed);
          final localMap = CampaignProfileDto.fromDomain(profile).toMap();
          final wireMap = CampaignSyncPayloadDto.fromDomain(profile).toMap();
          localMaps.add(localMap);

          final diff = compareWireAgainstLocal(
            wireMap: wireMap,
            localMap: localMap,
            contextLabel: 'seed=$seed',
          );
          if (diff != null) {
            fail(diff);
          }
        }

        final coverageError = checkKeyCoverage(localMaps);
        if (coverageError != null) {
          fail(coverageError);
        }
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test(
      'Fix 2.1(b) fixtures: wire map equals local map minus notes across all stored-format and DM-backup fixtures',
      () {
        var checked = 0;
        for (final path in _kCampaignFixtureFiles) {
          final file = File(path);
          expect(file.existsSync(), isTrue, reason: 'Missing fixture: $path');
          final decoded = jsonDecode(file.readAsStringSync());
          final rawProfiles = <Map<String, dynamic>>[];
          if (decoded is Map<String, dynamic> &&
              decoded['campaignProfiles'] is List) {
            for (final item in decoded['campaignProfiles'] as List) {
              rawProfiles.add(Map<String, dynamic>.from(item as Map));
            }
          } else if (decoded is Map<String, dynamic> &&
              decoded['campaign'] is Map) {
            rawProfiles
                .add(Map<String, dynamic>.from(decoded['campaign'] as Map));
          } else if (decoded is Map<String, dynamic>) {
            rawProfiles.add(decoded);
          }
          expect(rawProfiles, isNotEmpty,
              reason: 'No campaign profiles in $path');

          for (var i = 0; i < rawProfiles.length; i++) {
            final domain = CampaignProfileDto.fromMap(rawProfiles[i]).toDomain();
            final localMap = CampaignProfileDto.fromDomain(domain).toMap();
            final wireMap = CampaignSyncPayloadDto.fromDomain(domain).toMap();
            final diff = compareWireAgainstLocal(
              wireMap: wireMap,
              localMap: localMap,
              contextLabel: '$path[$i]',
            );
            if (diff != null) {
              fail(diff);
            }
            checked++;
          }
        }
        expect(checked, greaterThanOrEqualTo(_kCampaignFixtureFiles.length));
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test(
      'Fix 2.1 control (a): removing a key from wire map fails equality and names that key',
      () {
        final profile = _buildFullSeededProfile(1);
        final localMap = CampaignProfileDto.fromDomain(profile).toMap();
        final brokenWireMap =
            Map<String, Object?>.from(CampaignSyncPayloadDto.fromDomain(profile).toMap())
              ..remove('memberPurses');

        final diff = compareWireAgainstLocal(
          wireMap: brokenWireMap,
          localMap: localMap,
          contextLabel: 'seed=1',
        );
        expect(diff, isNotNull);
        expect(diff, contains('memberPurses'));
      },
    );

    test(
      'Fix 2.1 control (b): generator leaving a field empty fails coverage and names that key',
      () {
        final localMaps = <Map<String, Object?>>[
          for (var seed = 1; seed <= 5; seed++)
            CampaignProfileDto.fromDomain(
              _buildFullSeededProfile(seed, omitMemberPurses: true),
            ).toMap(),
        ];
        final coverageError = checkKeyCoverage(localMaps);
        expect(coverageError, isNotNull);
        expect(coverageError, contains('memberPurses'));
      },
    );
  });
}
