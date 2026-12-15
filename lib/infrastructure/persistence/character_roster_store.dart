import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/logging_service.dart';
import 'app_database_service.dart';

/// Shared raw persistence store for the saved character roster and active
/// character selection.
///
/// Both [CharacterPersistenceService] and [LocalCharacterRepository] delegate
/// raw reads, writes, active-id access, and id-only matching to this store so
/// there is a single source of truth for storage keys, legacy SharedPreferences
/// migration, serialized read-modify-write ordering, and id-only record lookup.
class CharacterRosterStore {
  const CharacterRosterStore._();

  static const String kSavedRosterKey = 'saved_characters_roster_v1';
  static const String kActiveCharacterIdKey = 'saved_active_character_id_v1';

  /// Serializes all read-modify-write operations across both
  /// `CharacterPersistenceService` and `LocalCharacterRepository` so async
  /// legacy migration and Hive writes cannot interleave and drop updates.
  ///
  /// Uses a non-nullable list that drains to empty when idle so no `Future`
  /// from an earlier zone (such as Flutter's `testWidgets` `FakeAsync` zone)
  /// leaks across tests.
  static final List<Future<void>> _writeQueue = <Future<void>>[];

  static Future<T> enqueueWrite<T>(Future<T> Function() action) {
    final prev = _writeQueue.isEmpty ? null : _writeQueue.last;
    Future<T> run() async {
      if (prev != null) {
        await prev;
      }
      return action();
    }

    final result = run();
    final tail = result.then<void>((_) {}, onError: (_) {});
    _writeQueue.add(tail);
    tail.whenComplete(() {
      _writeQueue.remove(tail);
    });
    return result;
  }

  /// Extracts a raw record's character id slug using the exact same rule as
  /// `Character.fromMap` (used by both `CharacterPersistenceService` and
  /// `LocalCharacterRepository`):
  /// - `id.slug` when `id` is a `Map`
  /// - `id` when `id` is a non-empty `String`
  /// - `''` when `id` is absent or empty
  /// - `null` when [item] is not a `Map`
  ///
  /// Never falls back to `item['name']`.
  static String? extractIdSlug(Object? item) {
    if (item is! Map) return null;
    final idField = item['id'];
    if (idField is Map && idField['slug'] != null) {
      return idField['slug'].toString();
    }
    if (idField is String && idField.isNotEmpty) {
      return idField;
    }
    return '';
  }

  /// Finds the index of the first record in [rawRoster] whose id slug equals
  /// [slug]. Matches strictly by id, never by display name.
  static int indexOfSlug(
    List<Object?> rawRoster,
    String slug, {
    String? fallbackName,
  }) {
    if (slug.isEmpty) return -1;
    for (var i = 0; i < rawRoster.length; i++) {
      final existing = extractIdSlug(rawRoster[i]);
      if (existing == slug || (fallbackName != null && existing == fallbackName)) {
        return i;
      }
    }
    return -1;
  }

  /// Reads the raw roster from Hive, falling back to legacy SharedPreferences
  /// if the Hive roster key has never been written (`null`).
  static Future<({List<Object?> items, bool fromLegacyPrefs})> loadRawRoster(
    AppDatabaseService db,
  ) async {
    final raw = db.get(AppDatabaseService.boxCharacters, kSavedRosterKey);
    if (raw != null) {
      if (raw is List) {
        return (items: List<Object?>.from(raw), fromLegacyPrefs: false);
      }
      if (raw is String && raw.isNotEmpty) {
        try {
          final decoded = json.decode(raw);
          if (decoded is List) {
            return (
              items: List<Object?>.from(decoded),
              fromLegacyPrefs: false,
            );
          }
        } catch (e, st) {
          LoggingService().logNonFatal(
            e,
            st,
            reason:
                'Failed to JSON decode character roster raw string from database',
          );
        }
      }
      return (items: <Object?>[], fromLegacyPrefs: false);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final rosterJson = prefs.getString(kSavedRosterKey);
      if (rosterJson != null && rosterJson.isNotEmpty) {
        final decoded = json.decode(rosterJson);
        if (decoded is List) {
          return (
            items: List<Object?>.from(decoded),
            fromLegacyPrefs: true,
          );
        }
      }
    } catch (e, st) {
      if (LoggingService.installedSink != null) {
        LoggingService().logNonFatal(
          e,
          st,
          reason:
              'Failed to read legacy character roster from SharedPreferences',
        );
      }
    }

    return (items: <Object?>[], fromLegacyPrefs: false);
  }

  /// Writes [rawList] to Hive and optionally mirrors it to SharedPreferences.
  static Future<void> writeRawRoster(
    AppDatabaseService db,
    List<Object?> rawList, {
    required bool mirrorToSharedPrefs,
  }) async {
    await db.put(
      AppDatabaseService.boxCharacters,
      kSavedRosterKey,
      rawList,
    );

    if (mirrorToSharedPrefs) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final encoded = json.encode(rawList);
        await prefs.setString(kSavedRosterKey, encoded);
      } catch (e, st) {
        LoggingService().logNonFatal(
          e,
          st,
          reason: 'Failed to mirror character roster to SharedPreferences',
        );
      }
    }
  }

  static Future<String?> loadActiveCharacterId(AppDatabaseService db) async {
    try {
      final dbVal =
          db.get(AppDatabaseService.boxCharacters, kActiveCharacterIdKey);
      if (dbVal != null && dbVal.toString().isNotEmpty) {
        return dbVal.toString();
      }
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(kActiveCharacterIdKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveActiveCharacterId(
    AppDatabaseService db,
    String slug, {
    required bool mirrorToSharedPrefs,
  }) async {
    try {
      await db.put(
        AppDatabaseService.boxCharacters,
        kActiveCharacterIdKey,
        slug,
      );
      if (mirrorToSharedPrefs) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(kActiveCharacterIdKey, slug);
      }
    } catch (e, st) {
      LoggingService().logNonFatal(
        e,
        st,
        reason: 'Failed to save active character ID: $slug',
      );
    }
  }

  static Future<void> clearActiveCharacterId(
    AppDatabaseService db, {
    required bool mirrorToSharedPrefs,
  }) async {
    try {
      await db.delete(
        AppDatabaseService.boxCharacters,
        kActiveCharacterIdKey,
      );
      if (mirrorToSharedPrefs) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(kActiveCharacterIdKey);
      }
    } catch (e, st) {
      LoggingService().logNonFatal(
        e,
        st,
        reason: 'Failed to clear active character ID from persistence',
      );
    }
  }
}
