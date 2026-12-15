import 'dart:convert';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_engine_core/models/party_purse.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:vtt_engine_core/ports/i_room_sync_payload_port.dart';
import 'package:vtt_engine_core/rules/ruleset_edition.dart';
import '../../domain/models/domain/session_graph_models.dart';
import '../../domain/utils/crypto_utils.dart';
import '../../application/rules/dice/dice_roll_limits.dart';
import '../../application/rules/dice/remote_roll_validator.dart';
import '../dtos/campaign_profile_dto.dart';
import '../dtos/crdt/crdt_or_set_dto.dart';
import '../services/logging_service.dart';

export 'package:vtt_engine_core/ports/i_room_sync_payload_port.dart';

/// Infrastructure mapper responsible for parsing incoming network sync JSON into
/// strongly-typed messages and serializing domain mutations into transport envelopes.
class RoomSyncPayloadMapper implements IRoomSyncPayloadPort {
  const RoomSyncPayloadMapper();

  /// Computes a deterministic SHA-256 hash string for payload deduplication.
  @override
  String computePayloadHash(String jsonPayload) =>
      CryptoUtils.sha256Hex(jsonPayload);

  /// Parses a raw incoming JSON string into an [IncomingRoomSyncMessage].
  @override
  IncomingRoomSyncMessage parsePayload(String jsonPayload) {
    try {
      final decoded = jsonDecode(jsonPayload);
      if (decoded is! Map<String, dynamic>) return const UnknownSyncMessage();

      final type = decoded['type']?.toString();
      final originNodeId = decoded['origin_node_id']?.toString() ?? '';
      final originSeq = (decoded['origin_seq'] is num)
          ? (decoded['origin_seq'] as num).toInt()
          : (int.tryParse(decoded['origin_seq']?.toString() ?? '') ?? 0);
      final timestamp = (decoded['timestamp'] is num)
          ? (decoded['timestamp'] as num).toInt()
          : (int.tryParse(decoded['timestamp']?.toString() ?? '') ?? 0);

      switch (type) {
        case 'room_sync_full':
          final payloadData = decoded['payload'];
          if (payloadData is! Map) return const UnknownSyncMessage();

          final rawId = payloadData['id']?.toString() ?? decoded['campaign_id']?.toString() ?? '';
          if (rawId.trim().isEmpty) {
            final emptyProfile = CampaignProfile(
              id: '',
              name: '',
              edition: const RulesetIdentifier('v2024'),
              createdAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
              lastPlayedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
              roomState: const RoomNodeState.empty(),
              nodeId: 'empty_node',
            );
            return FullProfileSyncMessage(
              originNodeId: originNodeId,
              originSeq: originSeq,
              timestamp: timestamp,
              profile: emptyProfile,
            );
          }

          final profileDto = CampaignProfileDto.fromMap(
            Map<String, dynamic>.from(payloadData),
          );
          final domainProfile = profileDto.toDomain();

          CrdtOrSet<String>? remoteRulesSet;
          if (decoded.containsKey('pinned_rules_crdt')) {
            final rawRules = decoded['pinned_rules_crdt'];
            if (rawRules is! Map) {
              LoggingService().logNonFatal(
                const FormatException(
                  'Malformed pinned_rules_crdt: expected a Map',
                ),
                StackTrace.current,
                reason:
                    'Failed to decode pinned_rules_crdt in full profile payload',
              );
            } else {
              try {
                if (rawRules['items'] is! Map &&
                    rawRules['tombstones'] is! Map) {
                  throw const FormatException(
                    'Malformed pinned_rules_crdt: missing items and tombstones map',
                  );
                }
                remoteRulesSet = _parseStrictOrSet(rawRules);
              } catch (e, st) {
                LoggingService().logNonFatal(
                  e,
                  st,
                  reason:
                      'Failed to decode pinned_rules_crdt in full profile payload',
                );
              }
            }
          }

          PartyPurse? remotePurseDelta;
          if (decoded.containsKey('party_purse_crdt') &&
              decoded['party_purse_crdt'] is Map) {
            try {
              remotePurseDelta = PartyPurse.fromMap(
                Map<String, dynamic>.from(decoded['party_purse_crdt'] as Map),
              );
            } catch (e, st) {
              LoggingService().logNonFatal(
                e,
                st,
                reason: 'Failed to decode party_purse_crdt in full profile payload',
              );
            }
          }

          return FullProfileSyncMessage(
            originNodeId: originNodeId,
            originSeq: originSeq,
            timestamp: timestamp,
            profile: domainProfile,
            purseDelta: remotePurseDelta,
            pinnedRulesDelta: remoteRulesSet,
          );

        case 'crdt_purse_delta':
        case 'party_purse_delta':
          final payloadData = decoded['payload'];
          if (payloadData is! Map) return const UnknownSyncMessage();

          final purse = PartyPurse.fromMap(
            Map<String, dynamic>.from(payloadData),
          );
          return PurseDeltaSyncMessage(
            originNodeId: originNodeId,
            originSeq: originSeq,
            timestamp: timestamp,
            campaignId: decoded['campaign_id']?.toString() ?? '',
            purse: purse,
          );

        case 'crdt_or_set_delta':
          final payloadData = decoded['payload'];
          if (payloadData is! Map) {
            LoggingService().logNonFatal(
              const FormatException(
                'Malformed crdt_or_set_delta: payload must be a Map',
              ),
              StackTrace.current,
              reason: 'Failed to decode crdt_or_set_delta payload',
            );
            return const UnknownSyncMessage();
          }

          try {
            final mutatedPayload = Map<Object?, Object?>.from(payloadData);
            final rawTombstones = mutatedPayload['tombstones'];
            if (rawTombstones is Map) {
              final kept = <Object?, Object?>{};
              for (final entry in rawTombstones.entries) {
                try {
                  final probe = <String, Object?>{
                    'items': const <String, Object?>{},
                    'tombstones': <Object?, Object?>{entry.key: entry.value},
                  };
                  _parseStrictOrSet(probe);
                  kept[entry.key] = entry.value;
                } catch (_) {
                  // MUTATION T1: drop corrupted tombstone instead of rejecting.
                }
              }
              mutatedPayload['tombstones'] = kept;
            }
            final set = _parseStrictOrSet(mutatedPayload);
            return OrSetDeltaSyncMessage(
              originNodeId: originNodeId,
              originSeq: originSeq,
              timestamp: timestamp,
              campaignId: decoded['campaign_id']?.toString() ?? '',
              rulesSet: set,
            );
          } catch (e, st) {
            LoggingService().logNonFatal(
              e,
              st,
              reason: 'Failed to decode crdt_or_set_delta payload',
            );
            return const UnknownSyncMessage();
          }

        case 'dice_roll':
          final payloadData = decoded['payload'];
          if (payloadData is! Map) return const UnknownSyncMessage();
          final rawMap = <String, Object?>{};
          for (final entry in payloadData.entries) {
            if (entry.key is! String) return const UnknownSyncMessage();
            rawMap[entry.key as String] = entry.value;
          }

          final check = checkRemoteRoll(rawMap);
          switch (check) {
            case RemoteRollAccepted(:final roll):
              return DiceRollSyncMessage(
                originNodeId: originNodeId,
                originSeq: originSeq,
                timestamp: timestamp,
                roll: roll,
              );
            case RemoteRollRefused(:final field, :final reason):
              LoggingService().logNonFatal(
                FormatException(
                  'Refused remote dice_roll ($field): $reason',
                ),
                StackTrace.current,
                reason: 'Refused remote dice_roll ($field): $reason',
              );
              return const UnknownSyncMessage();
          }

        case 'dice_roll_history':
          final rawRoomCode = decoded['roomCode'];
          if (rawRoomCode is! String ||
              rawRoomCode.isEmpty ||
              rawRoomCode != rawRoomCode.trim().toUpperCase()) {
            LoggingService().logNonFatal(
              const FormatException(
                'Refused remote dice_roll_history: invalid roomCode',
              ),
              StackTrace.current,
              reason: 'Refused remote dice_roll_history: invalid roomCode',
            );
            return const UnknownSyncMessage();
          }
          final payloadData = decoded['payload'];
          if (payloadData is! List ||
              payloadData.length > DiceRollLimits.maxRollsKept) {
            LoggingService().logNonFatal(
              const FormatException(
                'Refused remote dice_roll_history: payload must be a list of at most ${DiceRollLimits.maxRollsKept} rolls',
              ),
              StackTrace.current,
              reason: 'Refused remote dice_roll_history: invalid payload list',
            );
            return const UnknownSyncMessage();
          }

          final acceptedRolls = <RoomRoll>[];
          final refusedFields = <String>[];
          var refusedCount = 0;

          for (final item in payloadData) {
            if (item is! Map) {
              refusedCount++;
              refusedFields.add('item');
              continue;
            }
            final rawMap = <String, Object?>{};
            var invalidKey = false;
            for (final entry in item.entries) {
              if (entry.key is! String) {
                invalidKey = true;
                break;
              }
              rawMap[entry.key as String] = entry.value;
            }
            if (invalidKey) {
              refusedCount++;
              refusedFields.add('key');
              continue;
            }

            final check = checkRemoteRoll(rawMap);
            switch (check) {
              case RemoteRollAccepted(:final roll):
                if (roll.roomCode != rawRoomCode) {
                  LoggingService().logNonFatal(
                    FormatException(
                      'Refused remote dice_roll_history: roll ${roll.id} roomCode ${roll.roomCode} != message roomCode $rawRoomCode',
                    ),
                    StackTrace.current,
                    reason:
                        'Refused remote dice_roll_history: roomCode mismatch',
                  );
                  return const UnknownSyncMessage();
                }
                acceptedRolls.add(roll);
              case RemoteRollRefused(:final field):
                refusedCount++;
                refusedFields.add(field);
            }
          }

          if (refusedCount > 0) {
            LoggingService().logNonFatal(
              FormatException(
                'Refused $refusedCount item(s) in dice_roll_history (fields: ${refusedFields.join(', ')})',
              ),
              StackTrace.current,
              reason:
                  'Refused $refusedCount item(s) in dice_roll_history (fields: ${refusedFields.join(', ')})',
            );
          }

          return DiceRollHistorySyncMessage(
            originNodeId: originNodeId,
            originSeq: originSeq,
            timestamp: timestamp,
            rolls: acceptedRolls,
            refusedCount: refusedCount,
          );

        default:
          return const UnknownSyncMessage();
      }
    } catch (_) {
      return const UnknownSyncMessage();
    }
  }

