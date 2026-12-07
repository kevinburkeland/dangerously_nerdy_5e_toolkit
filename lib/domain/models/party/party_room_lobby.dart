import 'package:meta/meta.dart';

/// Pure Firestore lobby record representing the room document at `/rooms/{roomCode}`.
///
/// Under Cold Iron Pass 7, the lobby is strictly a discovery, presence, and projection record.
/// Authoritative ledger state (party reserve, roster, member purses) is owned exclusively
/// by the CRDT [CampaignProfile].
@immutable
class PartyRoomLobby {
  final String roomCode;
  final String? campaignId;
  final String? rulesetId;
  final String campaignName;
  final String hostKeyHash;
  final List<String> activePlayers;
  final int version;
  final DateTime createdAt;
  final DateTime lastUpdated;
  final DateTime expiresAt;

  PartyRoomLobby({
    required this.roomCode,
    this.campaignId,
    this.rulesetId,
    required this.campaignName,
    required this.hostKeyHash,
    List<String> activePlayers = const [],
    this.version = 1,
    DateTime? createdAt,
    required this.lastUpdated,
    required this.expiresAt,
  })  : activePlayers = List<String>.unmodifiable(activePlayers),
        createdAt = createdAt ?? lastUpdated;

  PartyRoomLobby copyWith({
    String? roomCode,
    String? rulesetId,
    String? campaignName,
    String? hostKeyHash,
    List<String>? activePlayers,
    int? version,
    DateTime? createdAt,
    DateTime? lastUpdated,
    DateTime? expiresAt,
  }) {
    return PartyRoomLobby(
      roomCode: roomCode ?? this.roomCode,
      campaignId: campaignId,
      rulesetId: rulesetId ?? this.rulesetId,
      campaignName: campaignName ?? this.campaignName,
      hostKeyHash: hostKeyHash ?? this.hostKeyHash,
      activePlayers: activePlayers ?? this.activePlayers,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'roomCode': roomCode,
      'code': roomCode,
      if (campaignId != null && campaignId!.trim().isNotEmpty)
        'campaignId': campaignId!.trim(),
      if (rulesetId != null && rulesetId!.trim().isNotEmpty)
        'rulesetId': rulesetId!.trim(),
      'campaignName': campaignName,
      'hostKeyHash': hostKeyHash,
      'activePlayers': activePlayers,
      'version': version,
      'createdAt': createdAt.toIso8601String(),
      'lastUpdated': lastUpdated.toIso8601String(),
      'expiresAt': expiresAt.toIso8601String(),
    };
  }

  factory PartyRoomLobby.fromMap(Map<String, dynamic> map) {
    final rawCode = (map['roomCode'] ?? map['code'] ?? '').toString().trim().toUpperCase();
    final rawCampaignId = map['campaignId'] as String?;
    final rawRulesetId = map['rulesetId'] as String?;

    final active = (map['activePlayers'] as List? ?? [])
        .whereType<String>()
        .toList();

    // Legacy room documents may still contain 'partyTelemetry' and 'sharedCharacters';
    // both are intentionally ignored since Network slice 3 (status syncs via CampaignProfile.partyStatus).

    final now = DateTime.now();
    DateTime lastUp = now;
    if (map.containsKey('lastUpdated')) {
      final parsed = DateTime.tryParse(map['lastUpdated']?.toString() ?? '');
      if (parsed != null) lastUp = parsed;
    }

    DateTime exp = now.add(const Duration(days: 30));
    if (map.containsKey('expiresAt')) {
      final parsed = DateTime.tryParse(map['expiresAt']?.toString() ?? '');
      if (parsed != null) exp = parsed;
    }

    DateTime cr = lastUp;
    if (map.containsKey('createdAt')) {
      final parsed = DateTime.tryParse(map['createdAt']?.toString() ?? '');
      if (parsed != null) cr = parsed;
    }

    return PartyRoomLobby(
      roomCode: rawCode,
      campaignId: rawCampaignId != null && rawCampaignId.trim().isNotEmpty
          ? rawCampaignId.trim()
          : null,
      rulesetId: rawRulesetId != null && rawRulesetId.trim().isNotEmpty
          ? rawRulesetId.trim()
          : null,
      campaignName: map['campaignName']?.toString() ?? 'Party Campaign',
      hostKeyHash: map['hostKeyHash']?.toString() ?? '',
      activePlayers: active,
      version: (map['version'] as num?)?.toInt() ?? 1,
      createdAt: cr,
      lastUpdated: lastUp,
      expiresAt: exp,
    );
  }
}
