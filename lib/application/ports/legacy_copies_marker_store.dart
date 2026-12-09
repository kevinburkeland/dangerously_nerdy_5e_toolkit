/// Device-local marker store tracking rooms whose one-time legacy Firestore
/// vault/event import (and DM cleanup, when applicable) has completed on this device.
///
/// Stored only on the local device; never synced over P2P or written to Firestore.
abstract interface class ILegacyCopiesMarkerStore {
  Future<bool> isDone(String roomCode);
  Future<void> markDone(String roomCode);
}
