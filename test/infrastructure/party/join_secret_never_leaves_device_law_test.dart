import 'dart:convert';
import 'dart:math';

import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/firebase_fallback_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/campaign_sync_payload_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';

import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/recording_log_sink.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final harness = HiveTestHarness();

  group('Fix 3.5: JoinSecret never leaves device law', () {
    test(
      'Fix 3.5 law: no room doc write, relay write, broadcast payload, or log line contains secret body (100 seeds)',
      () async {
        await harness.setUpInMemory();
        addTearDown(() async {
          await harness.tearDown();
        });

        final logSink = RecordingLogSink();
        LoggingService.installSink(logSink);

        for (var seed = 1; seed <= 100; seed++) {
          SharedPreferences.setMockInitialValues({});
          sl.reset();

          final registry = CampaignRegistryService.newInstance();
          CampaignRegistryService.instance = registry;
          final diceService = createBoundTestDiceRoomService();
          final replica = ReplicaId('dm_law_$seed');
          final clock = StatefulHlcClock(replicaId: replica);
          final campRepo = LocalCampaignRepository(
            replicaId: replica,
            clock: clock,
            characterRepo: LocalCharacterRepository(),
          );
          final roomDocPort = RecordingRoomDocumentPort();
          sl.registerSingleton<ICampaignRepository>(campRepo);
          sl.registerSingleton<IRoomDocumentPort>(roomDocPort);
          configureTestServices(
            repository: campRepo,
            replicaId: replica,
            clock: clock,
            registryService: registry,
          );
          final partyService = PartyRoomService.newInstance(
            replicaId: replica,
            clock: clock,
            registry: registry,
            diceRoomService: diceService,
          );

          final outboundBytes = <String>[];
          final relayAdapter = FirebaseFallbackAdapter(
            nowMs: () => 1780315200000 + seed * 1000,
            onWriteMessage: (path, data) async {
              outboundBytes.add('$path:${data.toString()}');
            },
          );

          late final JoinSecret secret;
          late final String roomId;

          if (seed % 3 == 0) {
            // Dice room path (1/3 of seeds)
            secret = JoinSecret.generateForTest(Random(seed ^ 0x5EED3501));
            roomId = secret.roomId;
            diceService.joinRoomBySecret(
              secret: secret,
              playerName: 'Roller$seed',
              remember: true,
            );
            diceService.broadcastRoll(
              RoomRoll(
                id: 'roll_$seed',
                roomCode: roomId,
                playerName: 'Roller$seed',
                formulaString: '1d20+5',
                total: 18,
                individualRolls: const [13],
                details: const ['Attack'],
                isCrit: false,
                isFumble: false,
                timestamp: DateTime.utc(2026, 12, 26),
              ),
            );
          } else {
            // Campaign path (2/3 of seeds)
            final session = await partyService.createCampaign(
              campaignName: 'Campaign $seed',
              playerName: 'DM$seed',
            );
            roomId = session.roomCode;
            final membership = registry.getMembership(roomId)!;
            secret = membership.joinSecret!;

            // Record room doc data
            final roomDoc = roomDocPort.roomDataByCode[roomId];
            if (roomDoc != null) {
              outboundBytes.add(jsonEncode(roomDoc));
            }

            // Second device joins by secret against same roomDocPort
            roomDocPort.roomDataByCode[roomId] = {
              'roomCode': roomId,
              'code': roomId,
              'campaignName': 'Campaign $seed',
              'hostKeyHash': session.hostKeyHash,
              'version': 1,
              'lastUpdated': DateTime.utc(2026, 12, 26).toIso8601String(),
              'expiresAt': DateTime.utc(2027, 1, 25).toIso8601String(),
            };
            await partyService.joinCampaignBySecret(
              secret: secret,
              playerName: 'Player$seed',
            );

            // Full campaign sync payload
            final profile =
                await partyService.profileForRoom(roomId, allowCreate: false);
            final wireJson =
                jsonEncode(CampaignSyncPayloadDto.fromDomain(profile).toMap());
            outboundBytes.add(wireJson);

            // Forced relay write
            await relayAdapter.initializeRoom(roomId, 'node_$seed');
            await relayAdapter.broadcastPayload(wireJson);
            await relayAdapter.disconnect();
          }

          // Log a message containing the secret through LoggingService to verify redaction
          LoggingService().logInfo(
            'Diagnostic seed=$seed for ${secret.revealForInviteLink}',
          );

          final bodyUpper =
              secret.revealForInviteLink.substring(JoinSecret.prefix.length);

          // Check all outbound byte strings
          for (final blob in outboundBytes) {
            expect(
              blob.toUpperCase().contains(bodyUpper),
              isFalse,
              reason: 'seed=$seed leaked secret body in outbound payload',
            );
          }
          // Check all log sink entries
          for (final msg in logSink.infoMessages) {
            expect(
              msg.toUpperCase().contains(bodyUpper),
              isFalse,
              reason: 'seed=$seed leaked secret body in log info: $msg',
            );
          }
          for (final w in logSink.warnings) {
            expect(
              w.sanitizedMessage.toUpperCase().contains(bodyUpper),
              isFalse,
              reason: 'seed=$seed leaked secret body in log warning',
            );
          }
          for (final nf in logSink.nonFatals) {
            expect(
              nf.sanitizedReason.toUpperCase().contains(bodyUpper),
              isFalse,
              reason: 'seed=$seed leaked secret body in log nonFatal',
            );
          }

          // Control on seed 1: DM's stored membership map DOES contain the body
          if (seed == 1) {
            final membershipJson =
                jsonEncode(registry.getMembership(roomId)!.toMap());
            expect(
              membershipJson.toUpperCase().contains(bodyUpper),
              isTrue,
              reason:
                  'Control failed: DM local membership map must contain the secret body',
            );
          }

          campRepo.dispose();
          CampaignRegistryService.resetInstanceForTesting();
        }
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );
  });
}
