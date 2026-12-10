/// Decision planned for a room deletion request.
enum RoomDeletePlan {
  none,
  plainDelete,
  proofAndDelete,
  unauthorized,
}

/// Final outcome of a room deletion operation.
enum RoomDeleteOutcome {
  deleted,
  alreadyGone,
}

/// Decides the deletion plan based on existing server room data and the provided host key.
///
/// Invariants:
/// - Absent room (`existingRoomData == null`): returns [RoomDeletePlan.none].
/// - Hostless room (`hostKeyHash` absent or `''`): returns [RoomDeletePlan.plainDelete].
/// - Hosted room (`hostKeyHash` non-empty):
///   - If [hostKey] is present and non-empty: returns [RoomDeletePlan.proofAndDelete].
///   - If [hostKey] is null or empty: returns [RoomDeletePlan.unauthorized].
RoomDeletePlan planRoomDelete(
  Map<String, dynamic>? existingRoomData,
  String? hostKey,
) {
  if (existingRoomData == null) {
    return RoomDeletePlan.none;
  }
  final rawHash = existingRoomData['hostKeyHash'];
  final hasHash = rawHash is String && rawHash.isNotEmpty;
  if (!hasHash) {
    return RoomDeletePlan.plainDelete;
  }
  final hasKey = hostKey != null && hostKey.isNotEmpty;
  if (!hasKey) {
    return RoomDeletePlan.unauthorized;
  }
  return RoomDeletePlan.proofAndDelete;
}

/// Counts returned by [IRoomDocumentPort.deleteLegacyRoomCopies].
class LegacyCopiesDeleteResult {
  final int deletedLoot;
  final int deletedEvents;
  final int removedRoomKeys;

  const LegacyCopiesDeleteResult({
    required this.deletedLoot,
    required this.deletedEvents,
    required this.removedRoomKeys,
  });
}

/// Abstract port defining room-document persistence operations
/// for lobby creation, lease renewals, and host-proven deletions.
abstract class IRoomDocumentPort {
  /// Writes a new room document. Fails (e.g. throws [RoomAlreadyExistsException])
  /// if a document for [roomCode] already exists in Firestore.
  Future<void> createRoom({
    required String roomCode,
    required Map<String, dynamic> data,
  });

  /// Deletes a room document in a transaction according to the room's server state.
  /// If the room is absent, writes nothing and returns [RoomDeleteOutcome.alreadyGone].
  /// If the room is hostless, performs a plain delete and returns [RoomDeleteOutcome.deleted].
  /// If the room is hosted and [hostKey] is provided, writes fresh host proof and deletes
  /// the room in the transaction, returning [RoomDeleteOutcome.deleted].
  /// Throws [UnauthorizedHostActionException] if the room is hosted and no key is given,
  /// or if server denies deletion.
  Future<RoomDeleteOutcome> deleteRoomWithHostProof({
    required String roomCode,
    String? hostKey,
  });

  /// Touches an existing room's lease fields (e.g. `lastUpdated`, `expiresAt`).
  /// If [createIfAbsent] is false, does nothing if the room document does not exist.
  /// If the existing room has no hostKeyHash, never adds one.
  Future<void> touchRoomLease({
    required String roomCode,
    required Map<String, dynamic> data,
    bool createIfAbsent = false,
  });

  /// Fetches an existing room's raw document map.
  /// Returns null if the room document does not exist.
  Future<Map<String, dynamic>?> getRoomDocument({
    required String roomCode,
  });

  /// Fetches a room document and distinguishes [RoomDocumentLookupResult.found]
  /// from [RoomDocumentLookupResult.confirmedGone].
  /// Throws when the backend cannot be checked (for example when Firebase is
  /// not initialised or a network/permission error occurs).
  Future<RoomDocumentLookupResult> lookupRoomDocument({
    required String roomCode,
  });

  /// Read-only legacy import helper: reads all raw documents under
  /// `rooms/{roomCode}/loot` from older app versions. Never writes.
  Future<List<Map<String, dynamic>>> getLegacyLootDocuments({
    required String roomCode,
  });

  /// Read-only legacy import helper: reads up to [limit] newest raw documents
  /// under `rooms/{roomCode}/events` from older app versions. Never writes.
  Future<List<Map<String, dynamic>>> getLegacyEventDocuments({
    required String roomCode,
    required int limit,
  });

  /// Deletes all legacy documents under `rooms/{roomCode}/loot` and
  /// `rooms/{roomCode}/events` and removes all legacy keys from the room
  /// document, writing a fresh host proof in every batch.
  /// Throws [UnauthorizedHostActionException] on permission denial.
  Future<LegacyCopiesDeleteResult> deleteLegacyRoomCopies({
    required String roomCode,
    required String hostKey,
  });
}

/// Outcome of [IRoomDocumentPort.lookupRoomDocument].
enum RoomDocumentLookupStatus { found, confirmedGone }

/// Result of reading a room document when callers need to distinguish a
/// confirmed-absent document from an unreachable backend.
class RoomDocumentLookupResult {
  final RoomDocumentLookupStatus status;
  final Map<String, dynamic>? data;

  const RoomDocumentLookupResult.found(Map<String, dynamic> this.data)
      : status = RoomDocumentLookupStatus.found;

  const RoomDocumentLookupResult.confirmedGone()
      : status = RoomDocumentLookupStatus.confirmedGone,
        data = null;

  bool get isFound => status == RoomDocumentLookupStatus.found;
  bool get isConfirmedGone => status == RoomDocumentLookupStatus.confirmedGone;
}

/// Thrown when an attempt is made to create a room whose code is already in use.
class RoomAlreadyExistsException implements Exception {
  final String message;

  RoomAlreadyExistsException([this.message = 'room code already in use']);

  @override
  String toString() => message;
}
