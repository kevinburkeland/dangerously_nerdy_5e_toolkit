import 'dart:convert';
import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/application/services/room_state_reconciliation_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/campaign_profile_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/mappers/room_sync_payload_mapper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';

const int _kSeedCount = 100;

const String _kAlphabet =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
    ' ,.;:!?-_()[]/\\\n\t'
    'éàüñçøßλΩ★♠♣♥♦—…';

String _randomNotes(Random rng, String marker) {
  final length = 64 + rng.nextInt(2048);
  final buf = StringBuffer();
  for (var i = 0; i < length; i++) {
    buf.write(_kAlphabet[rng.nextInt(_kAlphabet.length)]);
  }
  final raw = buf.toString();
  final insertAt = rng.nextInt(raw.length);
  return '${raw.substring(0, insertAt)}$marker${raw.substring(insertAt)}';
}

CampaignProfile _buildSeededProfile(int seed, {required String marker}) {
  final rng = Random(seed ^ 0x5EED7007);
  final notes = _randomNotes(rng, marker);
  final notesTs = HybridLogicalClock(
    physicalTime: 1700000000000 + rng.nextInt(500000),
    logicalCounter: rng.nextInt(20),
    nodeId: 'dm_node_$seed',
  );
  final baseTs = HybridLogicalClock(
    physicalTime: 1700000000000 + seed * 100,
    logicalCounter: 1,
    nodeId: 'dm_node_$seed',
  );
  final roster = const CrdtOrSet<String>.empty()
      .add('char_a_$seed', 'char_a_$seed', baseTs)
      .add('char_b_$seed', 'char_b_$seed', baseTs);
  final pinned = const CrdtOrSet<String>.empty()
      .add('rule_$seed', 'rule_$seed', baseTs);
  final purse = const PartyPurse.empty().modifyDenomination(
    'gp',
    5 + rng.nextInt(200),
    replicaId: ReplicaId('dm_node_$seed'),
  );
  final event = PartyEvent(
    id: 'ev_$seed',
    roomCode: 'ROOM-$seed',
    type: 'itemAdd',
    playerName: 'DM',
    details: 'Added Relic $seed',
    timestamp: DateTime.utc(2026, 12, 15, 12, 0, seed % 60),
  );

  return CampaignProfile(
    id: 'camp_net7_$seed',
    nameRegister: CrdtLwwRegister<String>(
      value: 'Campaign $seed',
      timestamp: baseTs,
    ),
    edition: RulesetEdition.v2024,
    createdAt: DateTime.utc(2026, 1, 1, 0, 0, 0),
    lastPlayedAt: DateTime.utc(2026, 12, 15, 12, 0, seed % 60),
    roomState: const RoomNodeState.empty(),
    partyRoster: roster,
    pinnedRules: pinned,
    notesRegister: CrdtLwwRegister<String>(
      value: notes,
      timestamp: notesTs,
    ),
    partyPurse: purse,
    changeLog: [event],
    nodeId: 'dm_node_$seed',
  )
      .withPartyStatus(
        'hero_$seed',
        jsonEncode({'id': 'hero_$seed', 'hp': 10 + rng.nextInt(50)}),
        baseTs,
      )
      .withPartyLootItem(
        'loot_$seed',
        jsonEncode({'id': 'loot_$seed', 'name': 'Relic $seed', 'count': 1}),
        baseTs,
      );
}

