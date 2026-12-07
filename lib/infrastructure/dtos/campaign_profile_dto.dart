import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:vtt_engine_core/crdt/crdt_lww_register.dart';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/models/value_objects/blob_ref.dart';
import 'package:vtt_engine_core/models/value_objects/map_grid.dart';
import 'package:vtt_engine_core/models/value_objects/map_token.dart';
import '../../domain/models/animated_object.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import '../../domain/models/domain/session_graph_models.dart';
import 'package:vtt_engine_core/models/party_event.dart';
import 'package:vtt_engine_core/models/party_purse.dart';
import '../services/logging_service.dart';
import 'character_dto.dart';
import 'crdt/crdt_lww_register_dto.dart';
import 'campaign_edition_codec.dart';

/// Data Transfer Object for [CampaignProfile], isolating JSON serialization,
/// legacy schema migrations, and unparsed fallback payloads to the Infrastructure layer.
@immutable
class CampaignProfileDto {
  final int recordVersion;
  final String id;
  final String name;
  final Map<String, dynamic> nameRegister;
  final String edition;
  final String createdAt;
  final String lastPlayedAt;
  final Map<String, dynamic> roomState;
  final bool hasRoomState;
  final List<String> partyCharacterIds;
  final Map<String, dynamic> partyRosterCrdt;
  final bool hasPartyRosterCrdt;
  final List<String> pinnedRuleIds;
  final Map<String, dynamic> pinnedRulesCrdt;
  final bool hasPinnedRulesCrdt;
  final String notesMarkdown;
  final Map<String, dynamic> notesRegister;
  final Map<String, dynamic> activeMapRegister;
  final Map<String, dynamic> mapGridRegister;
  final Map<String, dynamic> mapTokensCrdt;
  final bool hasMapTokensCrdt;
  final Map<String, dynamic> mapTokenCellsCrdt;
  final bool hasMapTokenCellsCrdt;
  final Map<String, dynamic> minionOwnersCrdt;
  final bool hasMinionOwnersCrdt;
  final Map<String, Object?> partyStatusCrdt;
  final bool hasPartyStatusCrdt;
  final Map<String, Object?> partyLootCrdt;
  final bool hasPartyLootCrdt;
  final Map<String, dynamic> partyPurse;
  final Map<String, dynamic> memberPurses;
  final List<Map<String, dynamic>> changeLog;
  final List<Map<String, dynamic>> unparsedPartyRoster;
  final List<Map<String, dynamic>> unparsedMinions;

  const CampaignProfileDto({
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
    this.notesMarkdown = '',
    this.notesRegister = const {},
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
    this.memberPurses = const {},
    this.changeLog = const [],
    this.unparsedPartyRoster = const [],
    this.unparsedMinions = const [],
  });

  /// Factory creating a DTO from a pure domain [CampaignProfile], optionally attaching unparsed infrastructure payloads.
  factory CampaignProfileDto.fromDomain(
    CampaignProfile profile, {
    List<Map<String, dynamic>> unparsedPartyRoster = const [],
    List<Map<String, dynamic>> unparsedMinions = const [],
  }) {
    return CampaignProfileDto(
      recordVersion: 1,
      id: profile.id,
      name: profile.name,
      nameRegister: CrdtLwwRegisterDto.toMap(profile.nameRegister, (v) => v),
      edition: profile.edition.rulesetId,
      createdAt: profile.createdAt.toIso8601String(),
      lastPlayedAt: profile.lastPlayedAt.toIso8601String(),
      roomState: profile.roomState.toMap(),
      hasRoomState: true,
      partyCharacterIds: List<String>.from(profile.partyCharacterIds),
      partyRosterCrdt: profile.partyRoster.toMap((v) => v),
      hasPartyRosterCrdt: true,
      pinnedRuleIds: profile.pinnedRuleIds.toList(),
      pinnedRulesCrdt: profile.pinnedRules.toMap((v) => v),
      hasPinnedRulesCrdt: true,
      notesMarkdown: profile.notesMarkdown,
      notesRegister: CrdtLwwRegisterDto.toMap(profile.notesRegister, (v) => v),
      activeMapRegister: CrdtLwwRegisterDto.toMap(
        profile.activeMapRegister,
        (v) => v?.toMap(),
      ),
      mapGridRegister: CrdtLwwRegisterDto.toMap(
        profile.mapGridRegister,
        (v) => v?.toMap(),
      ),
      mapTokensCrdt: profile.mapTokens.toMap((t) => t.toMap()),
      hasMapTokensCrdt: profile.mapTokens.items.isNotEmpty || profile.mapTokens.tombstones.isNotEmpty,
      mapTokenCellsCrdt: profile.mapTokenCells.toMap((c) => c.toMap()),
      hasMapTokenCellsCrdt: profile.mapTokenCells.items.isNotEmpty || profile.mapTokenCells.tombstones.isNotEmpty,
      minionOwnersCrdt: profile.minionOwners.toMap((slug) => slug),
      hasMinionOwnersCrdt: profile.minionOwners.items.isNotEmpty || profile.minionOwners.tombstones.isNotEmpty,
      partyStatusCrdt: profile.partyStatus.toMap((status) => status),
      hasPartyStatusCrdt: profile.partyStatus.items.isNotEmpty || profile.partyStatus.tombstones.isNotEmpty,
      partyLootCrdt: profile.partyLoot.toMap((item) => item),
      hasPartyLootCrdt: profile.partyLoot.items.isNotEmpty || profile.partyLoot.tombstones.isNotEmpty,
      partyPurse: profile.partyPurse.toMap(),
      memberPurses: profile.memberPurses.map((k, v) => MapEntry(k, v.toMap())),
      changeLog: profile.changeLog.map((e) => e.toMap()).toList(),
      unparsedPartyRoster: List<Map<String, dynamic>>.from(unparsedPartyRoster),
      unparsedMinions: List<Map<String, dynamic>>.from(unparsedMinions),
    );
  }

