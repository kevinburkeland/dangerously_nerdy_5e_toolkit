import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_room_lobby.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/party/party_session_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'Fix 3.1: old room document with activePlayers, partyTelemetry, and sharedCharacters parses and toMap omits them',
      () {
    final oldRoomDoc = <String, dynamic>{
      'roomCode': 'ROOM-OLD1',
      'code': 'ROOM-OLD1',
      'campaignId': 'camp-old-1',
      'rulesetId': 'dnd5e_2024',
      'campaignName': 'Old Campaign',
      'hostKeyHash':
          '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      'activePlayers': ['Lyra Vale', 'Bram Ironfoot'],
      'partyTelemetry': {
        'lyra': {'id': 'lyra', 'name': 'Lyra Vale'},
      },
      'sharedCharacters': {
        'lyra': {'name': 'Lyra Vale'},
      },
      'version': 1,
      'createdAt': '2026-10-01T12:00:00.000Z',
      'lastUpdated': '2026-10-02T12:00:00.000Z',
      'expiresAt': '2026-11-01T12:00:00.000Z',
    };

    final lobby = PartyRoomLobby.fromMap(oldRoomDoc);
    expect(lobby.roomCode, 'ROOM-OLD1');
    expect(lobby.campaignName, 'Old Campaign');
    final lobbyMap = lobby.toMap();
    expect(lobbyMap.containsKey('activePlayers'), isFalse);
    expect(lobbyMap.containsKey('partyTelemetry'), isFalse);
    expect(lobbyMap.containsKey('sharedCharacters'), isFalse);

    final session = PartySessionState.fromMap(oldRoomDoc);
    expect(session.roomCode, 'ROOM-OLD1');
    expect(session.campaignName, 'Old Campaign');
    final sessionMap = session.toMap();
    expect(sessionMap.containsKey('activePlayers'), isFalse);
  });
}
