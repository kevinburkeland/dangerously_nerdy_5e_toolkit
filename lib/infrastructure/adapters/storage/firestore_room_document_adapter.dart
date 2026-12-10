import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../application/services/room_document_port.dart';
import '../../migration/party_ledger_legacy_import.dart';
import '../../services/logging_service.dart';
import '../../party/party_room_service.dart';
import '../../../domain/utils/crypto_utils.dart';

/// Builds the fresh host proof payload containing [hostKey] and the server timestamp sentinel.
Map<String, dynamic> buildHostProofPayload(String hostKey) {
  final cleanKey = CryptoUtils.extractHostKey(hostKey);
  return <String, dynamic>{
    'hostKey': cleanKey,
    'at': FieldValue.serverTimestamp(),
  };
}

/// Concrete Firestore implementation of [IRoomDocumentPort].
class FirestoreRoomDocumentAdapter implements IRoomDocumentPort {
  /// Maximum number of legacy subcollection document deletes committed in one
  /// host-proven write batch (verified against Firestore emulator rules in Step 4).
  static const int maxLegacyDeleteBatchSize = 400;

  final FirebaseFirestore? _firestore;

  const FirestoreRoomDocumentAdapter({this._firestore});

  FirebaseFirestore get _effectiveFirestore =>
      _firestore ?? FirebaseFirestore.instance;