  /// Converts this DTO into a pure domain [CampaignProfile] entity.
  CampaignProfile toDomain() {
    final createdDateTime = DateTime.tryParse(createdAt);
    if (createdDateTime == null) {
      throw const FormatException('CampaignProfileDto.toDomain: "createdAt" is malformed.');
    }
    final lastPlayedDateTime = DateTime.tryParse(lastPlayedAt);
    if (lastPlayedDateTime == null) {
      throw const FormatException('CampaignProfileDto.toDomain: "lastPlayedAt" is malformed.');
    }

    final parsedRoom = (hasRoomState || roomState.isNotEmpty)
        ? RoomNodeState.fromMap(
            roomState,
            minionParser: (m) => AnimatedObjectDto.fromMap(m).toDomain(),
          )
        : RoomNodeState(
            roomId: 'room_$id',
            roomCode: _deriveDeterministicRoomCode(id),
            title: '$name Staging',
            titleTimestamp: HybridLogicalClock.genesis,
          );

    PartyPurse purse = const PartyPurse.empty();
    if (partyPurse.isNotEmpty) {
      purse = PartyPurse.fromMap(partyPurse);
    }

    final parsedEvents = <PartyEvent>[];
    for (final raw in changeLog) {
      parsedEvents.add(PartyEvent.fromMap(raw));
    }

    CrdtOrSet<String>? parsedPinnedRules;
    if (hasPinnedRulesCrdt || pinnedRulesCrdt.isNotEmpty) {
      parsedPinnedRules = CrdtOrSet<String>.fromMap(
        pinnedRulesCrdt,
        (v) => v.toString(),
      );
    }

    final pinned = pinnedRuleIds.isNotEmpty
        ? pinnedRuleIds.toSet()
        : const {
            'concentration',
            'falling',
            'grapple_shove',
            'cover',
            'resting',
          };

    final CrdtOrSet<String> parsedPartyRoster;
    if (hasPartyRosterCrdt || partyRosterCrdt.isNotEmpty) {
      parsedPartyRoster = CrdtOrSet<String>.fromMap(
        partyRosterCrdt,
        (v) => v.toString(),
      );
    } else if (partyCharacterIds.isNotEmpty) {
      final entries = partyCharacterIds.map((id) => (
            id: id,
            item: id,
            timestamp: const HybridLogicalClock(
              physicalTime: 0,
              logicalCounter: 0,
              nodeId: 'genesis',
            ),
          ));
      parsedPartyRoster = const CrdtOrSet<String>.empty().addBatch(entries);
    } else {
      parsedPartyRoster = const CrdtOrSet<String>.empty();
    }

    final parsedNotesRegister = notesRegister.isNotEmpty
        ? CrdtLwwRegisterDto.parse<String>(
            notesRegister,
            (v) {
              if (v == null) {
                throw const FormatException(
                    'CampaignProfileDto.toDomain: "notesRegister" value must not be null.');
              }
              return v.toString();
            },
          )
        : (notesMarkdown.isNotEmpty
            ? CrdtLwwRegister<String>(
                value: notesMarkdown,
                timestamp: const HybridLogicalClock(
                  physicalTime: 0,
                  logicalCounter: 0,
                  nodeId: 'genesis',
                ),
              )
            : const CrdtLwwRegister<String>(
                value: '',
                timestamp: HybridLogicalClock(
                  physicalTime: 0,
                  logicalCounter: 0,
                  nodeId: 'genesis',
                ),
              ));

    final parsedEdition = parseStoredCampaignEdition(edition);

    final parsedNameRegister = nameRegister.isNotEmpty
        ? CrdtLwwRegisterDto.parse<String>(
            nameRegister,
            (v) {
              if (v == null) {
                throw const FormatException(
                    'CampaignProfileDto.toDomain: "nameRegister" value must not be null.');
              }
              return v.toString();
            },
          )
        : null;

    final Map<String, PartyPurse> parsedMemberPurses = {};
    for (final entry in memberPurses.entries) {
      if (entry.value is Map) {
        parsedMemberPurses[entry.key] =
            PartyPurse.fromMap(Map<String, dynamic>.from(entry.value as Map));
      }
    }

    final parsedActiveMapRegister = activeMapRegister.isNotEmpty
        ? CrdtLwwRegisterDto.parse<BlobRef?>(
            activeMapRegister,
            (v) {
              if (v == null) return null;
              if (v is! Map) {
                throw const FormatException(
                    'CampaignProfileDto.toDomain: "activeMapRegister" value must be null or a Map.');
              }
              return BlobRef.fromMap(Map<String, dynamic>.from(v));
            },
          )
        : CampaignProfile.noActiveMap;

    final parsedMapGridRegister = mapGridRegister.isNotEmpty
        ? CrdtLwwRegisterDto.parse<MapGrid?>(
            mapGridRegister,
            (v) {
              if (v == null) return null;
              if (v is! Map) {
                throw const FormatException(
                    'CampaignProfileDto.toDomain: "mapGridRegister" value must be null or a Map.');
              }
              return MapGrid.fromMap(Map<String, dynamic>.from(v));
            },
          )
        : CampaignProfile.noMapGrid;

    final CrdtOrSet<MapToken> parsedMapTokens;
    if (hasMapTokensCrdt || mapTokensCrdt.isNotEmpty) {
      parsedMapTokens = CrdtOrSet<MapToken>.fromMap(
        mapTokensCrdt,
        (v) {
          if (v is! Map) {
            throw const FormatException('CampaignProfileDto.toDomain: MapToken item must be a Map');
          }
          return MapToken.fromMap(Map<String, dynamic>.from(v));
        },
      );
    } else {
      parsedMapTokens = const CrdtOrSet<MapToken>.empty();
    }

    final CrdtOrSet<MapTokenCell> parsedMapTokenCells;
    if (hasMapTokenCellsCrdt || mapTokenCellsCrdt.isNotEmpty) {
      parsedMapTokenCells = CrdtOrSet<MapTokenCell>.fromMap(
        mapTokenCellsCrdt,
        (v) {
          if (v is! Map) {
            throw const FormatException('CampaignProfileDto.toDomain: MapTokenCell item must be a Map');
          }
          return MapTokenCell.fromMap(Map<String, dynamic>.from(v));
        },
      );
    } else {
      parsedMapTokenCells = const CrdtOrSet<MapTokenCell>.empty();
    }

    final CrdtOrSet<String> parsedMinionOwners;
    if (hasMinionOwnersCrdt || minionOwnersCrdt.isNotEmpty) {
      parsedMinionOwners = CrdtOrSet<String>.fromMap(
        minionOwnersCrdt,
        (v) {
          if (v is! String || v.isEmpty) {
            throw const FormatException('CampaignProfileDto.toDomain: minionOwner item must be a non-empty String');
          }
          return v;
        },
      );
    } else {
      parsedMinionOwners = const CrdtOrSet<String>.empty();
    }

    final CrdtOrSet<String> parsedPartyStatus;
    if (hasPartyStatusCrdt || partyStatusCrdt.isNotEmpty) {
      parsedPartyStatus = CrdtOrSet<String>.fromMap(
        partyStatusCrdt.cast(),
        (v) {
          if (v is! String || v.isEmpty) {
            throw const FormatException(
              'CampaignProfileDto.toDomain: partyStatus_crdt item must be a non-empty String',
            );
          }
          return v;
        },
      );
      _validatePartyStatusCrdtLimits(
        parsedPartyStatus,
        caller: 'CampaignProfileDto.toDomain',
      );
    } else {
      parsedPartyStatus = const CrdtOrSet<String>.empty();
    }

    final CrdtOrSet<String> parsedPartyLoot;
    if (hasPartyLootCrdt || partyLootCrdt.isNotEmpty) {
      parsedPartyLoot = CrdtOrSet<String>.fromMap(
        partyLootCrdt.cast(),
        (v) {
          if (v is! String || v.isEmpty) {
            throw const FormatException(
              'CampaignProfileDto.toDomain: partyLoot_crdt item must be a non-empty String',
            );
          }
          return v;
        },
      );
      _validatePartyLootCrdtLimits(
        parsedPartyLoot,
        caller: 'CampaignProfileDto.toDomain',
      );
    } else {
      parsedPartyLoot = const CrdtOrSet<String>.empty();
    }

    return CampaignProfile.raw(
      id: id,
      name: name,
      nameRegister: parsedNameRegister,
      edition: parsedEdition,
      createdAt: createdDateTime,
      lastPlayedAt: lastPlayedDateTime,
      roomState: parsedRoom,
      partyRoster: parsedPartyRoster,
      partyCharacterIds: partyCharacterIds,
      pinnedRules: parsedPinnedRules,
      pinnedRuleIds: parsedPinnedRules == null ? pinned : null,
      notesRegister: parsedNotesRegister,
      activeMapRegister: parsedActiveMapRegister,
      mapGridRegister: parsedMapGridRegister,
      mapTokens: parsedMapTokens,
      mapTokenCells: parsedMapTokenCells,
      minionOwners: parsedMinionOwners,
      partyStatus: parsedPartyStatus,
      partyLoot: parsedPartyLoot,
      partyPurse: purse,
      memberPurses: parsedMemberPurses,
      changeLog: parsedEvents,
    );
  }

