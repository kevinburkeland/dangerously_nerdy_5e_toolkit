import 'package:vtt_engine_core/crdt/crdt_lww_register.dart';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/models/value_objects/blob_ref.dart';
import 'package:vtt_engine_core/models/value_objects/map_grid.dart';
import 'package:vtt_engine_core/models/value_objects/map_token.dart';
import 'package:vtt_engine_core/models/party_purse.dart';
import 'package:vtt_engine_core/utils/aggregate_join_utils.dart';
import '../../infrastructure/dtos/campaign_edition_codec.dart';
import 'package:vtt_engine_core/models/loot_models.dart';
import '../../domain/models/domain/session_graph_models.dart';
import 'package:vtt_engine_core/models/party_event.dart';

/// Application service orchestrating CRDT state reconciliation, tombstone retention/causal safety policies,
/// and deterministic field-level campaign profile merging with narrow subresource fault isolation.
class RoomStateReconciliationService {
  RoomStateReconciliationService({
    int Function()? networkTimeProvider,
  });

  /// Retains all tombstones in [targetSet] indefinitely until causal stability can be proven.
  CrdtOrSet<T> retainTombstones<T>(CrdtOrSet<T> targetSet) {
    return targetSet;
  }

  @Deprecated('Elapsed time does not guarantee causal acknowledgement. Tombstones are retained indefinitely.')
  CrdtOrSet<T> safePrune<T>(
    CrdtOrSet<T> targetSet,
    HybridLogicalClock candidateThreshold, {
    int safeBufferMs = 0,
  }) {
    return retainTombstones(targetSet);
  }

  @Deprecated('Milestone timestamps do not guarantee causal acknowledgement. Tombstones are retained indefinitely.')
  CrdtOrSet<T> executeMilestonePrune<T>(
    CrdtOrSet<T> targetSet,
    int milestoneEpochMs,
    String hostNodeId, {
    int safeBufferMs = 0,
  }) {
    return retainTombstones(targetSet);
  }

  /// Reconciles an incoming remote [CampaignProfile] with the [local] campaign state.
  /// Executes the pure canonical aggregate join over two valid [CampaignProfile] instances.
  ///
  /// Throws [StateError] on any invalid state or unversioned collision.
  CampaignProfile joinValid(CampaignProfile a, CampaignProfile b) {
    return CampaignProfile.join(a, b);
  }

  /// Reconciles an incoming remote [CampaignProfile] with the [local] campaign state.
  CampaignProfile reconcileProfile({
    required CampaignProfile local,
    required CampaignProfile remote,
    int? inboundTimestampMs,
    int? localTimestampMs,
  }) {
    return reconcileProfileSafely(
      local: local,
      remote: remote,
      inboundTimestampMs: inboundTimestampMs,
      localTimestampMs: localTimestampMs,
    ).profile;
  }

