import 'dart:convert';
import 'package:meta/meta.dart';
import '../dtos/character_telemetry_dto.dart';
import 'character_status_limits.dart';

/// Result of validating a synced party character status payload.
@immutable
sealed class CharacterStatusCheckResult {
  const CharacterStatusCheckResult();
}

@immutable
final class CharacterStatusAccepted extends CharacterStatusCheckResult {
  final CharacterTelemetryDto dto;

  const CharacterStatusAccepted(this.dto);
}

@immutable
final class CharacterStatusRefused extends CharacterStatusCheckResult {
  final String field;
  final String reason;

  const CharacterStatusRefused({
    required this.field,
    required this.reason,
  });

  @override
  String toString() => 'CharacterStatusRefused(field: $field, reason: $reason)';
}

const Set<String> _allowedStatusKeys = {
  'id',
  'n',
  'name',
  'sp',
  'bg',
  'cl',
  'hp',
  'mhp',
  'thp',
  'ac',
  'spd',
  'lvl',
  'pp',
  'exh',
  'dss',
  'dsf',
  're',
  'cnd',
  'ft',
  'eq',
  'ss',
};

const Set<String> _allowedClassEntryKeys = {'c', 'l', 'sc'};

/// Encodes a [CharacterTelemetryDto] for synced campaign `partyStatus`.
///
/// Omits `ts` (causality is carried by the CRDT HLC) and strips any
/// `unparsedPayload` keys.
String encodeCharacterStatus(CharacterTelemetryDto dto) {
  final map = Map<String, Object?>.from(dto.toMap());
  map.remove('ts');
  for (final extraKey in dto.unparsedPayload.keys) {
    map.remove(extraKey);
  }
  return jsonEncode(map);
}