  /// Deserializes a raw Map payload into [CampaignProfileDto] with complete legacy schema migrations.
  factory CampaignProfileDto.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    if (rawId == null || rawId is! String || rawId.trim().isEmpty) {
      throw const FormatException('CampaignProfileDto.fromMap: "id" must not be null or empty.');
    }
    final idStr = rawId.trim();

    final rawRecordVersion = map['recordVersion'];
    final int recordVersion;
    if (rawRecordVersion == null) {
      recordVersion = 0; // Legacy record
    } else if (rawRecordVersion is int) {
      if (rawRecordVersion > 1) {
        throw FormatException(
            'CampaignProfileDto.fromMap: unsupported recordVersion $rawRecordVersion for campaign $rawId');
      }
      recordVersion = rawRecordVersion;
    } else {
      throw FormatException(
          'CampaignProfileDto.fromMap: non-integer recordVersion "$rawRecordVersion" for campaign $rawId');
    }

    final editionStr = map['edition']?.toString() ?? 'v2024';

    final String createdAtStr;
    if (map.containsKey('createdAt')) {
      final rawCreated = map['createdAt'];
      if (rawCreated == null) {
        throw const FormatException('CampaignProfileDto.fromMap: "createdAt" must not be null.');
      }
      final parsed = DateTime.tryParse(rawCreated.toString());
      if (parsed == null) {
        throw const FormatException('CampaignProfileDto.fromMap: "createdAt" is malformed.');
      }
      createdAtStr = rawCreated.toString();
    } else {
      // Deterministic migration sentinel for genuine legacy absence: Unix epoch UTC
      createdAtStr = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toIso8601String();
    }

