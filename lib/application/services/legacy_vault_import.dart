import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../domain/models/party/party_loot_item.dart';
import '../../domain/utils/crypto_utils.dart';
import '../ports/legacy_copies_marker_store.dart';
import '../ports/log_sink.dart';
import 'party_event_filter.dart';
import 'party_loot_writer.dart';
import 'room_document_port.dart';

/// Lowest physical timestamp accepted by core CRDT writers (which reject `0`).
const int kLegacyImportPhysicalTime = 1;

/// Prefix for deterministic node IDs stamped on imported legacy items and roster entries.
const String kLegacyImportNodeIdPrefix = 'legacy-import-';

/// Returns a deterministic, fixed-low [HybridLogicalClock] stamp for a legacy
/// imported vault item so any real change always beats a late import, identical
/// content merges as equal, and divergent content resolves deterministically
/// without throwing a CRDT collision error.
///
/// Uses [HybridLogicalClock.fromMap] reconstruction rather than direct
/// construction so active writes remain exclusively on [StatefulHlcClock].
HybridLogicalClock legacyImportTimestamp(String encodedItem) {
  final digestPrefix = CryptoUtils.sha256Hex(encodedItem).substring(0, 16);
  return HybridLogicalClock.fromMap({
    'pt': kLegacyImportPhysicalTime,
    'lc': 0,
    'nodeId': '$kLegacyImportNodeIdPrefix$digestPrefix',
  });
}

/// Summary counts from a one-time legacy Firestore vault and history import.
@immutable
class LegacyVaultImportResult {
  final int importedLoot;
  final int skippedLoot;
  final int importedEvents;
  final int skippedEvents;

  const LegacyVaultImportResult({
    required this.importedLoot,
    required this.skippedLoot,
    required this.importedEvents,
    required this.skippedEvents,
  });

  bool get didWrite => importedLoot > 0 || importedEvents > 0;
}

int _comparePartyEvents(PartyEvent a, PartyEvent b) {
  final cmp = a.timestamp.compareTo(b.timestamp);
  if (cmp != 0) return cmp;
  return a.id.compareTo(b.id);
}

PartyEvent? _oldestEventIn(List<PartyEvent> log) {
  if (log.isEmpty) return null;
  var oldest = log.first;
  for (var i = 1; i < log.length; i++) {
    if (_comparePartyEvents(log[i], oldest) < 0) {
      oldest = log[i];
    }
  }
  return oldest;
}

bool _isValidEventWithinCoreLimits(PartyEvent ev) {
  if (ev.id.isEmpty || ev.id.length > CampaignProfile.maxPartyEventIdLength) {
    return false;
  }
  if (ev.roomCode.length > CampaignProfile.maxPartyEventRoomCodeLength) {
    return false;
  }
  if (ev.type.length > CampaignProfile.maxPartyEventTypeLength) {
    return false;
  }
  if (ev.playerName.length > CampaignProfile.maxPartyEventPlayerNameLength) {
    return false;
  }
  if (ev.details.length > CampaignProfile.maxPartyEventDetailsLength) {
    return false;
  }
  if (ev.entityId != null &&
      ev.entityId!.length > CampaignProfile.maxPartyEventEntityIdLength) {
    return false;
  }
  return true;
}

