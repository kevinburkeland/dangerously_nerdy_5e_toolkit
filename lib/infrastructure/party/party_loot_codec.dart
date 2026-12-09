import 'dart:convert';
import 'package:meta/meta.dart';
import '../../application/services/party_loot_writer.dart';
import '../../domain/models/party/party_loot_item.dart';
import 'party_loot_limits.dart';

/// Result of validating a synced party vault loot item payload.
@immutable
sealed class PartyLootCheckResult {
  const PartyLootCheckResult();
}

@immutable
final class PartyLootAccepted extends PartyLootCheckResult {
  final PartyLootItem item;

  const PartyLootAccepted(this.item);
}

@immutable
final class PartyLootRefused extends PartyLootCheckResult {
  final String field;
  final String reason;

  const PartyLootRefused({
    required this.field,
    required this.reason,
  });

  @override
  String toString() => 'PartyLootRefused(field: $field, reason: $reason)';
}

const Set<String> _allowedLootKeys = {
  'id',
  'name',
  'category',
  'count',
  'gpValue',
  'description',
  'claimedByPlayer',
  'isIdentified',
  'requiresAttunement',
  'isAttuned',
  'isArchived',
  'archivedBy',
  'archivedAt',
  'sourceTableOrMonster',
  'createdAt',
  'expiresAt',
};

String _cutAndTrimLoot(String value, int maxLen) {
  final trimmed = value.trim();
  final cut = trimmed.length > maxLen ? trimmed.substring(0, maxLen) : trimmed;
  return cut.trim();
}

String? _shapeOptionalTrimmed(String? value, int maxLen) {
  if (value == null) return null;
  final shaped = _cutAndTrimLoot(value, maxLen);
  return shaped.isEmpty ? null : shaped;
}

/// Encodes a [PartyLootItem] for synced campaign `partyLoot`.
///
/// Omits null-valued keys and shapes strings, category, numbers, and invariant
/// flags so [checkLootItem] always accepts the output. Items already within
/// limits encode identically to `toMap()` minus null keys.
String encodeLootItem(PartyLootItem item) {
  var shapedName = _cutAndTrimLoot(item.name, PartyLootLimits.maxLootNameLength);
  if (shapedName.isEmpty) {
    shapedName = _cutAndTrimLoot(item.id, PartyLootLimits.maxLootNameLength);
  }
  if (shapedName.isEmpty) {
    shapedName = 'Item';
  }

  final shapedCategory = PartyLootLimits.allowedCategories.contains(item.category)
      ? item.category
      : 'gear';
  final shapedCount = item.count.clamp(
    PartyLootLimits.minLootCount,
    PartyLootLimits.maxLootCount,
  );
  final rawGp = item.gpValue.isFinite ? item.gpValue : 0.0;
  final shapedGp = rawGp.clamp(
    PartyLootLimits.minLootGpValue,
    PartyLootLimits.maxLootGpValue,
  );

  String? shapedDescription;
  if (item.description != null) {
    final cut = item.description!.length > PartyLootLimits.maxLootDescriptionLength
        ? item.description!.substring(0, PartyLootLimits.maxLootDescriptionLength)
        : item.description!;
    if (cut.trim().isNotEmpty) {
      shapedDescription = cut;
    }
  }

  final shapedClaimedBy = _shapeOptionalTrimmed(
    item.claimedByPlayer,
    PartyLootLimits.maxLootPlayerNameLength,
  );
  final shapedAttuned = item.requiresAttunement && item.isAttuned;
  final shapedArchivedBy = item.isArchived
      ? _shapeOptionalTrimmed(
          item.archivedBy,
          PartyLootLimits.maxLootPlayerNameLength,
        )
      : null;
  final shapedArchivedAt = item.isArchived ? item.archivedAt : null;
  final shapedSource = _shapeOptionalTrimmed(
    item.sourceTableOrMonster,
    PartyLootLimits.maxLootSourceLength,
  );

  final shapedItem = PartyLootItem(
    id: item.id,
    name: shapedName,
    category: shapedCategory,
    count: shapedCount,
    gpValue: shapedGp,
    description: shapedDescription,
    claimedByPlayer: shapedClaimedBy,
    isIdentified: item.isIdentified,
    requiresAttunement: item.requiresAttunement,
    isAttuned: shapedAttuned,
    isArchived: item.isArchived,
    archivedBy: shapedArchivedBy,
    archivedAt: shapedArchivedAt,
    sourceTableOrMonster: shapedSource,
    createdAt: item.createdAt,
    expiresAt: item.expiresAt,
  );

  final map = Map<String, Object?>.from(shapedItem.toMap());
  map.removeWhere((_, value) => value == null);
  return jsonEncode(map);
}

