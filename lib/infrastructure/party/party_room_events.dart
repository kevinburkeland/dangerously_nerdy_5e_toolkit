class ClaimConflictEvent {
  final String roomCode;
  final String lootId;
  final String itemName;
  final String winnerPlayer;
  final String attemptedPlayer;

  const ClaimConflictEvent({
    required this.roomCode,
    required this.lootId,
    required this.itemName,
    required this.winnerPlayer,
    required this.attemptedPlayer,
  });
}

class PurseOverdraftEvent {
  final String roomCode;
  final String denomination;
  final int requestedDeduct;
  final int previousBalance;
  final String playerName;

  const PurseOverdraftEvent({
    required this.roomCode,
    required this.denomination,
    required this.requestedDeduct,
    required this.previousBalance,
    required this.playerName,
  });
}

/// Outbox item for queuing offline sync operations
class PartyOutboxAction {
  final String id;
  final String roomCode;
  final String actionType;
  final Map<String, dynamic> payload;
  final DateTime timestamp;
  int retryCount;

  PartyOutboxAction({
    required this.id,
    required this.roomCode,
    required this.actionType,
    required this.payload,
    required this.timestamp,
    this.retryCount = 0,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'roomCode': roomCode,
        'actionType': actionType,
        'payload': payload,
        'timestamp': timestamp.toIso8601String(),
        'retryCount': retryCount,
      };

  factory PartyOutboxAction.fromMap(Map<String, Object?> map) =>
      PartyOutboxAction(
        id: map['id'] as String? ?? '',
        roomCode: map['roomCode'] as String? ?? '',
        actionType: map['actionType'] as String? ?? '',
        payload: Map<String, dynamic>.from(map['payload'] as Map? ?? {}),
        timestamp: map['timestamp'] != null
            ? DateTime.tryParse(map['timestamp'] as String) ?? DateTime.now()
            : DateTime.now(),
        retryCount: (map['retryCount'] as num?)?.toInt() ?? 0,
      );
}
