import 'dart:convert';
import 'package:vtt_engine_core/ports/i_character_repository.dart';
import '../../domain/models/characters/srd_equipment_library.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import '../services/logging_service.dart';
import '../persistence/app_database_service.dart';
import '../persistence/character_roster_store.dart';
import '../../application/rules/character_reparse_engine.dart';
import '../dtos/character_dto.dart';

/// Concrete infrastructure adapter implementing [ICharacterRepository]
/// using IndexedDB / Hive ([AppDatabaseService]) with fallback to SharedPreferences.
class LocalCharacterRepository implements ICharacterRepository<Character> {
  final AppDatabaseService _db;

  LocalCharacterRepository({AppDatabaseService? db})
      : _db = db ?? AppDatabaseService.instance;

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
                CharacterDto.fromMap(map).toDomain(),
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
        'Failed to load characters from repository: $e',
        e,
      );
    }
    return <Character>[];
  }

  Future<List<Object?>> _loadRawPersistedRoster() async =>
      (await CharacterRosterStore.loadRawRoster(_db)).items;

  bool _isRecordMalformed(Object? item) {
    try {
      final map = Map<String, dynamic>.from(
        item is Map ? item : json.decode(item.toString()) as Map,
      );
      CharacterDto.fromMap(map).toDomain();
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<void> _writeRawRosterToDisk(List<Object?> rawList) async {
    await CharacterRosterStore.writeRawRoster(
      _db,
      rawList,
      mirrorToSharedPrefs: false,
    );
  }

  @override
  Future<Character?> getCharacter(String id) async {
    final roster = await loadCharacters();
    for (final c in roster) {
      if (c.id.slug == id) return c;
    }
    return null;
  }

  @override
  Future<List<Character>> getCharactersByIds(List<String> ids) async {
    if (ids.isEmpty) return <Character>[];
    final all = await loadCharacters();
    final map = {for (final c in all) c.id.slug: c};
    return ids.map((id) => map[id]).whereType<Character>().toList();
  }

  /// Saves the character roster to disk while preserving any unparsed/rejected records.
  @override
  Future<void> saveRoster(List<Character> roster) async {
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = await _loadRawPersistedRoster();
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
        ...roster.map((c) => CharacterDto.fromDomain(c).toMap()),
        ...preservedMalformed,
      ];

      await _writeRawRosterToDisk(listMaps);
    });
  }

  /// Saves or updates a single character in place without deleting unparsed records.
  @override
  Future<void> saveCharacter(Character character) async {
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = await _loadRawPersistedRoster();
      final targetIndex =
          CharacterRosterStore.indexOfSlug(rawRoster, character.id.slug, fallbackName: character.name);

      final charMap = CharacterDto.fromDomain(character).toMap();
      if (targetIndex >= 0) {
        rawRoster[targetIndex] = charMap;
      } else {
        rawRoster.add(charMap);
      }

      await _writeRawRosterToDisk(rawRoster);
    });
  }

  /// Saves multiple characters in place without deleting unparsed records.
  @override
  Future<void> saveCharacters(List<Character> characters) async {
    if (characters.isEmpty) return;
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = await _loadRawPersistedRoster();
      for (final char in characters) {
        final targetIndex =
            CharacterRosterStore.indexOfSlug(rawRoster, char.id.slug, fallbackName: char.name);
        final charMap = CharacterDto.fromDomain(char).toMap();
        if (targetIndex >= 0) {
          rawRoster[targetIndex] = charMap;
        } else {
          rawRoster.add(charMap);
        }
      }

      await _writeRawRosterToDisk(rawRoster);
    });
  }

  /// Deletes a character by id/slug from the raw roster.
  @override
  Future<void> deleteCharacter(String characterId) async {
    await CharacterRosterStore.enqueueWrite(() async {
      final rawRoster = await _loadRawPersistedRoster();
      rawRoster.removeWhere((item) {
        final slug = CharacterRosterStore.extractIdSlug(item);
        return slug != null && slug.isNotEmpty && slug == characterId;
      });
      await _writeRawRosterToDisk(rawRoster);
    });
  }

  @override
  Future<String?> loadActiveCharacterId() =>
      CharacterRosterStore.loadActiveCharacterId(_db);

  @override
  Future<void> saveActiveCharacterId(String id) =>
      CharacterRosterStore.saveActiveCharacterId(
        _db,
        id,
        mirrorToSharedPrefs: false,
      );

  @override
  Future<void> clearActiveCharacterId() =>
      CharacterRosterStore.clearActiveCharacterId(
        _db,
        mirrorToSharedPrefs: false,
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