    final String lastPlayedAtStr;
    if (map.containsKey('lastPlayedAt')) {
      final rawPlayed = map['lastPlayedAt'];
      if (rawPlayed == null) {
        throw const FormatException('CampaignProfileDto.fromMap: "lastPlayedAt" must not be null.');
      }
      final parsed = DateTime.tryParse(rawPlayed.toString());
      if (parsed == null) {
        throw const FormatException('CampaignProfileDto.fromMap: "lastPlayedAt" is malformed.');
      }
      lastPlayedAtStr = rawPlayed.toString();
    } else {
      lastPlayedAtStr = createdAtStr;
    }

    final bool hasRoomState = map.containsKey('roomState');
    final Map<String, dynamic> roomMap;
    if (hasRoomState) {
      final rawRoom = map['roomState'];
      if (rawRoom == null || rawRoom is! Map) {
        throw const FormatException('CampaignProfileDto.fromMap: "roomState" must be a Map.');
      }
      roomMap = Map<String, dynamic>.from(rawRoom);
      try {
        RoomNodeState.fromMap(
          roomMap,
          minionParser: (m) => AnimatedObjectDto.fromMap(m).toDomain(),
        );
      } catch (e) {
        throw FormatException('CampaignProfileDto.fromMap: "roomState" is malformed: $e');
      }
    } else {
      roomMap = <String, dynamic>{};
    }

    final extractedIds = <String>[];
    final unparsedRoster = <Map<String, dynamic>>[];

    // Migrate partyCharacterIds or legacy partyRoster
    final rawParty = map['partyCharacterIds'] ?? map['partyRoster'] ?? [];
    if (rawParty is List) {
      for (final raw in rawParty) {
        if (raw is String) {
          extractedIds.add(raw);
        } else if (raw is Map) {
          final itemMap = Map<String, dynamic>.from(raw);
          try {
            if (itemMap.containsKey('invalid_schema') ||
                (!itemMap.containsKey('speciesRef') &&
                    !itemMap.containsKey('progression') &&
                    !itemMap.containsKey('baseScores'))) {
              throw const FormatException(
                  'Incomplete or corrupt character payload');
            }
            final parsedChar = CharacterDto.fromMap(itemMap).toDomain();
            extractedIds.add(parsedChar.id.slug);
          } catch (e, st) {
            LoggingService().logNonFatal(
              e,
              st,
              reason:
                  'Failed to deserialize Character in CampaignProfileDto. Preserving raw payload to prevent data loss.',
            );
            unparsedRoster.add(itemMap);
          }
        }
      }
    }

    if (map['unparsedPartyRoster'] is List) {
      for (final raw in (map['unparsedPartyRoster'] as List)) {
        if (raw is Map) {
          unparsedRoster.add(Map<String, dynamic>.from(raw));
        }
      }
    }

    // Ephemeral combat state migration: migrate legacy root activeMinions to roomState.activeMinions
    final unparsedMinionList = <Map<String, dynamic>>[];
    if (map['activeMinions'] is List &&
        (map['activeMinions'] as List).isNotEmpty) {
      final legacyMinions = <AnimatedObjectInstance>[];
      for (final raw in (map['activeMinions'] as List)) {
        if (raw is Map) {
          final itemMap = Map<String, dynamic>.from(raw);
          try {
            legacyMinions.add(AnimatedObjectDto.fromMap(itemMap).toDomain());
          } catch (e, st) {
            LoggingService().logNonFatal(
              e,
              st,
              reason:
                  'Failed to deserialize AnimatedObjectInstance in CampaignProfileDto.',
            );
            unparsedMinionList.add(itemMap);
          }
        }
      }
      if (legacyMinions.isNotEmpty &&
          (roomMap['activeMinions'] == null ||
              (roomMap['activeMinions'] as List).isEmpty)) {
        roomMap['activeMinions'] = legacyMinions
            .map((m) => AnimatedObjectDto.fromDomain(m).toMap())
            .toList();
      }
    }
    if (map['unparsedMinions'] is List) {
      for (final raw in (map['unparsedMinions'] as List)) {
        if (raw is Map) {
          unparsedMinionList.add(Map<String, dynamic>.from(raw));
        }
      }
    }

    final pinned =
        (map['pinnedRuleIds'] as List? ?? []).whereType<String>().toList();

    final bool hasPinnedCrdt =
        map.containsKey('pinnedRules_crdt') || map.containsKey('pinnedRules');
    final Map<String, dynamic> pinnedCrdtMap;
    if (map.containsKey('pinnedRules_crdt')) {
      final rawCrdt = map['pinnedRules_crdt'];
      if (rawCrdt is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "pinnedRules_crdt" must be a Map.');
      }
      try {
        final parsed = CrdtOrSet<String>.fromMap(
          Map<String, dynamic>.from(rawCrdt),
          (v) => v.toString(),
        );
        pinnedCrdtMap = parsed.toMap((v) => v);
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "pinnedRules_crdt" contains malformed items or tombstones: $e');
      }
    } else if (map.containsKey('pinnedRules')) {
      final rawRules = map['pinnedRules'];
      if (rawRules is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "pinnedRules" must be a Map.');
      }
      try {
        final parsed = CrdtOrSet<String>.fromMap(
          Map<String, dynamic>.from(rawRules),
          (v) => v.toString(),
        );
        pinnedCrdtMap = parsed.toMap((v) => v);
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "pinnedRules" contains malformed items or tombstones: $e');
      }
    } else {
      pinnedCrdtMap = const <String, dynamic>{};
    }

