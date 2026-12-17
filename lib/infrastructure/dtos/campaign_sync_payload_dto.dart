import 'package:meta/meta.dart';
import 'package:vtt_engine_core/crdt/crdt_lww_register.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'campaign_profile_dto.dart';
import 'crdt/crdt_lww_register_dto.dart';

/// Wire Data Transfer Object for `room_sync_full` campaign profile broadcasts.
///
/// Intentionally has **no** `notesMarkdown` or `notesRegister` fields so DM
/// session notes can never be placed on the network wire. Every other field
/// matches [CampaignProfileDto] key-for-key for wire compatibility with older
/// app versions.
@immutable
class CampaignSyncPayloadDto {
  static const CrdtLwwRegister<String> _kEmptyLocalNotesRegister =
      CrdtLwwRegister<String>(
    value: '',
    timestamp: HybridLogicalClock(
      physicalTime: 0,
      logicalCounter: 0,
      nodeId: '',
    ),
  );

  final int recordVersion;
  final String id;
  final String name;
  final Map<String, Object?> nameRegister;
  final String edition;
  final String createdAt;
  final String lastPlayedAt;
  final Map<String, Object?> roomState;
  final bool hasRoomState;
  final List<String> partyCharacterIds;
  final Map<String, Object?> partyRosterCrdt;
  final bool hasPartyRosterCrdt;
  final List<String> pinnedRuleIds;
  final Map<String, Object?> pinnedRulesCrdt;
  final bool hasPinnedRulesCrdt;
  final Map<String, Object?> activeMapRegister;
  final Map<String, Object?> mapGridRegister;
  final Map<String, Object?> mapTokensCrdt;
  final bool hasMapTokensCrdt;
  final Map<String, Object?> mapTokenCellsCrdt;
  final bool hasMapTokenCellsCrdt;
  final Map<String, Object?> minionOwnersCrdt;
  final bool hasMinionOwnersCrdt;
  final Map<String, Object?> partyStatusCrdt;
  final bool hasPartyStatusCrdt;
  final Map<String, Object?> partyLootCrdt;
  final bool hasPartyLootCrdt;
  final Map<String, Object?> partyPurse;
  final Map<String, Object?> memberPursesMap;
  final List<Map<String, Object?>> changeLog;
  final List<Map<String, Object?>> unparsedPartyRoster;
  final List<Map<String, Object?>> unparsedMinions;

  const CampaignSyncPayloadDto({
    this.recordVersion = 1,
    required this.id,
    required this.name,
    this.nameRegister = const {},
    required this.edition,
    required this.createdAt,
    required this.lastPlayedAt,
    required this.roomState,
    this.hasRoomState = false,
    this.partyCharacterIds = const [],
    this.partyRosterCrdt = const {},
    this.hasPartyRosterCrdt = false,
    this.pinnedRuleIds = const [],
    this.pinnedRulesCrdt = const {},
    this.hasPinnedRulesCrdt = false,
    this.activeMapRegister = const {},
    this.mapGridRegister = const {},
    this.mapTokensCrdt = const {},
    this.hasMapTokensCrdt = false,
    this.mapTokenCellsCrdt = const {},
    this.hasMapTokenCellsCrdt = false,
    this.minionOwnersCrdt = const {},
    this.hasMinionOwnersCrdt = false,
    this.partyStatusCrdt = const {},
    this.hasPartyStatusCrdt = false,
    this.partyLootCrdt = const {},
    this.hasPartyLootCrdt = false,
    this.partyPurse = const {},
    this.memberPursesMap = const {},
    this.changeLog = const [],
    this.unparsedPartyRoster = const [],
    this.unparsedMinions = const [],
  });