/// Strictly validates a raw synced character status JSON string.
///
/// Builds the accepted [CharacterTelemetryDto] with its constructor (never
/// `fromMap`) and refuses any missing, extra, out-of-range, or mistyped field.
CharacterStatusCheckResult checkCharacterStatus({
  required String characterSlug,
  required String statusJson,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(statusJson);
  } catch (_) {
    return const CharacterStatusRefused(
      field: 'root',
      reason: 'invalid JSON',
    );
  }
  if (decoded is! Map) {
    return const CharacterStatusRefused(
      field: 'root',
      reason: 'expected a JSON object',
    );
  }

  for (final key in decoded.keys) {
    if (key is! String) {
      return const CharacterStatusRefused(
        field: 'root',
        reason: 'non-string key in JSON object',
      );
    }
    if (!_allowedStatusKeys.contains(key)) {
      return CharacterStatusRefused(
        field: key,
        reason: 'unexpected key',
      );
    }
  }

  // id
  final rawId = decoded['id'];
  if (rawId is! String || rawId != characterSlug) {
    return const CharacterStatusRefused(
      field: 'id',
      reason: 'must be a String equal to characterSlug',
    );
  }

  // n and name
  final rawN = decoded['n'];
  if (rawN is! String ||
      rawN.isEmpty ||
      rawN != rawN.trim() ||
      rawN.length > CharacterStatusLimits.maxStatusNameLength) {
    return const CharacterStatusRefused(
      field: 'n',
      reason:
          'must be a trimmed String of 1 to ${CharacterStatusLimits.maxStatusNameLength} chars',
    );
  }
  final rawName = decoded['name'];
  if (rawName is! String || rawName != rawN) {
    return const CharacterStatusRefused(
      field: 'name',
      reason: 'must be a String equal to n',
    );
  }

  // sp
  final rawSp = decoded['sp'];
  if (rawSp is! String ||
      rawSp.length > CharacterStatusLimits.maxStatusStringFieldLength) {
    return const CharacterStatusRefused(
      field: 'sp',
      reason:
          'must be a String of at most ${CharacterStatusLimits.maxStatusStringFieldLength} chars',
    );
  }

  // bg (optional)
  String? backgroundSlug;
  if (decoded.containsKey('bg')) {
    final rawBg = decoded['bg'];
    if (rawBg is! String ||
        rawBg.isEmpty ||
        rawBg.length > CharacterStatusLimits.maxStatusStringFieldLength) {
      return const CharacterStatusRefused(
        field: 'bg',
        reason:
            'must be a non-empty String of at most ${CharacterStatusLimits.maxStatusStringFieldLength} chars',
      );
    }
    backgroundSlug = rawBg;
  }

  // cl
  final rawCl = decoded['cl'];
  if (rawCl is! List ||
      rawCl.length > CharacterStatusLimits.maxStatusClassEntries) {
    return const CharacterStatusRefused(
      field: 'cl',
      reason:
          'must be a List of at most ${CharacterStatusLimits.maxStatusClassEntries} entries',
    );
  }
  final classPointers = <ClassLevelPointerDto>[];
  for (final item in rawCl) {
    if (item is! Map) {
      return const CharacterStatusRefused(
        field: 'cl',
        reason: 'class entry must be a Map',
      );
    }
    for (final k in item.keys) {
      if (k is! String || !_allowedClassEntryKeys.contains(k)) {
        return const CharacterStatusRefused(
          field: 'cl',
          reason: 'unexpected key in class entry',
        );
      }
    }
    final rawClassSlug = item['c'];
    if (rawClassSlug is! String ||
        rawClassSlug.isEmpty ||
        rawClassSlug.length >
            CharacterStatusLimits.maxStatusStringFieldLength) {
      return const CharacterStatusRefused(
        field: 'cl',
        reason: 'class entry c must be a non-empty String of at most 128 chars',
      );
    }
    final rawClassLevel = item['l'];
    if (!_isStrictIntInRange(
      rawClassLevel,
      CharacterStatusLimits.minLevel,
      CharacterStatusLimits.maxLevel,
    )) {
      return const CharacterStatusRefused(
        field: 'cl',
        reason: 'class entry l must be an int from 1 to 20',
      );
    }
    String? subclassSlug;
    if (item.containsKey('sc')) {
      final rawSc = item['sc'];
      if (rawSc is! String ||
          rawSc.isEmpty ||
          rawSc.length > CharacterStatusLimits.maxStatusStringFieldLength) {
        return const CharacterStatusRefused(
          field: 'cl',
          reason:
              'class entry sc must be a non-empty String of at most 128 chars',
        );
      }
      subclassSlug = rawSc;
    }
    classPointers.add(
      ClassLevelPointerDto(
        classSlug: rawClassSlug,
        subclassSlug: subclassSlug,
        level: rawClassLevel as int,
      ),
    );
  }

  // Required int fields
  final hp = _checkIntField(
    decoded,
    'hp',
    CharacterStatusLimits.minHp,
    CharacterStatusLimits.maxHp,
  );
  if (hp is CharacterStatusRefused) return hp;

  final mhp = _checkIntField(
    decoded,
    'mhp',
    CharacterStatusLimits.minMaxHp,
    CharacterStatusLimits.maxMaxHp,
  );
  if (mhp is CharacterStatusRefused) return mhp;

  final thp = _checkIntField(
    decoded,
    'thp',
    CharacterStatusLimits.minTempHp,
    CharacterStatusLimits.maxTempHp,
  );
  if (thp is CharacterStatusRefused) return thp;

  final ac = _checkIntField(
    decoded,
    'ac',
    CharacterStatusLimits.minAc,
    CharacterStatusLimits.maxAc,
  );
  if (ac is CharacterStatusRefused) return ac;

  int? speed;
  if (decoded.containsKey('spd')) {
    final spd = _checkIntField(
      decoded,
      'spd',
      CharacterStatusLimits.minSpeed,
      CharacterStatusLimits.maxSpeed,
    );
    if (spd is CharacterStatusRefused) return spd;
    speed = spd as int;
  }

  final lvl = _checkIntField(
    decoded,
    'lvl',
    CharacterStatusLimits.minLevel,
    CharacterStatusLimits.maxLevel,
  );
  if (lvl is CharacterStatusRefused) return lvl;

  final pp = _checkIntField(
    decoded,
    'pp',
    CharacterStatusLimits.minPassivePerception,
    CharacterStatusLimits.maxPassivePerception,
  );
  if (pp is CharacterStatusRefused) return pp;

  final exh = _checkIntField(
    decoded,
    'exh',
    CharacterStatusLimits.minExhaustion,
    CharacterStatusLimits.maxExhaustion,
  );
  if (exh is CharacterStatusRefused) return exh;

  final dss = _checkIntField(
    decoded,
    'dss',
    CharacterStatusLimits.minDeathSaves,
    CharacterStatusLimits.maxDeathSaves,
  );
  if (dss is CharacterStatusRefused) return dss;

  final dsf = _checkIntField(
    decoded,
    'dsf',
    CharacterStatusLimits.minDeathSaves,
    CharacterStatusLimits.maxDeathSaves,
  );
  if (dsf is CharacterStatusRefused) return dsf;

  // re
  final rawRe = decoded['re'];
  if (rawRe is! String ||
      rawRe.isEmpty ||
      rawRe.length > CharacterStatusLimits.maxStatusRulesEditionLength) {
    return const CharacterStatusRefused(
      field: 're',
      reason:
          'must be a non-empty String of at most ${CharacterStatusLimits.maxStatusRulesEditionLength} chars',
    );
  }

  // Optional trimmed string lists: cnd, ft, eq
  final cnd = _checkOptionalStringList(
    decoded,
    'cnd',
    CharacterStatusLimits.maxStatusConditions,
  );
  if (cnd is CharacterStatusRefused) return cnd;

  final ft = _checkOptionalStringList(
    decoded,
    'ft',
    CharacterStatusLimits.maxStatusFeats,
  );
  if (ft is CharacterStatusRefused) return ft;

  final eq = _checkOptionalStringList(
    decoded,
    'eq',
    CharacterStatusLimits.maxStatusEquipped,
  );
  if (eq is CharacterStatusRefused) return eq;

  // Optional spell slots map: ss
  final spellSlots = <String, int>{};
  if (decoded.containsKey('ss')) {
    final rawSs = decoded['ss'];
    if (rawSs is! Map ||
        rawSs.isEmpty ||
        rawSs.length > CharacterStatusLimits.maxStatusSpellSlotKeys) {
      return const CharacterStatusRefused(
        field: 'ss',
        reason:
            'must be a non-empty Map of at most ${CharacterStatusLimits.maxStatusSpellSlotKeys} entries',
      );
    }
    for (final entry in rawSs.entries) {
      final k = entry.key;
      final v = entry.value;
      if (k is! String ||
          k.isEmpty ||
          k.length > CharacterStatusLimits.maxStatusStringFieldLength) {
        return const CharacterStatusRefused(
          field: 'ss',
          reason: 'spell slot key must be a non-empty String of at most 128 chars',
        );
      }
      if (!_isStrictIntInRange(
        v,
        CharacterStatusLimits.minSpellSlotValue,
        CharacterStatusLimits.maxSpellSlotValue,
      )) {
        return const CharacterStatusRefused(
          field: 'ss',
          reason:
              'spell slot value must be an int from ${CharacterStatusLimits.minSpellSlotValue} to ${CharacterStatusLimits.maxSpellSlotValue}',
        );
      }
      spellSlots[k] = v as int;
    }
  }

  return CharacterStatusAccepted(
    CharacterTelemetryDto(
      id: rawId,
      name: rawN,
      speciesSlug: rawSp,
      backgroundSlug: backgroundSlug,
      classPointers: classPointers,
      currentHp: hp as int,
      maxHp: mhp as int,
      tempHp: thp as int,
      armorClass: ac as int,
      speed: speed,
      level: lvl as int,
      passivePerception: pp as int,
      exhaustionLevel: exh as int,
      deathSaveSuccesses: dss as int,
      deathSaveFailures: dsf as int,
      conditions: cnd as List<String>,
      spellSlots: spellSlots,
      featSlugs: ft as List<String>,
      equippedItemSlugs: eq as List<String>,
      rulesEdition: rawRe,
      timestamp: 0,
    ),
  );
}

