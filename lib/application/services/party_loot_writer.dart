import 'package:meta/meta.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../domain/models/party/party_loot_item.dart';
import '../ports/log_sink.dart';

/// Outcome of a single [writeLootChange] attempt.
enum LootWriteStatus {
  written,
  unchanged,
  refused,
  alreadyClaimed,
  vaultFull,
}

/// Result returned by [writeLootChange].
@immutable
class LootWriteResult {
  final LootWriteStatus status;
  final PartyLootItem? item;
  final String? refusedField;
  final String? refusedReason;
  final String? existingClaimant;
  final String? purgedLootId;

  const LootWriteResult._({
    required this.status,
    this.item,
    this.refusedField,
    this.refusedReason,
    this.existingClaimant,
    this.purgedLootId,
  });

  const LootWriteResult.written(PartyLootItem item, {String? purgedLootId})
      : this._(
          status: LootWriteStatus.written,
          item: item,
          purgedLootId: purgedLootId,
        );

  const LootWriteResult.unchanged()
      : this._(status: LootWriteStatus.unchanged);

  const LootWriteResult.refused({
    required String field,
    required String reason,
  }) : this._(
          status: LootWriteStatus.refused,
          refusedField: field,
          refusedReason: reason,
        );

  const LootWriteResult.alreadyClaimed(String existingClaimant)
      : this._(
          status: LootWriteStatus.alreadyClaimed,
          existingClaimant: existingClaimant,
        );

  const LootWriteResult.vaultFull()
      : this._(status: LootWriteStatus.vaultFull);
}

/// Decision returned by the `change` callback of [writeLootChange].
@immutable
sealed class LootChangeDecision {
  const LootChangeDecision();
}

@immutable
final class LootChangeApply extends LootChangeDecision {
  final PartyLootItem item;

  const LootChangeApply(this.item);
}

@immutable
final class LootChangeNoOp extends LootChangeDecision {
  const LootChangeNoOp();
}

@immutable
final class LootChangeAlreadyClaimed extends LootChangeDecision {
  final String existingClaimant;

  const LootChangeAlreadyClaimed(this.existingClaimant);
}

/// Result of checking a raw loot JSON string via the injected checker callback.
typedef LootCheckOutcome = ({
  PartyLootItem? item,
  String? refusedField,
  String? refusedReason,
});