  /// Reconciles [local] and [remote] campaign profiles with narrow per-subresource fault isolation.
  ///
  /// Delegates each independent subresource join directly to canonical engine helpers.
  /// If an invalid CRDT collision or unversioned divergence occurs in one subresource,
  /// that offending subresource is isolated (retaining the local value) and recorded as a fault,
  /// while all unrelated healthy sub-resources continue to merge safely.
  ReconciliationResult reconcileProfileSafely({
    required CampaignProfile local,
    required CampaignProfile remote,
    int? inboundTimestampMs,
    int? localTimestampMs,
  }) {
    if (local.id != remote.id) {
      throw StateError(
        'CampaignProfile id mismatch: "${local.id}" vs "${remote.id}".',
      );
    }

    final localRuleset = parseStoredCampaignEdition(local.rulesetId);
    final remoteRuleset = parseStoredCampaignEdition(remote.rulesetId);

    if (localRuleset.rulesetId != remoteRuleset.rulesetId) {
      throw StateError(
        'Incompatible ruleset edition: "${local.rulesetId}" vs "${remote.rulesetId}".',
      );
    }

    final canonicalEdition = local.edition == remote.edition
        ? local.edition
        : localRuleset;

    final faults = <ReconciliationFieldFault>[];

    // 1. Root metadata: name, createdAt, lastPlayedAt
    CrdtLwwRegister<String> mergedNameRegister = local.nameRegister;
    try {
      mergedNameRegister = local.nameRegister.merge(remote.nameRegister);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'name', error: e, stackTrace: st));
      mergedNameRegister = local.nameRegister;
    }

    final mergedCreatedAt =
        local.createdAt.isBefore(remote.createdAt) ? local.createdAt : remote.createdAt;
    final mergedLastPlayedAt =
        local.lastPlayedAt.isAfter(remote.lastPlayedAt) ? local.lastPlayedAt : remote.lastPlayedAt;

    // 2. Notes: LWW CRDT register merge with fault isolation
    // Note: room_sync_full decodes remote notes as empty at zero timestamp (0, 0, ''),
    // so local notes always win on wire sync while preserving join equivalence.
    CrdtLwwRegister<String> mergedNotesRegister = local.notesRegister;
    try {
      mergedNotesRegister = local.notesRegister.merge(remote.notesRegister);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'notesRegister', error: e, stackTrace: st));
      mergedNotesRegister = local.notesRegister;
    }

    // 2b. Active Map: LWW CRDT register merge with fault isolation
    CrdtLwwRegister<BlobRef?> mergedActiveMapRegister = local.activeMapRegister;
    try {
      mergedActiveMapRegister = local.activeMapRegister.merge(remote.activeMapRegister);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'activeMap', error: e, stackTrace: st));
      mergedActiveMapRegister = local.activeMapRegister;
    }

    // 2c. Map Grid: LWW CRDT register merge with fault isolation
    CrdtLwwRegister<MapGrid?> mergedMapGridRegister = local.mapGridRegister;
    try {
      mergedMapGridRegister = local.mapGridRegister.merge(remote.mapGridRegister);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'mapGrid', error: e, stackTrace: st));
      mergedMapGridRegister = local.mapGridRegister;
    }

    // 3. Party Purse: CvRDT lattice join across PN-counters with fault isolation
    PartyPurse mergedPurse = local.partyPurse;
    try {
      mergedPurse = local.partyPurse.merge(remote.partyPurse);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'partyPurse', error: e, stackTrace: st));
      mergedPurse = local.partyPurse;
    }

    // 3b. Member Purses: CvRDT lattice join key by key with fault isolation
    Map<String, PartyPurse> mergedMemberPurses = local.memberPurses;
    try {
      final merged = <String, PartyPurse>{};
      final allMemberKeys = {...local.memberPurses.keys, ...remote.memberPurses.keys};
      for (final key in allMemberKeys) {
        final purseA = local.memberPurses[key];
        final purseB = remote.memberPurses[key];
        if (purseA != null && purseB != null) {
          merged[key] = purseA.merge(purseB);
        } else {
          merged[key] = purseA ?? purseB!;
        }
      }
      mergedMemberPurses = Map.unmodifiable(merged);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'memberPurses', error: e, stackTrace: st));
      mergedMemberPurses = local.memberPurses;
    }

    // 4. Change Log: canonical changelog join with fault isolation
    List<PartyEvent> mergedChangeLog = local.changeLog;
    try {
      mergedChangeLog = joinChangeLog(local.changeLog, remote.changeLog);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'changeLog', error: e, stackTrace: st));
      mergedChangeLog = local.changeLog;
    }

    // 5. Party Roster: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<String> mergedPartyRoster = local.partyRoster;
    try {
      mergedPartyRoster = joinPartyRosterCrdt(local.partyRoster, remote.partyRoster);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'partyRoster', error: e, stackTrace: st));
      mergedPartyRoster = local.partyRoster;
    }

    // 6. Pinned Rules: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<String> mergedPinnedRules = local.pinnedRules;
    try {
      mergedPinnedRules = joinPinnedRules(local.pinnedRules, remote.pinnedRules);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'pinnedRules', error: e, stackTrace: st));
      mergedPinnedRules = local.pinnedRules;
    }

    // 6b. Map Tokens: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<MapToken> mergedMapTokens = local.mapTokens;
    try {
      mergedMapTokens = local.mapTokens.merge(remote.mapTokens);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'mapTokens', error: e, stackTrace: st));
      mergedMapTokens = local.mapTokens;
    }

    // 6c. Map Token Cells: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<MapTokenCell> mergedMapTokenCells = local.mapTokenCells;
    try {
      mergedMapTokenCells = local.mapTokenCells.merge(remote.mapTokenCells);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'mapTokenCells', error: e, stackTrace: st));
      mergedMapTokenCells = local.mapTokenCells;
    }

    // 6d. Minion Owners: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<String> mergedMinionOwners = local.minionOwners;
    try {
      mergedMinionOwners = local.minionOwners.merge(remote.minionOwners);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'minionOwners', error: e, stackTrace: st));
      mergedMinionOwners = local.minionOwners;
    }

    // 6e. Party Status: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<String> mergedPartyStatus = local.partyStatus;
    try {
      mergedPartyStatus = local.partyStatus.merge(remote.partyStatus);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'partyStatus', error: e, stackTrace: st));
      mergedPartyStatus = local.partyStatus;
    }

    // 6f. Party Loot: canonical CRDT OR-set join with fault isolation
    CrdtOrSet<String> mergedPartyLoot = local.partyLoot;
    try {
      mergedPartyLoot = local.partyLoot.merge(remote.partyLoot);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'partyLoot', error: e, stackTrace: st));
      mergedPartyLoot = local.partyLoot;
    }

    // 7. Room Node State: Sub-resource reconciliation with narrow fault isolation
    final roomRecon = _reconcileRoomStateSafely(
      local: local.roomState,
      remote: remote.roomState,
    );
    faults.addAll(roomRecon.fieldFaults);

    final mergedProfile = CampaignProfile.raw(
      id: local.id,
      nameRegister: mergedNameRegister,
      edition: canonicalEdition,
      createdAt: mergedCreatedAt,
      lastPlayedAt: mergedLastPlayedAt,
      roomState: roomRecon.roomState,
      partyRoster: mergedPartyRoster,
      pinnedRules: mergedPinnedRules,
      notesRegister: mergedNotesRegister,
      activeMapRegister: mergedActiveMapRegister,
      mapGridRegister: mergedMapGridRegister,
      mapTokens: mergedMapTokens,
      mapTokenCells: mergedMapTokenCells,
      minionOwners: mergedMinionOwners,
      partyStatus: mergedPartyStatus,
      partyLoot: mergedPartyLoot,
      partyPurse: mergedPurse,
      memberPurses: mergedMemberPurses,
      changeLog: mergedChangeLog,
    );

    return ReconciliationResult(
      profile: mergedProfile,
      fieldFaults: List.unmodifiable(faults),
    );
  }

  _RoomReconciliationResult _reconcileRoomStateSafely({
    required RoomNodeState local,
    required RoomNodeState remote,
  }) {
    final faults = <ReconciliationFieldFault>[];

    String mergedRoomId = local.roomId;
    try {
      mergedRoomId = joinImmutableId(
        local.roomId,
        remote.roomId,
        fieldName: 'RoomNodeState.roomId',
      );
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.roomId', error: e, stackTrace: st));
      mergedRoomId = local.roomId;
    }

    String mergedRoomCode = local.roomCode;
    try {
      mergedRoomCode = joinImmutableId(
        local.roomCode,
        remote.roomCode,
        fieldName: 'RoomNodeState.roomCode',
      );
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.roomCode', error: e, stackTrace: st));
      mergedRoomCode = local.roomCode;
    }

    CrdtLwwRegister<String> mergedTitleRegister = local.titleRegister;
    try {
      mergedTitleRegister = local.titleRegister.merge(remote.titleRegister);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.title', error: e, stackTrace: st));
      mergedTitleRegister = local.titleRegister;
    }

    CrdtLwwRegister<String> mergedDescriptionRegister = local.descriptionRegister;
    try {
      mergedDescriptionRegister = local.descriptionRegister.merge(remote.descriptionRegister);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.description', error: e, stackTrace: st));
      mergedDescriptionRegister = local.descriptionRegister;
    }

    // Minions: OR-Set merge with fault isolation
    CrdtOrSet<dynamic> mergedMinions = local.activeMinions;
    try {
      mergedMinions = local.activeMinions.merge(remote.activeMinions);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.activeMinions', error: e, stackTrace: st));
      mergedMinions = local.activeMinions;
    }

    // Encounter: OR-Set merge with fault isolation
    CrdtOrSet<EncounterParticipant> mergedEncounter = local.activeEncounter;
    try {
      mergedEncounter = local.activeEncounter.merge(remote.activeEncounter);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.activeEncounter', error: e, stackTrace: st));
      mergedEncounter = local.activeEncounter;
    }

    // Custom properties: canonical per-key join with fault isolation
    Map<String, dynamic> mergedCustomProperties = local.customProperties;
    try {
      mergedCustomProperties = joinCustomProperties(
        local.customProperties,
        remote.customProperties,
        context: 'RoomNodeState.customProperties',
      );
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.customProperties', error: e, stackTrace: st));
      mergedCustomProperties = local.customProperties;
    }

    // Entity links: canonical OR-Set join with fault isolation
    EntityLinkCrdtSet mergedLinks = local.entityLinksCrdt;
    try {
      mergedLinks = joinEntityLinks(local.entityLinksCrdt, remote.entityLinksCrdt);
    } catch (e, st) {
      faults.add(ReconciliationFieldFault(field: 'roomState.entityLinks', error: e, stackTrace: st));
      mergedLinks = local.entityLinksCrdt;
    }

    // Entity instances: canonical join with fault isolation
    // Granular join with per-instance fault isolation via EntityInstance.join,
    // preserving equivalence to canonical engine joinEntityInstances(local.entityInstances, remote.entityInstances).
    final instancesMapLocal = <String, EntityInstance>{
      for (final i in local.entityInstances) i.instanceId: i,
    };
    final instancesMapRemote = <String, EntityInstance>{
      for (final i in remote.entityInstances) i.instanceId: i,
    };
    final allInstanceIds = <String>{
      ...instancesMapLocal.keys,
      ...instancesMapRemote.keys,
    }.toList()
      ..sort();
    final mergedInstances = <EntityInstance>[];
    for (final id in allInstanceIds) {
      final instLocal = instancesMapLocal[id];
      final instRemote = instancesMapRemote[id];
      if (instLocal != null && instRemote != null) {
        try {
          mergedInstances.add(EntityInstance.join(instLocal, instRemote));
        } catch (e, st) {
          faults.add(ReconciliationFieldFault(
            field: 'roomState.entityInstances[$id]',
            error: e,
            stackTrace: st,
          ));
          mergedInstances.add(instLocal);
        }
      } else if (instLocal != null) {
        mergedInstances.add(instLocal);
      } else if (instRemote != null) {
        mergedInstances.add(instRemote);
      }
    }

    // Containers: granular join with per-container fault isolation via LootContainer.join,
    // preserving equivalence to canonical engine joinContainers(local.containers, remote.containers).
    final containerMapLocal = <String, LootContainer>{
      for (final c in local.containers) c.containerId: c,
    };
    final containerMapRemote = <String, LootContainer>{
      for (final c in remote.containers) c.containerId: c,
    };
    final allContainerIds = <String>{
      ...containerMapLocal.keys,
      ...containerMapRemote.keys,
    }.toList()
      ..sort();
    final mergedContainers = <LootContainer>[];
    for (final id in allContainerIds) {
      final cLocal = containerMapLocal[id];
      final cRemote = containerMapRemote[id];
      if (cLocal != null && cRemote != null) {
        try {
          mergedContainers.add(LootContainer.join(cLocal, cRemote));
        } catch (e, st) {
          faults.add(ReconciliationFieldFault(
            field: 'roomState.containers[$id]',
            error: e,
            stackTrace: st,
          ));
          mergedContainers.add(cLocal);
        }
      } else if (cLocal != null) {
        mergedContainers.add(cLocal);
      } else if (cRemote != null) {
        mergedContainers.add(cRemote);
      }
    }

    final mergedRoomState = RoomNodeState(
      roomId: mergedRoomId,
      roomCode: mergedRoomCode,
      titleRegister: mergedTitleRegister,
      descriptionRegister: mergedDescriptionRegister,
      entityLinksCrdt: mergedLinks,
      entityInstances: mergedInstances,
      containers: mergedContainers,
      activeEncounter: mergedEncounter,
      activeMinions: mergedMinions,
      customProperties: mergedCustomProperties,
    );

    return _RoomReconciliationResult(
      roomState: mergedRoomState,
      fieldFaults: listOrEmpty(faults),
    );
  }

  List<T> listOrEmpty<T>(List<T> list) => List.unmodifiable(list);
}

/// Represents the result of aggregate reconciliation, including any isolated field faults.
class ReconciliationResult {
  final CampaignProfile profile;
  final List<ReconciliationFieldFault> fieldFaults;
  bool get hasFaults => fieldFaults.isNotEmpty;

  const ReconciliationResult({
    required this.profile,
    this.fieldFaults = const [],
  });
}

/// Detailed fault recorded when an individual subresource fails during aggregate reconciliation.
class ReconciliationFieldFault {
  final String field;
  final Object error;
  final StackTrace? stackTrace;

  const ReconciliationFieldFault({
    required this.field,
    required this.error,
    this.stackTrace,
  });

  @override
  String toString() => 'ReconciliationFieldFault($field: $error)';
}

class _RoomReconciliationResult {
  final RoomNodeState roomState;
  final List<ReconciliationFieldFault> fieldFaults;

  const _RoomReconciliationResult({
    required this.roomState,
    required this.fieldFaults,
  });
}