bool _isStrictIntInRange(Object? value, int min, int max) {
  if (value is! int) return false;
  return value >= min && value <= max;
}

Object _checkIntField(Map<Object?, Object?> map, String key, int min, int max) {
  if (!map.containsKey(key)) {
    return CharacterStatusRefused(field: key, reason: 'missing required key');
  }
  final value = map[key];
  if (!_isStrictIntInRange(value, min, max)) {
    return CharacterStatusRefused(
      field: key,
      reason: 'must be an int from $min to $max',
    );
  }
  return value as int;
}

Object _checkOptionalStringList(
  Map<Object?, Object?> map,
  String key,
  int maxItems,
) {
  if (!map.containsKey(key)) {
    return const <String>[];
  }
  final raw = map[key];
  if (raw is! List || raw.isEmpty || raw.length > maxItems) {
    return CharacterStatusRefused(
      field: key,
      reason: 'must be a non-empty List of at most $maxItems items',
    );
  }
  final result = <String>[];
  for (final item in raw) {
    if (item is! String ||
        item.isEmpty ||
        item != item.trim() ||
        item.length > CharacterStatusLimits.maxStatusStringFieldLength) {
      return CharacterStatusRefused(
        field: key,
        reason:
            'items must be non-empty trimmed Strings of at most ${CharacterStatusLimits.maxStatusStringFieldLength} chars',
      );
    }
    result.add(item);
  }
  return result;
}