    final bool hasRosterCrdt = map.containsKey('partyRoster_crdt');
    final Map<String, dynamic> rosterCrdtMap;
    if (hasRosterCrdt) {
      final rawRoster = map['partyRoster_crdt'];
      if (rawRoster is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "partyRoster_crdt" must be a Map.');
      }
      try {
        final parsed = CrdtOrSet<String>.fromMap(
          Map<String, dynamic>.from(rawRoster),
          (v) => v.toString(),
        );
        rosterCrdtMap = parsed.toMap((v) => v);
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "partyRoster_crdt" contains malformed items or tombstones: $e');
      }
    } else {
      rosterCrdtMap = const <String, dynamic>{};
    }

    final Map<String, dynamic> purseMap;
    if (map.containsKey('partyPurse')) {
      final rawPurse = map['partyPurse'];
      if (rawPurse is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "partyPurse" must be a Map.');
      }
      purseMap = Map<String, dynamic>.from(rawPurse);
      try {
        PartyPurse.fromMap(purseMap);
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "partyPurse" is malformed: $e');
      }
    } else {
      purseMap = const <String, dynamic>{};
    }

    final Map<String, dynamic> memberPursesMap;
    if (map.containsKey('memberPurses')) {
      final rawMemberPurses = map['memberPurses'];
      if (rawMemberPurses is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "memberPurses" must be a Map.');
      }
      final safeMemberPurses = <String, dynamic>{};
      for (final entry in rawMemberPurses.entries) {
        if (entry.key is! String) {
          throw const FormatException(
              'CampaignProfileDto.fromMap: "memberPurses" keys must be strings.');
        }
        if (entry.value is! Map) {
          throw const FormatException(
              'CampaignProfileDto.fromMap: "memberPurses" entry must be a Map.');
        }
        final purseEntryMap = Map<String, dynamic>.from(entry.value as Map);
        try {
          PartyPurse.fromMap(purseEntryMap);
        } catch (e) {
          throw FormatException(
              'CampaignProfileDto.fromMap: "memberPurses" entry is malformed: $e');
        }
        safeMemberPurses[entry.key as String] = purseEntryMap;
      }
      memberPursesMap = safeMemberPurses;
    } else {
      memberPursesMap = const <String, dynamic>{};
    }

    final Map<String, dynamic> notesRegMap;
    if (map.containsKey('notesRegister')) {
      final rawReg = map['notesRegister'];
      if (rawReg is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "notesRegister" must be a Map.');
      }
      final safeReg = Map<String, dynamic>.from(rawReg);
      try {
        CrdtLwwRegisterDto.parse<String>(
          safeReg,
          (v) {
            if (v == null) {
              throw const FormatException(
                  'CampaignProfileDto.fromMap: "notesRegister" value must not be null.');
            }
            return v.toString();
          },
        );
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "notesRegister" contains malformed register or HLC: $e');
      }
      notesRegMap = safeReg;
    } else {
      notesRegMap = const <String, dynamic>{};
    }

    final Map<String, dynamic> nameRegMap;
    if (map.containsKey('nameRegister')) {
      final rawReg = map['nameRegister'];
      if (rawReg is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "nameRegister" must be a Map.');
      }
      final safeReg = Map<String, dynamic>.from(rawReg);
      try {
        CrdtLwwRegisterDto.parse<String>(
          safeReg,
          (v) {
            if (v == null) {
              throw const FormatException(
                  'CampaignProfileDto.fromMap: "nameRegister" value must not be null.');
            }
            return v.toString();
          },
        );
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "nameRegister" contains malformed register or HLC: $e');
      }
      nameRegMap = safeReg;
    } else {
      nameRegMap = const <String, dynamic>{};
    }

    final Map<String, dynamic> activeMapRegMap;
    if (map.containsKey('activeMapRegister')) {
      final rawReg = map['activeMapRegister'];
      if (rawReg is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "activeMapRegister" must be a Map.');
      }
      final safeReg = Map<String, dynamic>.from(rawReg);
      try {
        CrdtLwwRegisterDto.parse<BlobRef?>(
          safeReg,
          (v) {
            if (v == null) return null;
            if (v is! Map) {
              throw const FormatException(
                  'CampaignProfileDto.fromMap: "activeMapRegister" value must be null or a Map.');
            }
            return BlobRef.fromMap(Map<String, dynamic>.from(v));
          },
        );
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "activeMapRegister" contains malformed register or HLC: $e');
      }
      activeMapRegMap = safeReg;
    } else {
      activeMapRegMap = const <String, dynamic>{};
    }