  @override
  Future<void> createRoom({
    required String roomCode,
    required Map<String, dynamic> data,
  }) async {
    final clean = roomCode.trim().toUpperCase();
    final docRef = _effectiveFirestore.collection('rooms').doc(clean);

    await _effectiveFirestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (snap.exists) {
        throw RoomAlreadyExistsException('room code already in use: $clean');
      }
      tx.set(docRef, data);
    });
  }

  @override
  Future<RoomDeleteOutcome> deleteRoomWithHostProof({
    required String roomCode,
    String? hostKey,
  }) async {
    final clean = roomCode.trim().toUpperCase();
    final roomRef = _effectiveFirestore.collection('rooms').doc(clean);
    final proofRef = roomRef.collection('hostProof').doc('current');

    RoomDeletePlan? executedPlan;

    try {
      final outcome = await _effectiveFirestore.runTransaction<RoomDeleteOutcome>((tx) async {
        final snap = await tx.get(roomRef);
        final existingData = snap.exists ? snap.data() : null;
        final plan = planRoomDelete(existingData, hostKey);
        executedPlan = plan;

        switch (plan) {
          case RoomDeletePlan.none:
            return RoomDeleteOutcome.alreadyGone;
          case RoomDeletePlan.plainDelete:
            tx.delete(roomRef);
            return RoomDeleteOutcome.deleted;
          case RoomDeletePlan.proofAndDelete:
            tx.set(proofRef, buildHostProofPayload(hostKey!));
            tx.delete(roomRef);
            return RoomDeleteOutcome.deleted;
          case RoomDeletePlan.unauthorized:
            throw UnauthorizedHostActionException(
              'DM passkey is required to delete hosted room $clean.',
            );
        }
      });

      if (executedPlan == RoomDeletePlan.proofAndDelete) {
        try {
          await proofRef.delete();
        } catch (e, st) {
          LoggingService().logNonFatal(
            e,
            st,
            reason: 'Failed to clean up host proof document after room delete for $clean',
          );
        }
      }

      return outcome;
    } on UnauthorizedHostActionException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw UnauthorizedHostActionException(
            'Server denied room deletion: invalid host proof or insufficient capability.');
      }
      rethrow;
    }
  }

  @override
  Future<void> touchRoomLease({
    required String roomCode,
    required Map<String, dynamic> data,
    bool createIfAbsent = false,
  }) async {
    final clean = roomCode.trim().toUpperCase();
    final docRef = _effectiveFirestore.collection('rooms').doc(clean);

    final snap = await docRef.get();
    if (!snap.exists) {
      if (createIfAbsent) {
        await docRef.set(data);
      }
      return;
    }

    final existing = snap.data();
    final updateData = Map<String, dynamic>.from(data);

    // Invariant: Never add hostKeyHash to an existing document that has none
    // and never alter hostKeyHash on an existing document.
    updateData.remove('hostKeyHash');

    // Invariant (H7): Never overwrite campaignName on an existing document.
    updateData.remove('campaignName');

    // Invariant: Identity fields can only be set from absent to present once;
    // do not touch them if already set.
    if (existing?['campaignId'] != null &&
        (existing!['campaignId'] as String).isNotEmpty) {
      updateData.remove('campaignId');
    }
    if (existing?['rulesetId'] != null &&
        (existing!['rulesetId'] as String).isNotEmpty) {
      updateData.remove('rulesetId');
    }

    if (updateData.isNotEmpty) {
      await docRef.update(updateData);
    }
  }

  @override
  Future<Map<String, dynamic>?> getRoomDocument({
    required String roomCode,
  }) async {
    if (_firestore == null && Firebase.apps.isEmpty) {
      return null;
    }
    final clean = roomCode.trim().toUpperCase();
    final docRef = _effectiveFirestore.collection('rooms').doc(clean);
    final snap = await docRef.get();
    if (!snap.exists) return null;
    return snap.data();
  }

  @override
  Future<RoomDocumentLookupResult> lookupRoomDocument({
    required String roomCode,
  }) async {
    if (_firestore == null && Firebase.apps.isEmpty) {
      throw StateError(
        'Cannot look up room document for $roomCode: Firebase is not initialised.',
      );
    }
    final clean = roomCode.trim().toUpperCase();
    final docRef = _effectiveFirestore.collection('rooms').doc(clean);
    final snap = await docRef.get();
    if (!snap.exists) {
      return const RoomDocumentLookupResult.confirmedGone();
    }
    return RoomDocumentLookupResult.found(snap.data() ?? const {});
  }

  @override
  Future<List<Map<String, dynamic>>> getLegacyLootDocuments({
    required String roomCode,
  }) async {
    if (_firestore == null && Firebase.apps.isEmpty) {
      return const [];
    }
    final clean = roomCode.trim().toUpperCase();
    final snap = await _effectiveFirestore
        .collection('rooms')
        .doc(clean)
        .collection('loot')
        .get();
    return snap.docs.map((d) => Map<String, dynamic>.from(d.data())).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> getLegacyEventDocuments({
    required String roomCode,
    required int limit,
  }) async {
    if (_firestore == null && Firebase.apps.isEmpty) {
      return const [];
    }
    final clean = roomCode.trim().toUpperCase();
    final snap = await _effectiveFirestore
        .collection('rooms')
        .doc(clean)
        .collection('events')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((d) => Map<String, dynamic>.from(d.data())).toList();
  }

  Future<List<DocumentReference<Object?>>> _collectAllDocRefs(
    CollectionReference<Object?> col,
  ) async {
    final refs = <DocumentReference<Object?>>[];
    DocumentSnapshot<Object?>? lastDoc;
    while (true) {
      var query = col
          .orderBy(FieldPath.documentId)
          .limit(maxLegacyDeleteBatchSize);
      if (lastDoc != null) {
        query = query.startAfterDocument(lastDoc);
      }
      final snap = await query.get();
      if (snap.docs.isEmpty) break;
      for (final d in snap.docs) {
        refs.add(d.reference);
      }
      if (snap.docs.length < maxLegacyDeleteBatchSize) break;
      lastDoc = snap.docs.last;
    }
    return refs;
  }

  @override
  Future<LegacyCopiesDeleteResult> deleteLegacyRoomCopies({
    required String roomCode,
    required String hostKey,
  }) async {
    if (_firestore == null && Firebase.apps.isEmpty) {
      return const LegacyCopiesDeleteResult(
        deletedLoot: 0,
        deletedEvents: 0,
        removedRoomKeys: 0,
      );
    }
    final clean = roomCode.trim().toUpperCase();
    final roomRef = _effectiveFirestore.collection('rooms').doc(clean);
    final proofRef = roomRef.collection('hostProof').doc('current');

    try {
      final lootRefs = await _collectAllDocRefs(roomRef.collection('loot'));
      final eventRefs = await _collectAllDocRefs(roomRef.collection('events'));
      final allSubRefs = <DocumentReference<Object?>>[
        ...lootRefs,
        ...eventRefs,
      ];

      for (var i = 0; i < allSubRefs.length; i += maxLegacyDeleteBatchSize) {
        final end = (i + maxLegacyDeleteBatchSize < allSubRefs.length)
            ? i + maxLegacyDeleteBatchSize
            : allSubRefs.length;
        final chunk = allSubRefs.sublist(i, end);
        final batch = _effectiveFirestore.batch();
        batch.set(proofRef, buildHostProofPayload(hostKey));
        for (final ref in chunk) {
          batch.delete(ref);
        }
        await batch.commit();
      }

      var removedRoomKeys = 0;
      final roomSnap = await roomRef.get();
      if (roomSnap.exists && roomSnap.data() != null) {
        final data = roomSnap.data()!;
        final updates = <String, Object?>{};
        for (final key in PartyLedgerLegacyImport.legacyRoomDocKeys) {
          if (data.containsKey(key)) {
            updates[key] = FieldValue.delete();
          }
        }
        if (updates.isNotEmpty) {
          final batch = _effectiveFirestore.batch();
          batch.set(proofRef, buildHostProofPayload(hostKey));
          batch.update(roomRef, updates);
          await batch.commit();
          removedRoomKeys = updates.length;
        }
      }

      return LegacyCopiesDeleteResult(
        deletedLoot: lootRefs.length,
        deletedEvents: eventRefs.length,
        removedRoomKeys: removedRoomKeys,
      );
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw UnauthorizedHostActionException(
          'Server denied legacy copies cleanup for $clean: invalid host proof or rules not yet updated.',
        );
      }
      rethrow;
    }
  }
}
