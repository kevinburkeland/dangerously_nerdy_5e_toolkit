import 'dart:convert';
import 'package:vtt_engine_core/ports/i_character_repository.dart';
import '../../domain/models/characters/srd_equipment_library.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import '../services/logging_service.dart';
import '../../application/rules/character_homebrew_validator.dart';
import '../../application/rules/character_reparse_engine.dart';
import 'app_database_service.dart';
import 'character_roster_store.dart';

/// Persistence service for saving, loading, and deleting characters in local storage.
/// Implements [ICharacterRepository] for domain port compatibility.
class CharacterPersistenceService implements ICharacterRepository<Character> {
  static final CharacterPersistenceService _instance =
      CharacterPersistenceService._internal();
  factory CharacterPersistenceService() => _instance;
  CharacterPersistenceService._internal();

  AppDatabaseService get _db => AppDatabaseService.instance;

  /// Loads all saved characters from local database.
  /// Automatically migrates legacy records from SharedPreferences if database is unseeded.
  @override
  Future<List<Character>> loadCharacters() async {
    try {
      final loaded = await CharacterRosterStore.loadRawRoster(_db);
      final items = loaded.items;
      if (items.isNotEmpty) {
        final roster = <Character>[];
        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          try {
            final map = Map<String, dynamic>.from(
              item is Map ? item : json.decode(item.toString()) as Map,
            );
            roster.add(
              SrdEquipmentLibrary.normalizeCharacterItemIds(
                Character.fromMap(map),
              ),
            );
          } catch (e) {
            final idField = item is Map ? item['id'] : null;
            final slug = idField is Map ? idField['slug'] : idField?.toString();
            final identifier =
                slug ?? (item is Map ? item['name'] : null) ?? 'index $i';
            LoggingService().logWarning(
              'Corrupt character record at $identifier could not be loaded: $e',
              e,
            );
          }
        }
        if (loaded.fromLegacyPrefs && roster.isNotEmpty) {
          await CharacterRosterStore.enqueueWrite(
            () => _writeRawRosterToDisk(items),
          );
        }
        return roster;
      }
    } catch (e) {
      LoggingService().logWarning(
        'Failed to load characters from persistence: $e',
        e,
      );
    }
    return <Character>[];
  }

  bool _isRecordMalformed(Object? item) {
    try {
      final map = Map<String, dynamic>.from(
        item is Map ? item : json.decode(item.toString()) as Map,
      );
      Character.fromMap(map);
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<void> _writeRawRosterToDisk(List<Object?> rawList) async {
    try {
      await CharacterRosterStore.writeRawRoster(
        _db,
        rawList,
        mirrorToSharedPrefs: true,
      );
    } catch (e) {
      LoggingService().logWarning(
        'Failed to save characters roster to persistence: $e',
        e,
      );
    }
  }

  /// Saves the complete character roster to local database and syncs to SharedPreferences for safety.
  /// Preserves any previously rejected/malformed raw records so an unrelated save cannot destroy data.
  @override
  Future<void> saveRoster(List<Character> roster) async {
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = (await CharacterRosterStore.loadRawRoster(_db)).items;
      final newSlugs = roster.map((c) => c.id.slug).toSet();

      final preservedMalformed = <Object?>[];
      for (final rawItem in rawRoster) {
        if (_isRecordMalformed(rawItem)) {
          final slug = CharacterRosterStore.extractIdSlug(rawItem);
          if (slug == null || slug.isEmpty || !newSlugs.contains(slug)) {
            preservedMalformed.add(rawItem);
          }
        }
      }

      final listMaps = <Object?>[
        ...roster.map((c) => c.toMap()),
        ...preservedMalformed,
      ];
      await _writeRawRosterToDisk(listMaps);
    });
  }

  /// Saves or updates a single character in the roster while preserving raw unparsed entries.
  @override
  Future<void> saveCharacter(Character character) async {
    var charToSave = character;
    if (charToSave.customProperties['usedHomebrew'] == null) {
      final deps =
          CharacterHomebrewValidator.collectHomebrewDependencies(charToSave);
      if (deps.isNotEmpty) {
        final updatedCp =
            Map<String, dynamic>.from(charToSave.customProperties);
        updatedCp['usedHomebrew'] = deps;
        charToSave = charToSave.copyWith(customProperties: updatedCp);
      }
    }

    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = (await CharacterRosterStore.loadRawRoster(_db)).items;
      final targetIndex =
          CharacterRosterStore.indexOfSlug(rawRoster, charToSave.id.slug, fallbackName: charToSave.name);

      final charMap = charToSave.toMap();
      if (targetIndex >= 0) {
        rawRoster[targetIndex] = charMap;
      } else {
        rawRoster.add(charMap);
      }

      await _writeRawRosterToDisk(rawRoster);
    });
  }

  /// Fetches characters matching the given IDs/slugs, preserving the order of the requested IDs.
  @override
  Future<List<Character>> getCharactersByIds(List<String> ids) async {
    if (ids.isEmpty) return <Character>[];
    final all = await loadCharacters();
    final map = {for (final c in all) c.id.slug: c};
    return ids.map((id) => map[id]).whereType<Character>().toList();
  }

  /// Fetches a single character by ID/slug, or null if not found.
  @override
  Future<Character?> getCharacter(String id) async {
    final list = await getCharactersByIds([id]);
    return list.firstOrNull;
  }

  /// Saves multiple characters to persistence in bulk while preserving raw unparsed entries.
  @override
  Future<void> saveCharacters(List<Character> characters) async {
    if (characters.isEmpty) return;
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = (await CharacterRosterStore.loadRawRoster(_db)).items;
      for (final charToSave in characters) {
        final targetIndex =
            CharacterRosterStore.indexOfSlug(rawRoster, charToSave.id.slug, fallbackName: charToSave.name);
        final charMap = charToSave.toMap();
        if (targetIndex >= 0) {
          rawRoster[targetIndex] = charMap;
        } else {
          rawRoster.add(charMap);
        }
      }
      await _writeRawRosterToDisk(rawRoster);
    });
  }

  /// Deletes a character by slug from the roster.
  @override
  Future<void> deleteCharacter(String characterSlug) async {
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = (await CharacterRosterStore.loadRawRoster(_db)).items;
      rawRoster.removeWhere((item) {
        final slug = CharacterRosterStore.extractIdSlug(item);
        return slug != null && slug.isNotEmpty && slug == characterSlug;
      });
      await _writeRawRosterToDisk(rawRoster);
    });
  }

  /// Loads the active character ID.
  @override
  Future<String?> loadActiveCharacterId() =>
      CharacterRosterStore.loadActiveCharacterId(_db);

  /// Saves the active character ID.
  @override
  Future<void> saveActiveCharacterId(String slug) =>
      CharacterRosterStore.saveActiveCharacterId(
        _db,
        slug,
        mirrorToSharedPrefs: true,
      );

  /// Clears the active character ID.
  @override
  Future<void> clearActiveCharacterId() =>
      CharacterRosterStore.clearActiveCharacterId(
        _db,
        mirrorToSharedPrefs: true,
      );

  /// Reparses and updates a single character against current compendiums and rules.
  @override
  Future<Character> reparseCharacter(Character character) async {
    final updated = CharacterReparseEngine.reparse(character);
    await saveCharacter(updated);
    return updated;
  }

  /// Reparses and updates all characters in the roster against current compendiums and rules.
  @override
  Future<List<Character>> reparseAllCharacters() async {
    final roster = await loadCharacters();
    final updatedRoster = <Character>[];
    for (final c in roster) {
      final updated = CharacterReparseEngine.reparse(c);
      updatedRoster.add(updated);
    }
    await saveRoster(updatedRoster);
    return updatedRoster;
  }
}