    final Map<String, dynamic> mapGridRegMap;
    final bool hasMapTokensCrdt = map.containsKey('mapTokens_crdt');
    final Map<String, dynamic> mapTokensCrdtMap;
    if (hasMapTokensCrdt) {
      final rawTokens = map['mapTokens_crdt'];
      if (rawTokens is! Map) {
        throw const FormatException('CampaignProfileDto.fromMap: "mapTokens_crdt" must be a Map.');
      }
      try {
        final parsed = CrdtOrSet<MapToken>.fromMap(
          Map<String, dynamic>.from(rawTokens),
          (v) {
            if (v is! Map) {
              throw const FormatException('MapToken item must be a Map');
            }
            return MapToken.fromMap(Map<String, dynamic>.from(v));
          },
        );
        for (final entry in parsed.items.entries) {
          if (entry.key != entry.value.value.id) {
            throw FormatException('CampaignProfileDto.fromMap: mapTokens key "${entry.key}" does not match token id "${entry.value.value.id}".');
          }
        }
        mapTokensCrdtMap = parsed.toMap((t) => t.toMap());
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException('CampaignProfileDto.fromMap: "mapTokens_crdt" contains malformed items or tombstones: $e');
      }
    } else {
      mapTokensCrdtMap = const <String, dynamic>{};
    }

    final bool hasMapTokenCellsCrdt = map.containsKey('mapTokenCells_crdt');
    final Map<String, dynamic> mapTokenCellsCrdtMap;
    if (hasMapTokenCellsCrdt) {
      final rawCells = map['mapTokenCells_crdt'];
      if (rawCells is! Map) {
        throw const FormatException('CampaignProfileDto.fromMap: "mapTokenCells_crdt" must be a Map.');
      }
      try {
        final parsed = CrdtOrSet<MapTokenCell>.fromMap(
          Map<String, dynamic>.from(rawCells),
          (v) {
            if (v is! Map) {
              throw const FormatException('MapTokenCell item must be a Map');
            }
            return MapTokenCell.fromMap(Map<String, dynamic>.from(v));
          },
        );
        mapTokenCellsCrdtMap = parsed.toMap((c) => c.toMap());
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException('CampaignProfileDto.fromMap: "mapTokenCells_crdt" contains malformed items or tombstones: $e');
      }
    } else {
      mapTokenCellsCrdtMap = const <String, dynamic>{};
    }

    final bool hasMinionOwnersCrdt = map.containsKey('minionOwners_crdt');
    final Map<String, dynamic> minionOwnersCrdtMap;
    if (hasMinionOwnersCrdt) {
      final rawOwners = map['minionOwners_crdt'];
      if (rawOwners is! Map) {
        throw const FormatException('CampaignProfileDto.fromMap: "minionOwners_crdt" must be a Map.');
      }
      try {
        final parsed = CrdtOrSet<String>.fromMap(
          Map<String, dynamic>.from(rawOwners),
          (v) {
            if (v is! String || v.isEmpty) {
              throw const FormatException('minionOwner item must be a non-empty String');
            }
            return v;
          },
        );
        minionOwnersCrdtMap = parsed.toMap((v) => v);
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException('CampaignProfileDto.fromMap: "minionOwners_crdt" contains malformed items or tombstones: $e');
      }
    } else {
      minionOwnersCrdtMap = const <String, dynamic>{};
    }

    final bool hasPartyStatusCrdt = map.containsKey('partyStatus_crdt');
    final Map<String, Object?> partyStatusCrdtMap;
    if (hasPartyStatusCrdt) {
      final rawPartyStatus = map['partyStatus_crdt'];
      if (rawPartyStatus is! Map) {
        throw const FormatException(
          'CampaignProfileDto.fromMap: "partyStatus_crdt" must be a Map.',
        );
      }
      try {
        final parsed = CrdtOrSet<String>.fromMap(
          rawPartyStatus.cast(),
          (v) {
            if (v is! String || v.isEmpty) {
              throw const FormatException(
                'CampaignProfileDto.fromMap: "partyStatus_crdt" item must be a non-empty String',
              );
            }
            return v;
          },
        );
        _validatePartyStatusCrdtLimits(
          parsed,
          caller: 'CampaignProfileDto.fromMap',
        );
        partyStatusCrdtMap = parsed.toMap((v) => v);
      } on FormatException catch (e) {
        if (e.message.contains('partyStatus_crdt')) {
          rethrow;
        }
        throw FormatException(
          'CampaignProfileDto.fromMap: "partyStatus_crdt" contains malformed items or tombstones: ${e.message}',
        );
      } catch (e) {
        throw FormatException(
          'CampaignProfileDto.fromMap: "partyStatus_crdt" contains malformed items or tombstones: $e',
        );
      }
    } else {
      partyStatusCrdtMap = const <String, Object?>{};
    }

    final bool hasPartyLootCrdt = map.containsKey('partyLoot_crdt');
    final Map<String, Object?> partyLootCrdtMap;
    if (hasPartyLootCrdt) {
      final rawPartyLoot = map['partyLoot_crdt'];
      if (rawPartyLoot is! Map) {
        throw const FormatException(
          'CampaignProfileDto.fromMap: "partyLoot_crdt" must be a Map.',
        );
      }
      try {
        final parsed = CrdtOrSet<String>.fromMap(
          rawPartyLoot.cast(),
          (v) {
            if (v is! String || v.isEmpty) {
              throw const FormatException(
                'CampaignProfileDto.fromMap: "partyLoot_crdt" item must be a non-empty String',
              );
            }
            return v;
          },
        );
        _validatePartyLootCrdtLimits(
          parsed,
          caller: 'CampaignProfileDto.fromMap',
        );
        partyLootCrdtMap = parsed.toMap((v) => v);
      } on FormatException catch (e) {
        if (e.message.contains('partyLoot_crdt')) {
          rethrow;
        }
        throw FormatException(
          'CampaignProfileDto.fromMap: "partyLoot_crdt" contains malformed items or tombstones: ${e.message}',
        );
      } catch (e) {
        throw FormatException(
          'CampaignProfileDto.fromMap: "partyLoot_crdt" contains malformed items or tombstones: $e',
        );
      }
    } else {
      partyLootCrdtMap = const <String, Object?>{};
    }