  static CrdtOrSet<String> _parseStrictOrSet(Map<dynamic, dynamic> map) {
    final rawItems = map['items'];
    if (rawItems is Map) {
      rawItems.forEach((key, val) {
        if (val is Map) {
          final rawTs = val['ts'] ?? val['timestamp'];
          if (rawTs is Map &&
              rawTs['lc'] == null &&
              rawTs['logicalCounter'] == null) {
            throw FormatException(
              'CrdtOrSet item "$key" timestamp missing required lc/logicalCounter',
            );
          }
        }
      });
    }
    final rawTombstones = map['tombstones'];
    if (rawTombstones is Map) {
      rawTombstones.forEach((key, val) {
        if (val is Map &&
            val['lc'] == null &&
            val['logicalCounter'] == null) {
          throw FormatException(
            'CrdtOrSet tombstone "$key" missing required lc/logicalCounter',
          );
        }
      });
    }
    return CrdtOrSet<String>.fromMap(
      Map<dynamic, dynamic>.from(map),
      (raw) => raw.toString(),
    );
  }

  /// Serializes a full campaign profile sync broadcast into an envelope JSON string.
  @override
  String serializeFullProfileSync({
    required CampaignProfile profile,
    required String originNodeId,
    required int originSeq,
    required int timestamp,
    CrdtOrSet<String>? trackedRulesSet,
  }) {
    final dto = CampaignProfileDto.fromDomain(profile);
    final payloadMap = <String, dynamic>{
      'type': 'room_sync_full',
      'origin_node_id': originNodeId,
      'origin_seq': originSeq,
      'payload': dto.toMap(),
      'timestamp': timestamp,
      'party_purse_crdt': profile.partyPurse.toMap(),
    };

    if (trackedRulesSet != null &&
        (trackedRulesSet.items.isNotEmpty ||
            trackedRulesSet.tombstones.isNotEmpty)) {
      payloadMap['pinned_rules_crdt'] = CrdtOrSetDto.toMap<String>(
        trackedRulesSet,
        (val) => val,
      );
    }

    return jsonEncode(payloadMap);
  }