  /// Builds a sync wire payload from a domain [CampaignProfile], omitting
  /// DM-local notes entirely.
  factory CampaignSyncPayloadDto.fromDomain(CampaignProfile profile) {
    return CampaignSyncPayloadDto(
      recordVersion: 1,
      id: profile.id,
      name: profile.name,
      nameRegister: Map<String, Object?>.from(
        CrdtLwwRegisterDto.toMap(profile.nameRegister, (v) => v),
      ),
      edition: profile.edition.rulesetId,
      createdAt: profile.createdAt.toIso8601String(),
      lastPlayedAt: profile.lastPlayedAt.toIso8601String(),
      roomState: Map<String, Object?>.from(profile.roomState.toMap()),
      hasRoomState: true,
      partyCharacterIds: List<String>.from(profile.partyCharacterIds),
      partyRosterCrdt: Map<String, Object?>.from(
        profile.partyRoster.toMap((v) => v),
      ),
      hasPartyRosterCrdt: true,
      pinnedRuleIds: profile.pinnedRuleIds.toList(),
      pinnedRulesCrdt: Map<String, Object?>.from(
        profile.pinnedRules.toMap((v) => v),
      ),
      hasPinnedRulesCrdt: true,
      activeMapRegister: Map<String, Object?>.from(
        CrdtLwwRegisterDto.toMap(
          profile.activeMapRegister,
          (v) => v?.toMap(),
        ),
      ),
      mapGridRegister: Map<String, Object?>.from(
        CrdtLwwRegisterDto.toMap(
          profile.mapGridRegister,
          (v) => v?.toMap(),
        ),
      ),
      mapTokensCrdt: Map<String, Object?>.from(
        profile.mapTokens.toMap((t) => t.toMap()),
      ),
      hasMapTokensCrdt: profile.mapTokens.items.isNotEmpty ||
          profile.mapTokens.tombstones.isNotEmpty,
      mapTokenCellsCrdt: Map<String, Object?>.from(
        profile.mapTokenCells.toMap((c) => c.toMap()),
      ),
      hasMapTokenCellsCrdt: profile.mapTokenCells.items.isNotEmpty ||
          profile.mapTokenCells.tombstones.isNotEmpty,
      minionOwnersCrdt: Map<String, Object?>.from(
        profile.minionOwners.toMap((slug) => slug),
      ),
      hasMinionOwnersCrdt: profile.minionOwners.items.isNotEmpty ||
          profile.minionOwners.tombstones.isNotEmpty,
      partyStatusCrdt: profile.partyStatus.toMap((status) => status),
      hasPartyStatusCrdt: profile.partyStatus.items.isNotEmpty ||
          profile.partyStatus.tombstones.isNotEmpty,
      partyLootCrdt: profile.partyLoot.toMap((item) => item),
      hasPartyLootCrdt: profile.partyLoot.items.isNotEmpty ||
          profile.partyLoot.tombstones.isNotEmpty,
      partyPurse: Map<String, Object?>.from(profile.partyPurse.toMap()),
      memberPursesMap: profile.memberPurses.map(
        (k, v) => MapEntry<String, Object?>(k, v.toMap()),
      ),
      changeLog: profile.changeLog
          .map((e) => Map<String, Object?>.from(e.toMap()))
          .toList(),
    );
  }

  /// Decodes an incoming `room_sync_full` payload map, silently ignoring any
  /// `notesMarkdown` or `notesRegister` keys sent by older app versions.
  factory CampaignSyncPayloadDto.fromMap(Map<String, Object?> map) {
    final sanitized = Map<String, Object?>.from(map)
      ..remove('notesMarkdown')
      ..remove('notesRegister');
    final parsed = CampaignProfileDto.fromMap(sanitized);
    return CampaignSyncPayloadDto(
      recordVersion: parsed.recordVersion,
      id: parsed.id,
      name: parsed.name,
      nameRegister: Map<String, Object?>.from(parsed.nameRegister),
      edition: parsed.edition,
      createdAt: parsed.createdAt,
      lastPlayedAt: parsed.lastPlayedAt,
      roomState: Map<String, Object?>.from(parsed.roomState),
      hasRoomState: parsed.hasRoomState,
      partyCharacterIds: parsed.partyCharacterIds,
      partyRosterCrdt: Map<String, Object?>.from(parsed.partyRosterCrdt),
      hasPartyRosterCrdt: parsed.hasPartyRosterCrdt,
      pinnedRuleIds: parsed.pinnedRuleIds,
      pinnedRulesCrdt: Map<String, Object?>.from(parsed.pinnedRulesCrdt),
      hasPinnedRulesCrdt: parsed.hasPinnedRulesCrdt,
      activeMapRegister: Map<String, Object?>.from(parsed.activeMapRegister),
      mapGridRegister: Map<String, Object?>.from(parsed.mapGridRegister),
      mapTokensCrdt: Map<String, Object?>.from(parsed.mapTokensCrdt),
      hasMapTokensCrdt: parsed.hasMapTokensCrdt,
      mapTokenCellsCrdt: Map<String, Object?>.from(parsed.mapTokenCellsCrdt),
      hasMapTokenCellsCrdt: parsed.hasMapTokenCellsCrdt,
      minionOwnersCrdt: Map<String, Object?>.from(parsed.minionOwnersCrdt),
      hasMinionOwnersCrdt: parsed.hasMinionOwnersCrdt,
      partyStatusCrdt: parsed.partyStatusCrdt,
      hasPartyStatusCrdt: parsed.hasPartyStatusCrdt,
      partyLootCrdt: parsed.partyLootCrdt,
      hasPartyLootCrdt: parsed.hasPartyLootCrdt,
      partyPurse: Map<String, Object?>.from(parsed.partyPurse),
      memberPursesMap: Map<String, Object?>.from(parsed.memberPurses),
      changeLog: parsed.changeLog
          .map((e) => Map<String, Object?>.from(e))
          .toList(),
      unparsedPartyRoster: parsed.unparsedPartyRoster
          .map((e) => Map<String, Object?>.from(e))
          .toList(),
      unparsedMinions: parsed.unparsedMinions
          .map((e) => Map<String, Object?>.from(e))
          .toList(),
    );
  }