void main() {
  const mapper = RoomSyncPayloadMapper();
  final reconciler = RoomStateReconciliationService();

  group('Fix 3.4: DM notes never leave the DM device', () {
    test(
      'Fix 3.4 control: local CampaignProfileDto.toMap still carries notes (marker present)',
      () {
        const marker = 'DM_SECRET_CONTROL_MARKER_0';
        final profile = _buildSeededProfile(0, marker: marker);
        final encoded = jsonEncode(CampaignProfileDto.fromDomain(profile).toMap());
        expect(encoded, contains(marker));
        expect(encoded, contains('"notesMarkdown"'));
        expect(encoded, contains('"notesRegister"'));
      },
    );

    test(
      'Fix 3.4 control: plain notesRegister.merge would let newer remote notes overwrite local',
      () {
        const localReg = CrdtLwwRegister<String>(
          value: 'Local DM notes',
          timestamp: HybridLogicalClock(
            physicalTime: 1700000001000,
            logicalCounter: 0,
            nodeId: 'local_dm',
          ),
        );
        const remoteReg = CrdtLwwRegister<String>(
          value: 'Remote newer notes',
          timestamp: HybridLogicalClock(
            physicalTime: 1700000099000,
            logicalCounter: 5,
            nodeId: 'remote_peer',
          ),
        );
        final merged = localReg.merge(remoteReg);
        expect(merged.value, equals('Remote newer notes'));
      },
    );

    test(
      'Fix 3.4(a) law: no DM note ever reaches the sync wire (100 seeds)',
      () {
        for (var seed = 0; seed < _kSeedCount; seed++) {
          final marker = 'DM_SECRET_MARKER_NET7_$seed';
          final profile = _buildSeededProfile(seed, marker: marker);
          final wireJson = mapper.serializeFullProfileSync(
            profile: profile,
            originNodeId: 'dm_node_$seed',
            originSeq: seed + 1,
            timestamp: 1700000000000 + seed,
          );

          expect(
            wireJson.contains(marker),
            isFalse,
            reason: 'Seed $seed leaked marker "$marker" onto sync wire',
          );
          expect(
            wireJson.contains('"notesMarkdown"'),
            isFalse,
            reason: 'Seed $seed leaked key "notesMarkdown" onto sync wire',
          );
          expect(
            wireJson.contains('"notesRegister"'),
            isFalse,
            reason: 'Seed $seed leaked key "notesRegister" onto sync wire',
          );

          // Check non-overlapping 16-char chunks of the raw notes text
          final notes = profile.notesRegister.value;
          for (var offset = 0; offset + 16 <= notes.length; offset += 16) {
            final chunk = notes.substring(offset, offset + 16);
            final jsonEscapedChunk = jsonEncode(chunk);
            final inner = jsonEscapedChunk.substring(1, jsonEscapedChunk.length - 1);
            expect(
              wireJson.contains(inner),
              isFalse,
              reason:
                  'Seed $seed leaked 16-char note substring at offset $offset onto sync wire',
            );
          }
        }
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test(
      'Fix 3.4(b) law: incoming notes from another device are ignored and never change local notes (100 seeds)',
      () {
        for (var seed = 0; seed < _kSeedCount; seed++) {
          final localMarker = 'LOCAL_DM_NOTE_$seed';
          final remoteMarker = 'REMOTE_LEAKED_NOTE_$seed';
          final local = _buildSeededProfile(seed, marker: localMarker);
          final remoteBase = _buildSeededProfile(seed, marker: remoteMarker);
          // Give remote a strictly newer notes timestamp than local
          final remoteWithNewerNotes = remoteBase.copyWith(
            notesRegister: CrdtLwwRegister<String>(
              value: 'NEWER_REMOTE_SECRET_$remoteMarker',
              timestamp: HybridLogicalClock(
                physicalTime: local.notesRegister.timestamp.physicalTime + 999999,
                logicalCounter: 99,
                nodeId: 'remote_peer_$seed',
              ),
            ),
          );

          // Build a wire envelope the old way (carrying notesMarkdown + notesRegister)
          final oldStyleWireJson = jsonEncode(<String, Object?>{
            'type': 'room_sync_full',
            'origin_node_id': 'remote_peer_$seed',
            'origin_seq': seed + 1,
            'timestamp': 1700000999000 + seed,
            'payload': CampaignProfileDto.fromDomain(remoteWithNewerNotes).toMap(),
            'party_purse_crdt': remoteWithNewerNotes.partyPurse.toMap(),
          });

          final decoded = mapper.parsePayload(oldStyleWireJson);
          expect(decoded, isA<FullProfileSyncMessage>(),
              reason: 'Seed $seed: old-style wire envelope must still decode');
          final fullMsg = decoded as FullProfileSyncMessage;

          // Decoder itself must yield empty notes with zero timestamp
          expect(
            fullMsg.profile.notesRegister.value,
            isEmpty,
            reason: 'Seed $seed: decoded remote notes must be empty',
          );
          expect(
            fullMsg.profile.notesRegister.timestamp.physicalTime,
            equals(0),
            reason: 'Seed $seed: decoded remote notes timestamp must be zero',
          );

          // Merging into local must leave local notes value & timestamp untouched
          final merged = reconciler.reconcileProfile(
            local: local,
            remote: fullMsg.profile,
          );
          expect(
            merged.notesRegister.value,
            equals(local.notesRegister.value),
            reason: 'Seed $seed: local notes value changed after remote sync',
          );
          expect(
            merged.notesRegister.timestamp,
            equals(local.notesRegister.timestamp),
            reason: 'Seed $seed: local notes timestamp changed after remote sync',
          );
        }
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test(
      'Fix 3.4(c) law: every non-note field survives a sync wire round trip (100 seeds)',
      () {
        for (var seed = 0; seed < _kSeedCount; seed++) {
          final profile = _buildSeededProfile(seed, marker: 'SECRET_$seed');
          final wireJson = mapper.serializeFullProfileSync(
            profile: profile,
            originNodeId: 'dm_node_$seed',
            originSeq: seed + 1,
            timestamp: 1700000000000 + seed,
          );
          final decoded = mapper.parsePayload(wireJson);
          expect(decoded, isA<FullProfileSyncMessage>(),
              reason: 'Seed $seed: wire JSON must decode');
          final rt = (decoded as FullProfileSyncMessage).profile;

          expect(rt.id, equals(profile.id), reason: 'Seed $seed: id');
          expect(rt.nameRegister, equals(profile.nameRegister),
              reason: 'Seed $seed: nameRegister');
          expect(rt.edition, equals(profile.edition),
              reason: 'Seed $seed: edition');
          expect(rt.createdAt, equals(profile.createdAt),
              reason: 'Seed $seed: createdAt');
          expect(rt.lastPlayedAt, equals(profile.lastPlayedAt),
              reason: 'Seed $seed: lastPlayedAt');
          expect(rt.roomState, equals(profile.roomState),
              reason: 'Seed $seed: roomState');
          expect(rt.partyRoster, equals(profile.partyRoster),
              reason: 'Seed $seed: partyRoster');
          expect(rt.pinnedRules, equals(profile.pinnedRules),
              reason: 'Seed $seed: pinnedRules');
          expect(rt.activeMapRegister, equals(profile.activeMapRegister),
              reason: 'Seed $seed: activeMapRegister');
          expect(rt.mapGridRegister, equals(profile.mapGridRegister),
              reason: 'Seed $seed: mapGridRegister');
          expect(rt.mapTokens, equals(profile.mapTokens),
              reason: 'Seed $seed: mapTokens');
          expect(rt.mapTokenCells, equals(profile.mapTokenCells),
              reason: 'Seed $seed: mapTokenCells');
          expect(rt.minionOwners, equals(profile.minionOwners),
              reason: 'Seed $seed: minionOwners');
          expect(rt.partyStatus, equals(profile.partyStatus),
              reason: 'Seed $seed: partyStatus');
          expect(rt.partyLoot, equals(profile.partyLoot),
              reason: 'Seed $seed: partyLoot');
          expect(rt.partyPurse.toMap(), equals(profile.partyPurse.toMap()),
              reason: 'Seed $seed: partyPurse');
          expect(rt.memberPurses.keys, equals(profile.memberPurses.keys),
              reason: 'Seed $seed: memberPurses');
          expect(rt.changeLog.length, equals(profile.changeLog.length),
              reason: 'Seed $seed: changeLog length');
          expect(rt.changeLog.first.id, equals(profile.changeLog.first.id),
              reason: 'Seed $seed: changeLog first id');
        }
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );
  });
}