  /// Serializes a focused purse delta broadcast into an envelope JSON string.
  @override
  String serializePurseDelta({
    required String campaignId,
    required PartyPurse purse,
    required String originNodeId,
    required int originSeq,
    required int timestamp,
  }) {
    final deltaMap = <String, dynamic>{
      'type': 'crdt_purse_delta',
      'origin_node_id': originNodeId,
      'origin_seq': originSeq,
      'campaign_id': campaignId,
      'payload': purse.toMap(),
      'timestamp': timestamp,
    };
    return jsonEncode(deltaMap);
  }

  /// Serializes a focused OR-Set delta broadcast into an envelope JSON string.
  @override
  String serializeOrSetDelta({
    required String campaignId,
    required CrdtOrSet<String> rulesSet,
    required String originNodeId,
    required int originSeq,
    required int timestamp,
  }) {
    final deltaMap = <String, dynamic>{
      'type': 'crdt_or_set_delta',
      'origin_node_id': originNodeId,
      'origin_seq': originSeq,
      'campaign_id': campaignId,
      'payload': CrdtOrSetDto.toMap<String>(
        rulesSet,
        (val) => val,
      ),
      'timestamp': timestamp,
    };
    return jsonEncode(deltaMap);
  }

  @override
  String serializeDiceRollHistory({
    required String roomCode,
    required List<RoomRoll> rolls,
    required String originNodeId,
    required int originSeq,
    required int timestamp,
  }) {
    final historyMap = <String, Object?>{
      'type': 'dice_roll_history',
      'origin_node_id': originNodeId,
      'origin_seq': originSeq,
      'timestamp': timestamp,
      'roomCode': roomCode.trim().toUpperCase(),
      'payload': rolls.map((r) => r.toJsonMap()).toList(),
    };
    return jsonEncode(historyMap);
  }
}