  /// Converts this wire payload into a domain [CampaignProfile] with an empty
  /// notes register at timestamp zero.
  CampaignProfile toDomain() {
    return CampaignProfileDto.fromMap(toMap()).toDomain().copyWith(
          notesRegister: _kEmptyLocalNotesRegister,
        );
  }

  /// Serializes this wire payload to a JSON-compatible map without notes keys.
  Map<String, Object?> toMap() {
    final map = <String, Object?>{
      'recordVersion': 1,
      'id': id,
      'name': name,
      if (nameRegister.isNotEmpty) 'nameRegister': nameRegister,
      'edition': edition,
      'createdAt': createdAt,
      'lastPlayedAt': lastPlayedAt,
      if (hasRoomState || roomState.isNotEmpty) 'roomState': roomState,
      'partyCharacterIds': partyCharacterIds,
      if (hasPartyRosterCrdt || partyRosterCrdt.isNotEmpty)
        'partyRoster_crdt': partyRosterCrdt,
      'pinnedRuleIds': pinnedRuleIds,
      if (hasPinnedRulesCrdt || pinnedRulesCrdt.isNotEmpty)
        'pinnedRules_crdt': pinnedRulesCrdt,
      if (activeMapRegister.isNotEmpty) 'activeMapRegister': activeMapRegister,
      if (mapGridRegister.isNotEmpty) 'mapGridRegister': mapGridRegister,
      if (_hasCrdtContent(mapTokensCrdt)) 'mapTokens_crdt': mapTokensCrdt,
      if (_hasCrdtContent(mapTokenCellsCrdt))
        'mapTokenCells_crdt': mapTokenCellsCrdt,
      if (_hasCrdtContent(minionOwnersCrdt))
        'minionOwners_crdt': minionOwnersCrdt,
      if (_hasCrdtContent(partyStatusCrdt))
        'partyStatus_crdt': partyStatusCrdt,
      if (_hasCrdtContent(partyLootCrdt)) 'partyLoot_crdt': partyLootCrdt,
      'partyPurse': partyPurse,
      'memberPurses': memberPursesMap,
      'changeLog': changeLog,
    };
    if (unparsedPartyRoster.isNotEmpty) {
      map['unparsedPartyRoster'] = unparsedPartyRoster;
    }
    if (unparsedMinions.isNotEmpty) {
      map['unparsedMinions'] = unparsedMinions;
    }
    return map;
  }

  static bool _hasCrdtContent(Map<String, Object?> crdtMap) {
    if (crdtMap.isEmpty) return false;
    final items = crdtMap['items'];
    final tombstones = crdtMap['tombstones'];
    final hasItems = items is Map && items.isNotEmpty;
    final hasTombstones = tombstones is Map && tombstones.isNotEmpty;
    return hasItems || hasTombstones;
  }
}