    if (map.containsKey('mapGridRegister')) {
      final rawReg = map['mapGridRegister'];
      if (rawReg is! Map) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "mapGridRegister" must be a Map.');
      }
      final safeReg = Map<String, dynamic>.from(rawReg);
      try {
        CrdtLwwRegisterDto.parse<MapGrid?>(
          safeReg,
          (v) {
            if (v == null) return null;
            if (v is! Map) {
              throw const FormatException(
                  'CampaignProfileDto.fromMap: "mapGridRegister" value must be null or a Map.');
            }
            return MapGrid.fromMap(Map<String, dynamic>.from(v));
          },
        );
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException(
            'CampaignProfileDto.fromMap: "mapGridRegister" contains malformed register or HLC: $e');
      }
      mapGridRegMap = safeReg;
    } else {
      mapGridRegMap = const <String, dynamic>{};
    }

    final changeLogList = <Map<String, dynamic>>[];
    if (map.containsKey('changeLog')) {
      final rawLog = map['changeLog'];
      if (rawLog is! List) {
        throw const FormatException(
            'CampaignProfileDto.fromMap: "changeLog" must be a List.');
      }
      for (final raw in rawLog) {
        if (raw is! Map) {
          throw const FormatException(
              'CampaignProfileDto.fromMap: changeLog entry must be a Map.');
        }
        final eventMap = Map<String, dynamic>.from(raw);
        _validateChangeLogEventMap(
          eventMap,
          caller: 'CampaignProfileDto.fromMap',
        );
        try {
          PartyEvent.fromMap(eventMap);
        } catch (e) {
          throw FormatException(
              'CampaignProfileDto.fromMap: changeLog entry is malformed: $e');
        }
        changeLogList.add(eventMap);
      }
    }

    return CampaignProfileDto(
      recordVersion: recordVersion,
      id: idStr,
      name: map['name']?.toString() ?? 'Unnamed Campaign',
      nameRegister: nameRegMap,
      edition: editionStr,
      createdAt: createdAtStr,
      lastPlayedAt: lastPlayedAtStr,
      roomState: roomMap,
      hasRoomState: hasRoomState,
      partyCharacterIds: extractedIds,
      partyRosterCrdt: rosterCrdtMap,
      hasPartyRosterCrdt: hasRosterCrdt,
      pinnedRuleIds: pinned,
      pinnedRulesCrdt: pinnedCrdtMap,
      hasPinnedRulesCrdt: hasPinnedCrdt,
      notesMarkdown: map['notesMarkdown']?.toString() ?? '',
      notesRegister: notesRegMap,
      activeMapRegister: activeMapRegMap,
      mapGridRegister: mapGridRegMap,
      mapTokensCrdt: mapTokensCrdtMap,
      hasMapTokensCrdt: hasMapTokensCrdt,
      mapTokenCellsCrdt: mapTokenCellsCrdtMap,
      hasMapTokenCellsCrdt: hasMapTokenCellsCrdt,
      minionOwnersCrdt: minionOwnersCrdtMap,
      hasMinionOwnersCrdt: hasMinionOwnersCrdt,
      partyStatusCrdt: partyStatusCrdtMap,
      hasPartyStatusCrdt: hasPartyStatusCrdt,
      partyLootCrdt: partyLootCrdtMap,
      hasPartyLootCrdt: hasPartyLootCrdt,
      partyPurse: purseMap,
      memberPurses: memberPursesMap,
      changeLog: changeLogList,
      unparsedPartyRoster: unparsedRoster,
      unparsedMinions: unparsedMinionList,
    );
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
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
      'notesMarkdown': notesMarkdown,
      if (notesRegister.isNotEmpty) 'notesRegister': notesRegister,
      if (activeMapRegister.isNotEmpty) 'activeMapRegister': activeMapRegister,
      if (mapGridRegister.isNotEmpty) 'mapGridRegister': mapGridRegister,
      if (_hasCrdtContent(mapTokensCrdt)) 'mapTokens_crdt': mapTokensCrdt,
      if (_hasCrdtContent(mapTokenCellsCrdt)) 'mapTokenCells_crdt': mapTokenCellsCrdt,
      if (_hasCrdtContent(minionOwnersCrdt)) 'minionOwners_crdt': minionOwnersCrdt,
      if (_hasCrdtContent(partyStatusCrdt)) 'partyStatus_crdt': partyStatusCrdt,
      if (_hasCrdtContent(partyLootCrdt)) 'partyLoot_crdt': partyLootCrdt,
      'partyPurse': partyPurse,
      'memberPurses': memberPurses,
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

  String toJson() => json.encode(toMap());

  factory CampaignProfileDto.fromJson(String source) =>
      CampaignProfileDto.fromMap(
          Map<String, dynamic>.from(json.decode(source) as Map));

  /// Explicit service-layer helper to extract legacy embedded characters from a raw map.
  static List<Character> extractLegacyCharacters(Map<String, dynamic> map) {
    final rawParty = map['partyCharacterIds'] ?? map['partyRoster'] ?? [];
    final characters = <Character>[];
    if (rawParty is List) {
      for (final raw in rawParty) {
        if (raw is Map) {
          try {
            final itemMap = Map<String, dynamic>.from(raw);
            if (!itemMap.containsKey('invalid_schema')) {
              characters.add(CharacterDto.fromMap(itemMap).toDomain());
            }
          } catch (e, st) {
            LoggingService().logNonFatal(
              e,
              st,
              reason: 'Failed to decode character in campaign profile roster',
            );
          }
        }
      }
    }
    return characters;
  }

  /// Deterministically derives a campaign-isolated migration room code
  /// for legacy records that genuinely lack room state, avoiding shared
  /// accidental authority across distinct campaigns.
  static String _deriveDeterministicRoomCode(String campaignId) {
    final digest = sha256.convert(utf8.encode(campaignId)).toString().toUpperCase();
    return 'CR-${digest.substring(0, 6)}';
  }

  static bool _hasCrdtContent(Map<String, dynamic> crdtMap) {
    if (crdtMap.isEmpty) return false;
    final items = crdtMap['items'];
    final tombstones = crdtMap['tombstones'];
    final hasItems = items is Map && items.isNotEmpty;
    final hasTombstones = tombstones is Map && tombstones.isNotEmpty;
    return hasItems || hasTombstones;
  }

  static String _truncateId(String id) {
    return id.length > 40 ? id.substring(0, 40) : id;
  }

  static void _validatePartyStatusCrdtLimits(
    CrdtOrSet<String> set, {
    required String caller,
  }) {
    for (final entry in set.items.entries) {
      final slug = entry.key;
      if (slug.isEmpty || slug.length > CampaignProfile.maxPartyStatusSlugLength) {
        throw FormatException(
          '$caller: "partyStatus_crdt" item id "${_truncateId(slug)}" must be 1 to ${CampaignProfile.maxPartyStatusSlugLength} chars',
        );
      }
      final val = entry.value.value;
      if (val.isEmpty || val.length > CampaignProfile.maxPartyStatusLength) {
        throw FormatException(
          '$caller: "partyStatus_crdt" item "${_truncateId(slug)}" length ${val.length} exceeds max ${CampaignProfile.maxPartyStatusLength}',
        );
      }
    }
    for (final slug in set.tombstones.keys) {
      if (slug.isEmpty || slug.length > CampaignProfile.maxPartyStatusSlugLength) {
        throw FormatException(
          '$caller: "partyStatus_crdt" tombstone id "${_truncateId(slug)}" must be 1 to ${CampaignProfile.maxPartyStatusSlugLength} chars',
        );
      }
    }
  }

  static void _validatePartyLootCrdtLimits(
    CrdtOrSet<String> set, {
    required String caller,
  }) {
    for (final entry in set.items.entries) {
      final lootId = entry.key;
      if (lootId.isEmpty || lootId.length > CampaignProfile.maxPartyLootIdLength) {
        throw FormatException(
          '$caller: "partyLoot_crdt" item id "${_truncateId(lootId)}" must be 1 to ${CampaignProfile.maxPartyLootIdLength} chars',
        );
      }
      final val = entry.value.value;
      if (val.isEmpty || val.length > CampaignProfile.maxPartyLootItemLength) {
        throw FormatException(
          '$caller: "partyLoot_crdt" item "${_truncateId(lootId)}" length ${val.length} exceeds max ${CampaignProfile.maxPartyLootItemLength}',
        );
      }
    }
    for (final lootId in set.tombstones.keys) {
      if (lootId.isEmpty || lootId.length > CampaignProfile.maxPartyLootIdLength) {
        throw FormatException(
          '$caller: "partyLoot_crdt" tombstone id "${_truncateId(lootId)}" must be 1 to ${CampaignProfile.maxPartyLootIdLength} chars',
        );
      }
    }
  }

  static void _validateChangeLogEventMap(
    Map<String, Object?> eventMap, {
    required String caller,
  }) {
    final rawId = eventMap['id'];
    if (rawId is! String ||
        rawId.isEmpty ||
        rawId.length > CampaignProfile.maxPartyEventIdLength) {
      throw FormatException(
        '$caller: "changeLog" entry field "id" must be a non-empty String of at most ${CampaignProfile.maxPartyEventIdLength} chars',
      );
    }

    void checkOptionalOrRequiredString(
      String field,
      int maxLen, {
      required bool allowNull,
    }) {
      if (!eventMap.containsKey(field) || (allowNull && eventMap[field] == null)) {
        return;
      }
      final v = eventMap[field];
      if (v is! String || v.length > maxLen) {
        throw FormatException(
          '$caller: "changeLog" entry field "$field" must be a String of at most $maxLen chars',
        );
      }
    }

    checkOptionalOrRequiredString(
      'roomCode',
      CampaignProfile.maxPartyEventRoomCodeLength,
      allowNull: false,
    );
    checkOptionalOrRequiredString(
      'type',
      CampaignProfile.maxPartyEventTypeLength,
      allowNull: false,
    );
    checkOptionalOrRequiredString(
      'playerName',
      CampaignProfile.maxPartyEventPlayerNameLength,
      allowNull: false,
    );
    checkOptionalOrRequiredString(
      'details',
      CampaignProfile.maxPartyEventDetailsLength,
      allowNull: false,
    );
    checkOptionalOrRequiredString(
      'entityId',
      CampaignProfile.maxPartyEventEntityIdLength,
      allowNull: true,
    );
  }
}