/// Imports legacy Firestore `rooms/{code}/loot` and `rooms/{code}/events`
/// documents into the synced [CampaignProfile] in a single `updateProfile`
/// transform (or zero calls when nothing new would survive).
Future<LegacyVaultImportResult> importLegacyVaultAndHistory({
  required ICampaignRepository repo,
  required String profileId,
  required List<Map<String, Object?>> rawLootDocs,
  required List<Map<String, Object?>> rawEventDocs,
  required int nowMs,
  required String Function(PartyLootItem item) encodeItem,
  required LootCheckOutcome Function({
    required String lootId,
    required String itemJson,
  }) checkItem,
  int maxItems = CampaignProfile.maxPartyLootItems,
  Duration maxEventFutureSkew = kMaxEventFutureSkew,
  required LogSink logSink,
}) async {
  final existing = await repo.getProfile(profileId);
  if (existing == null) {
    return const LegacyVaultImportResult(
      importedLoot: 0,
      skippedLoot: 0,
      importedEvents: 0,
      skippedEvents: 0,
    );
  }

  final existingLootIds = <String>{
    ...existing.partyLoot.items.keys,
    ...existing.partyLoot.tombstones.keys,
  };
  final existingEventIds = existing.changeLog.map((e) => e.id).toSet();
  final existingLogFull =
      existing.changeLog.length >= CampaignProfile.maxChangeLogEvents;
  final existingOldestEvent =
      existingLogFull ? _oldestEventIn(existing.changeLog) : null;

  // 1. Validate & filter candidate loot documents
  final candidateLoot = <({PartyLootItem item, String encoded})>[];
  var skippedLoot = 0;
  final seenNewLootIds = <String>{};

  for (final rawDoc in rawLootDocs) {
    final cleaned = Map<String, Object?>.from(rawDoc)
      ..remove('hasConflict')
      ..remove('conflictPayload')
      ..removeWhere((_, v) => v == null);
    final rawId = cleaned['id'];
    if (rawId is! String || rawId.isEmpty) {
      skippedLoot++;
      continue;
    }
    if (existingLootIds.contains(rawId) || !seenNewLootIds.add(rawId)) {
      skippedLoot++;
      continue;
    }
    final checked = checkItem(lootId: rawId, itemJson: jsonEncode(cleaned));
    if (checked.item == null) {
      skippedLoot++;
      continue;
    }
    candidateLoot.add((
      item: checked.item!,
      encoded: encodeItem(checked.item!),
    ));
  }

  // Respect maxPartyLootItems cap by keeping the newest by createdAt
  final availableSlots = maxItems - existing.partyLoot.items.length;
  final List<({PartyLootItem item, String encoded})> lootToImport;
  if (availableSlots <= 0) {
    skippedLoot += candidateLoot.length;
    lootToImport = const [];
  } else if (candidateLoot.length > availableSlots) {
    candidateLoot.sort((a, b) {
      final cmp = b.item.createdAt.compareTo(a.item.createdAt);
      if (cmp != 0) return cmp;
      return b.item.id.compareTo(a.item.id);
    });
    lootToImport = candidateLoot.sublist(0, availableSlots);
    skippedLoot += candidateLoot.length - availableSlots;
  } else {
    lootToImport = candidateLoot;
  }

  // 2. Validate & filter candidate event documents
  final eventsToImport = <PartyEvent>[];
  var skippedEvents = 0;
  final seenNewEventIds = <String>{};

  for (final rawDoc in rawEventDocs) {
    try {
      final ev = PartyEvent.fromMap(Map<String, Object?>.from(rawDoc));
      if (!_isValidEventWithinCoreLimits(ev) ||
          isEventTooFarInFuture(
            ev,
            nowMs: nowMs,
            maxFutureSkew: maxEventFutureSkew,
          ) ||
          existingEventIds.contains(ev.id) ||
          !seenNewEventIds.add(ev.id)) {
        skippedEvents++;
        continue;
      }
      if (existingOldestEvent != null &&
          _comparePartyEvents(ev, existingOldestEvent) <= 0) {
        skippedEvents++;
        continue;
      }
      eventsToImport.add(ev);
    } catch (_) {
      skippedEvents++;
    }
  }

  if (lootToImport.isEmpty && eventsToImport.isEmpty) {
    return LegacyVaultImportResult(
      importedLoot: 0,
      skippedLoot: skippedLoot,
      importedEvents: 0,
      skippedEvents: skippedEvents,
    );
  }

  var actualImportedLoot = 0;
  var actualImportedEvents = 0;

  await repo.updateProfile(profileId, (current) {
    var working = current;
    final liveIds = <String>{
      ...working.partyLoot.items.keys,
      ...working.partyLoot.tombstones.keys,
    };
    for (final entry in lootToImport) {
      if (liveIds.contains(entry.item.id)) continue;
      if (working.partyLoot.items.length >= maxItems) break;
      working = working.withPartyLootItem(
        entry.item.id,
        entry.encoded,
        legacyImportTimestamp(entry.encoded),
      );
      liveIds.add(entry.item.id);
      actualImportedLoot++;
    }

    final initialLiveEventIds = working.changeLog.map((e) => e.id).toSet();
    final candidateEventIds = <String>{};
    for (final ev in eventsToImport) {
      if (initialLiveEventIds.contains(ev.id)) continue;
      if (working.changeLog.length >= CampaignProfile.maxChangeLogEvents) {
        final liveOldest = _oldestEventIn(working.changeLog);
        if (liveOldest != null && _comparePartyEvents(ev, liveOldest) <= 0) {
          continue;
        }
      }
      working = working.withEvent(ev);
      candidateEventIds.add(ev.id);
    }
    final finalEventIds = working.changeLog.map((e) => e.id).toSet();
    actualImportedEvents =
        candidateEventIds.where(finalEventIds.contains).length;
    return working;
  });

  final result = LegacyVaultImportResult(
    importedLoot: actualImportedLoot,
    skippedLoot: skippedLoot + (lootToImport.length - actualImportedLoot),
    importedEvents: actualImportedEvents,
    skippedEvents:
        skippedEvents + (eventsToImport.length - actualImportedEvents),
  );

  logSink.nonFatal(
    StateError('Legacy vault/history import completed'),
    StackTrace.current,
    sanitizedReason:
        'Legacy vault/history import for $profileId: importedLoot=${result.importedLoot}, skippedLoot=${result.skippedLoot}, importedEvents=${result.importedEvents}, skippedEvents=${result.skippedEvents}',
  );

  return result;
}

