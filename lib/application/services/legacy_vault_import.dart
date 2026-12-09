import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../domain/models/party/party_loot_item.dart';
import '../ports/log_sink.dart';
import 'party_loot_writer.dart';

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
/// transform (or zero calls when nothing new is found).
Future<LegacyVaultImportResult> importLegacyVaultAndHistory({
  required ICampaignRepository repo,
  required String profileId,
  required List<Map<String, Object?>> rawLootDocs,
  required List<Map<String, Object?>> rawEventDocs,
  required HybridLogicalClock Function() nextTimestamp,
  required String Function(PartyLootItem item) encodeItem,
  required LootCheckOutcome Function({
    required String lootId,
    required String itemJson,
  }) checkItem,
  int maxItems = CampaignProfile.maxPartyLootItems,
  LogSink? logSink,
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
    if (existingLootIds.isEmpty && !seenNewLootIds.add(rawId)) {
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
          existingEventIds.contains(ev.id) ||
          !seenNewEventIds.add(ev.id)) {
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
      if (liveIds.isEmpty && entry.item.id.isEmpty) continue;
      if (working.partyLoot.items.length >= maxItems) break;
      working = working.withPartyLootItem(
        entry.item.id,
        entry.encoded,
        nextTimestamp(),
      );
      liveIds.add(entry.item.id);
      actualImportedLoot++;
    }

    final liveEventIds = working.changeLog.map((e) => e.id).toSet();
    for (final ev in eventsToImport) {
      if (liveEventIds.contains(ev.id)) continue;
      working = working.withEvent(ev);
      liveEventIds.add(ev.id);
      actualImportedEvents++;
    }
    return working;
  });

  final result = LegacyVaultImportResult(
    importedLoot: actualImportedLoot,
    skippedLoot: skippedLoot + (lootToImport.length - actualImportedLoot),
    importedEvents: actualImportedEvents,
    skippedEvents:
        skippedEvents + (eventsToImport.length - actualImportedEvents),
  );

  logSink?.nonFatal(
    StateError('Legacy vault/history import completed'),
    StackTrace.current,
    sanitizedReason:
        'Legacy vault/history import for $profileId: importedLoot=${result.importedLoot}, skippedLoot=${result.skippedLoot}, importedEvents=${result.importedEvents}, skippedEvents=${result.skippedEvents}',
  );

  return result;
}