/// Pure application writer that applies a vault item change and its audit event
/// inside a single serialized [ICampaignRepository.updateProfile] transform.
///
/// Enforces the [maxItems] cap (dropping the oldest archived item first with an
/// `itemPurge` event, or returning [LootWriteStatus.vaultFull] if no archived
/// item exists), skips unchanged writes, and refuses invalid items without
/// throwing.
Future<LootWriteResult> writeLootChange({
  required ICampaignRepository repo,
  required String profileId,
  required String lootId,
  required LootChangeDecision Function(PartyLootItem? current) change,
  required PartyEvent Function(PartyLootItem? before, PartyLootItem after) event,
  required HybridLogicalClock Function() nextTimestamp,
  required String Function(PartyLootItem item) encodeItem,
  required LootCheckOutcome Function({
    required String lootId,
    required String itemJson,
  }) checkItem,
  PartyEvent Function(PartyLootItem purged)? purgeEvent,
  int maxItems = CampaignProfile.maxPartyLootItems,
  required LogSink logSink,
}) async {
  // Pre-check against the current profile so unchanged, no-op, already-claimed,
  // or refused operations do not invoke repo.updateProfile (and therefore do
  // not emit a redundant watchActiveProfile event or full-profile broadcast).
  final snapshot = await repo.getProfile(profileId);
  if (snapshot != null) {
    final snapRaw = snapshot.partyLootItemOf(lootId);
    PartyLootItem? snapItem;
    if (snapRaw != null) {
      final parsed = checkItem(lootId: lootId, itemJson: snapRaw);
      if (parsed.item != null) {
        snapItem = parsed.item;
      }
    }
    final preDecision = change(snapItem);
    switch (preDecision) {
      case LootChangeNoOp():
        return const LootWriteResult.unchanged();
      case LootChangeAlreadyClaimed(:final existingClaimant):
        return LootWriteResult.alreadyClaimed(existingClaimant);
      case LootChangeApply(:final item):
        final preEncoded = encodeItem(item);
        final preChecked = checkItem(lootId: lootId, itemJson: preEncoded);
        if (preChecked.item == null) {
          final field = preChecked.refusedField ?? 'root';
          final reason = preChecked.refusedReason ?? 'invalid loot item';
          logSink.nonFatal(
            FormatException(
              'Refused vault write for $lootId: field=$field ($reason)',
            ),
            StackTrace.current,
            sanitizedReason:
                'Refused vault item write for $lootId: field=$field ($reason)',
          );
          return LootWriteResult.refused(field: field, reason: reason);
        }
        if (snapRaw != null && snapRaw == preEncoded) {
          return const LootWriteResult.unchanged();
        }
    }
  }

  LootWriteResult result = const LootWriteResult.unchanged();

  await repo.updateProfile(profileId, (current) {
    final existingRaw = current.partyLootItemOf(lootId);
    PartyLootItem? currentItem;
    if (existingRaw != null) {
      final parsed = checkItem(lootId: lootId, itemJson: existingRaw);
      if (parsed.item != null) {
        currentItem = parsed.item;
      } else {
        logSink.nonFatal(
          FormatException(
            'Stored vault item $lootId failed check: field=${parsed.refusedField} (${parsed.refusedReason})',
          ),
          StackTrace.current,
          sanitizedReason:
              'Stored vault item $lootId failed check and was treated as absent: field=${parsed.refusedField}',
        );
      }
    }

    final decision = change(currentItem);
    switch (decision) {
      case LootChangeNoOp():
        result = const LootWriteResult.unchanged();
        return current;
      case LootChangeAlreadyClaimed(:final existingClaimant):
        result = LootWriteResult.alreadyClaimed(existingClaimant);
        return current;
      case LootChangeApply(:final item):
        final encoded = encodeItem(item);
        final checked = checkItem(lootId: lootId, itemJson: encoded);
        if (checked.item == null) {
          final field = checked.refusedField ?? 'root';
          final reason = checked.refusedReason ?? 'invalid loot item';
          logSink.nonFatal(
            FormatException(
              'Refused vault write for $lootId: field=$field ($reason)',
            ),
            StackTrace.current,
            sanitizedReason:
                'Refused vault item write for $lootId: field=$field ($reason)',
          );
          result = LootWriteResult.refused(field: field, reason: reason);
          return current;
        }

        if (existingRaw != null && existingRaw == encoded) {
          result = const LootWriteResult.unchanged();
          return current;
        }

        var working = current;
        String? purgedId;

        final isNewKey = !current.partyLoot.items.containsKey(lootId);
        if (isNewKey && current.partyLoot.items.length >= maxItems) {
          PartyLootItem? oldestArchived;
          for (final entry in current.partyLoot.items.entries) {
            final parsedEntry = checkItem(
              lootId: entry.key,
              itemJson: entry.value.value,
            );
            final candidate = parsedEntry.item;
            if (candidate == null || !candidate.isArchived) continue;
            if (oldestArchived == null) {
              oldestArchived = candidate;
            } else {
              final candTime = candidate.archivedAt ?? candidate.createdAt;
              final oldTime =
                  oldestArchived.archivedAt ?? oldestArchived.createdAt;
              final cmp = candTime.compareTo(oldTime);
              if (cmp < 0 ||
                  (cmp == 0 && candidate.id.compareTo(oldestArchived.id) < 0)) {
                oldestArchived = candidate;
              }
            }
          }

          if (oldestArchived == null) {
            result = const LootWriteResult.vaultFull();
            return current;
          }

          purgedId = oldestArchived.id;
          working = working.withoutPartyLootItem(purgedId, nextTimestamp());
          if (purgeEvent != null) {
            working = working.withEvent(purgeEvent(oldestArchived));
          }
        }

        final after = checked.item!;
        working = working
            .withPartyLootItem(lootId, encoded, nextTimestamp())
            .withEvent(event(currentItem, after));
        result = LootWriteResult.written(after, purgedLootId: purgedId);
        return working;
    }
  });

  return result;
}
