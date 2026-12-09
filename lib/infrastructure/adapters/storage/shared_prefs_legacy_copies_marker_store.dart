import 'package:shared_preferences/shared_preferences.dart';

import '../../../application/ports/legacy_copies_marker_store.dart';

/// SharedPreferences-backed device-local marker store for legacy Firestore copies.
class SharedPrefsLegacyCopiesMarkerStore implements ILegacyCopiesMarkerStore {
  static const String _keyPrefix = 'legacy_copies_done_';

  const SharedPrefsLegacyCopiesMarkerStore();

  String _keyFor(String roomCode) =>
      '$_keyPrefix${roomCode.trim().toUpperCase()}';

  @override
  Future<bool> isDone(String roomCode) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyFor(roomCode)) ?? false;
  }

  @override
  Future<void> markDone(String roomCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFor(roomCode), true);
  }
}
