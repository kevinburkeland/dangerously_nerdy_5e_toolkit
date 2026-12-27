import 'dart:convert';

import '../../utils/join_secret.dart';

enum CampaignRole {
  host('DM / Host'),
  coDm('Co-DM'),
  player('Player');

  final String label;
  const CampaignRole(this.label);

  static CampaignRole fromString(String? val) => switch (val?.toLowerCase()) {
        'host' || 'dm' => CampaignRole.host,
        'codm' || 'co_dm' || 'co-dm' => CampaignRole.coDm,
        _ => CampaignRole.player,
      };
}

class CampaignMembership {
  final String roomCode;
  final String campaignName;
  final CampaignRole role;
  final String? hostKey;
  final JoinSecret? joinSecret;
  final String? characterId;
  final DateTime lastPlayed;

  const CampaignMembership({
    required this.roomCode,
    required this.campaignName,
    this.role = CampaignRole.player,
    this.hostKey,
    this.joinSecret,
    this.characterId,
    required this.lastPlayed,
  });

  bool get isHost => role == CampaignRole.host;
  bool get isCoDm => role == CampaignRole.coDm;
  bool get isDmOrCoDm => role == CampaignRole.host || role == CampaignRole.coDm;
  bool get hasHostKey => hostKey != null && hostKey!.trim().isNotEmpty;

  CampaignMembership copyWith({
    String? roomCode,
    String? campaignName,
    CampaignRole? role,
    String? hostKey,
    bool clearHostKey = false,
    JoinSecret? joinSecret,
    bool clearJoinSecret = false,
    String? characterId,
    DateTime? lastPlayed,
  }) {
    return CampaignMembership(
      roomCode: roomCode ?? this.roomCode,
      campaignName: campaignName ?? this.campaignName,
      role: role ?? this.role,
      hostKey: clearHostKey ? null : (hostKey ?? this.hostKey),
      joinSecret: clearJoinSecret ? null : (joinSecret ?? this.joinSecret),
      characterId: characterId ?? this.characterId,
      lastPlayed: lastPlayed ?? this.lastPlayed,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'roomCode': roomCode,
      'campaignName': campaignName,
      'role': role.name,
      'hostKey': hostKey,
      if (joinSecret != null) 'joinSecret': joinSecret!.revealForInviteLink,
      'characterId': characterId,
      'lastPlayed': lastPlayed.toIso8601String(),
    };
  }

  factory CampaignMembership.fromMap(Map<String, dynamic> map) {
    final rawSecret = map['joinSecret'];
    return CampaignMembership(
      roomCode: map['roomCode'] as String? ?? '',
      campaignName: map['campaignName'] as String? ?? 'Untitled Campaign',
      role: CampaignRole.fromString(map['role'] as String?),
      hostKey: map['hostKey'] as String?,
      joinSecret: rawSecret is String ? JoinSecret.tryParse(rawSecret) : null,
      characterId: map['characterId'] as String?,
      lastPlayed: map['lastPlayed'] != null
          ? DateTime.tryParse(map['lastPlayed'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory CampaignMembership.fromJson(String source) =>
      CampaignMembership.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