/// Orchestrates one-time legacy Firestore copies import and, when this device
/// holds the room's host key, host-proven deletion of the old copies before
/// setting the device-local completion marker.
///
/// Returns `true` if the profile was updated during the import.
Future<bool> runLegacyCopiesImportAndCleanup({
  required String roomCode,
  required String profileId,
  required ICampaignRepository repo,
  required IRoomDocumentPort roomDocPort,
  required ILegacyCopiesMarkerStore markerStore,
  required int nowMs,
  required String? hostKey,
  required String fallbackHostKeyHash,
  required String Function(PartyLootItem item) encodeItem,
  required LootCheckOutcome Function({
    required String lootId,
    required String itemJson,
  }) checkItem,
  required Future<void> Function(Map<String, Object?> rawDoc) applyLegacyLedger,
  required LogSink logSink,
}) async {
  if (await markerStore.isDone(roomCode)) return false;

  final rawLoot = await roomDocPort.getLegacyLootDocuments(roomCode: roomCode);
  final rawEvents = await roomDocPort.getLegacyEventDocuments(
    roomCode: roomCode,
    limit: CampaignProfile.maxChangeLogEvents,
  );
  var didWrite = false;
  if (rawLoot.isNotEmpty || rawEvents.isNotEmpty) {
    final res = await importLegacyVaultAndHistory(
      repo: repo,
      profileId: profileId,
      rawLootDocs: rawLoot,
      rawEventDocs: rawEvents,
      nowMs: nowMs,
      encodeItem: encodeItem,
      checkItem: checkItem,
      logSink: logSink,
    );
    didWrite = res.didWrite;
  }

  final lookup = await roomDocPort.lookupRoomDocument(roomCode: roomCode);
  if (lookup.isConfirmedGone) {
    await markerStore.markDone(roomCode);
    logSink.info(
      'Room $roomCode document no longer exists; marked legacy copies import done without delete.',
    );
    return didWrite;
  }

  final rawDoc = lookup.data!;
  await applyLegacyLedger(rawDoc);

  final expectedHash =
      (rawDoc['hostKeyHash'] as String? ?? fallbackHostKeyHash).trim();
  final isMatchingHost = hostKey != null &&
      hostKey.trim().isNotEmpty &&
      expectedHash.isNotEmpty &&
      CryptoUtils.sha256Hex(CryptoUtils.extractHostKey(hostKey))
              .toLowerCase() ==
          expectedHash.toLowerCase();

  if (isMatchingHost) {
    await roomDocPort.deleteLegacyRoomCopies(
      roomCode: roomCode,
      hostKey: hostKey,
    );
  }

  await markerStore.markDone(roomCode);
  return didWrite;
}