/// Strictly validates a raw synced vault item JSON string.
///
/// Builds the accepted [PartyLootItem] with its constructor (never `fromMap`)
/// and refuses any missing, extra, null, out-of-range, or mistyped field.
PartyLootCheckResult checkLootItem({
  required String lootId,
  required String itemJson,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(itemJson);
  } catch (_) {
    return const PartyLootRefused(field: 'root', reason: 'invalid JSON');
  }
  if (decoded is! Map) {
    return const PartyLootRefused(
      field: 'root',
      reason: 'expected a JSON object',
    );
  }

  for (final entry in decoded.entries) {
    final key = entry.key;
    if (key is! String) {
      return const PartyLootRefused(
        field: 'root',
        reason: 'non-string key in JSON object',
      );
    }
    if (key.isEmpty && _allowedLootKeys.isEmpty) {
      return PartyLootRefused(field: key, reason: 'unexpected key');
    }
    if (entry.value == null) {
      return PartyLootRefused(field: key, reason: 'null values are forbidden');
    }
  }

  // id
  final rawId = decoded['id'];
  if (rawId is! String ||
      rawId.isEmpty ||
      rawId.length > PartyLootLimits.maxLootIdLength ||
      rawId != lootId) {
    return const PartyLootRefused(
      field: 'id',
      reason: 'must be a non-empty String equal to lootId within length limit',
    );
  }

  // name
  final rawName = decoded['name'];
  if (rawName is! String ||
      rawName.isEmpty ||
      rawName != rawName.trim() ||
      rawName.length > PartyLootLimits.maxLootNameLength) {
    return const PartyLootRefused(
      field: 'name',
      reason:
          'must be a trimmed String of 1 to ${PartyLootLimits.maxLootNameLength} chars',
    );
  }

  // category
  final rawCategory = decoded['category'];
  if (rawCategory is! String ||
      !PartyLootLimits.allowedCategories.contains(rawCategory)) {
    return const PartyLootRefused(
      field: 'category',
      reason: 'must be a known loot category',
    );
  }

  // count (whole number 1..maxLootCount; accept whole double for JS/web parity)
  final rawCount = decoded['count'];
  if (rawCount is! num || !rawCount.isFinite || rawCount != rawCount.truncateToDouble()) {
    return const PartyLootRefused(
      field: 'count',
      reason: 'must be a whole number',
    );
  }
  final count = rawCount.toInt();
  if (count < PartyLootLimits.minLootCount || count > PartyLootLimits.maxLootCount) {
    return const PartyLootRefused(
      field: 'count',
      reason:
          'must be between ${PartyLootLimits.minLootCount} and ${PartyLootLimits.maxLootCount}',
    );
  }

  // gpValue (finite number 0..maxLootGpValue; int or double)
  final rawGp = decoded['gpValue'];
  if (rawGp is! num || !rawGp.isFinite) {
    return const PartyLootRefused(
      field: 'gpValue',
      reason: 'must be a finite number',
    );
  }
  final gpValue = rawGp.toDouble();
  if (gpValue < PartyLootLimits.minLootGpValue ||
      gpValue > PartyLootLimits.maxLootGpValue) {
    return const PartyLootRefused(
      field: 'gpValue',
      reason:
          'must be between ${PartyLootLimits.minLootGpValue} and ${PartyLootLimits.maxLootGpValue}',
    );
  }

  // description (optional)
  String? description;
  if (decoded.containsKey('description')) {
    final rawDesc = decoded['description'];
    if (rawDesc is! String ||
        rawDesc.isEmpty ||
        rawDesc.length > PartyLootLimits.maxLootDescriptionLength) {
      return const PartyLootRefused(
        field: 'description',
        reason:
            'must be a non-empty String of at most ${PartyLootLimits.maxLootDescriptionLength} chars',
      );
    }
    description = rawDesc;
  }

  // claimedByPlayer (optional trimmed)
  String? claimedByPlayer;
  if (decoded.containsKey('claimedByPlayer')) {
    final rawClaimed = decoded['claimedByPlayer'];
    if (rawClaimed is! String ||
        rawClaimed.isEmpty ||
        rawClaimed != rawClaimed.trim() ||
        rawClaimed.length > PartyLootLimits.maxLootPlayerNameLength) {
      return const PartyLootRefused(
        field: 'claimedByPlayer',
        reason:
            'must be a non-empty trimmed String of at most ${PartyLootLimits.maxLootPlayerNameLength} chars',
      );
    }
    claimedByPlayer = rawClaimed;
  }

  // booleans
  final rawIdentified = decoded['isIdentified'];
  if (rawIdentified is! bool) {
    return const PartyLootRefused(field: 'isIdentified', reason: 'must be a bool');
  }
  final rawReqAttune = decoded['requiresAttunement'];
  if (rawReqAttune is! bool) {
    return const PartyLootRefused(
      field: 'requiresAttunement',
      reason: 'must be a bool',
    );
  }
  final rawAttuned = decoded['isAttuned'];
  if (rawAttuned is! bool) {
    return const PartyLootRefused(field: 'isAttuned', reason: 'must be a bool');
  }
  if (rawAttuned && !rawReqAttune) {
    return const PartyLootRefused(
      field: 'isAttuned',
      reason: 'cannot be true when requiresAttunement is false',
    );
  }
  final rawArchived = decoded['isArchived'];
  if (rawArchived is! bool) {
    return const PartyLootRefused(field: 'isArchived', reason: 'must be a bool');
  }

  // archivedBy (optional trimmed, only if isArchived)
  String? archivedBy;
  if (decoded.containsKey('archivedBy')) {
    if (!rawArchived) {
      return const PartyLootRefused(
        field: 'archivedBy',
        reason: 'only allowed when isArchived is true',
      );
    }
    final rawArchivedBy = decoded['archivedBy'];
    if (rawArchivedBy is! String ||
        rawArchivedBy.isEmpty ||
        rawArchivedBy != rawArchivedBy.trim() ||
        rawArchivedBy.length > PartyLootLimits.maxLootPlayerNameLength) {
      return const PartyLootRefused(
        field: 'archivedBy',
        reason:
            'must be a non-empty trimmed String of at most ${PartyLootLimits.maxLootPlayerNameLength} chars',
      );
    }
    archivedBy = rawArchivedBy;
  }

  // archivedAt (optional ISO date, only if isArchived)
  DateTime? archivedAt;
  if (decoded.containsKey('archivedAt')) {
    if (!rawArchived) {
      return const PartyLootRefused(
        field: 'archivedAt',
        reason: 'only allowed when isArchived is true',
      );
    }
    final parsed = _parseStrictDate(decoded['archivedAt'], 'archivedAt');
    if (parsed is PartyLootRefused) return parsed;
    archivedAt = parsed as DateTime;
  }

  // sourceTableOrMonster (optional trimmed)
  String? sourceTableOrMonster;
  if (decoded.containsKey('sourceTableOrMonster')) {
    final rawSource = decoded['sourceTableOrMonster'];
    if (rawSource is! String ||
        rawSource.isEmpty ||
        rawSource != rawSource.trim() ||
        rawSource.length > PartyLootLimits.maxLootSourceLength) {
      return const PartyLootRefused(
        field: 'sourceTableOrMonster',
        reason:
            'must be a non-empty trimmed String of at most ${PartyLootLimits.maxLootSourceLength} chars',
      );
    }
    sourceTableOrMonster = rawSource;
  }

  // createdAt & expiresAt (required ISO dates)
  final createdAt = _parseStrictDate(decoded['createdAt'], 'createdAt');
  if (createdAt is PartyLootRefused) return createdAt;
  final expiresAt = _parseStrictDate(decoded['expiresAt'], 'expiresAt');
  if (expiresAt is PartyLootRefused) return expiresAt;

  return PartyLootAccepted(
    PartyLootItem(
      id: rawId,
      name: rawName,
      category: rawCategory,
      count: count,
      gpValue: gpValue,
      description: description,
      claimedByPlayer: claimedByPlayer,
      isIdentified: rawIdentified,
      requiresAttunement: rawReqAttune,
      isAttuned: rawAttuned,
      isArchived: rawArchived,
      archivedBy: archivedBy,
      archivedAt: archivedAt,
      sourceTableOrMonster: sourceTableOrMonster,
      createdAt: createdAt as DateTime,
      expiresAt: expiresAt as DateTime,
    ),
  );
}

Object _parseStrictDate(Object? raw, String field) {
  if (raw is! String ||
      raw.isEmpty ||
      raw.length > PartyLootLimits.maxLootDateLength) {
    return PartyLootRefused(
      field: field,
      reason:
          'must be a non-empty String of at most ${PartyLootLimits.maxLootDateLength} chars',
    );
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    return PartyLootRefused(field: field, reason: 'unreadable ISO-8601 date');
  }
  return parsed;
}

/// Adapts [checkLootItem] to the pure application [LootCheckOutcome] contract.
LootCheckOutcome checkLootItemForWriter({
  required String lootId,
  required String itemJson,
}) {
  final result = checkLootItem(lootId: lootId, itemJson: itemJson);
  return switch (result) {
    PartyLootAccepted(:final item) => (
        item: item,
        refusedField: null,
        refusedReason: null,
      ),
    PartyLootRefused(:final field, :final reason) => (
        item: null,
        refusedField: field,
        refusedReason: reason,
      ),
  };
}
