import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/utils/join_secret.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/campaign_registry_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/dice_room_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';

import '../../test_doubles/fake_room_document_port.dart';
import '../../test_doubles/hive_test_harness.dart';
import '../../test_doubles/service_test_configurator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final harness = HiveTestHarness();

  group('Fix 3.2: JoinSecret room creation and join lookup', () {
    late CampaignRegistryService registry;
    late DiceRoomService diceService;
    late RecordingRoomDocumentPort roomDocPort;
    late PartyRoomService partyService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await harness.setUpInMemory();
      registry = CampaignRegistryService.newInstance();
      CampaignRegistryService.instance = registry;
      diceService = createBoundTestDiceRoomService();
      final replica = ReplicaId('fix32_test_replica');
      final clock = StatefulHlcClock(replicaId: replica);
      final campRepo = LocalCampaignRepository(
        replicaId: replica,
        clock: clock,
        characterRepo: LocalCharacterRepository(),
      );
      roomDocPort = RecordingRoomDocumentPort();
      sl.registerSingleton<ICampaignRepository>(campRepo);
      sl.registerSingleton<IRoomDocumentPort>(roomDocPort);
      configureTestServices(
        repository: campRepo,
        replicaId: replica,
        clock: clock,
        registryService: registry,
      );
      partyService = PartyRoomService.newInstance(
        replicaId: replica,
        clock: clock,
        registry: registry,
        diceRoomService: diceService,
      );
      addTearDown(() async {
        campRepo.dispose();
        CampaignRegistryService.resetInstanceForTesting();
        sl.reset();
        await harness.tearDown();
      });
    });

    test(
      'Fix 3.2: createCampaign produces derived id matching stored membership secret',
      () async {
        final session = await partyService.createCampaign(
          campaignName: 'Derived Campaign',
          playerName: 'DM',
        );
        expect(isDerivedRoomId(session.roomCode), isTrue);

        final membership = registry.getMembership(session.roomCode);
        expect(membership, isNotNull);
        expect(membership!.joinSecret, isNotNull);
        expect(membership.joinSecret!.roomId, equals(session.roomCode));
      },
    );

    test(
      'Fix 3.2: new dice room uses JoinSecret, derives id, and persists secret when remembered',
      () async {
        final secret = JoinSecret.generate();
        diceService.joinRoomBySecret(
          secret: secret,
          playerName: 'Aria',
          remember: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(diceService.activeRoomCode, equals(secret.roomId));
        expect(isDerivedRoomId(diceService.activeRoomCode!), isTrue);
        expect(diceService.activeJoinSecret, equals(secret));

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('dice_room_persisted_join_secret'),
          equals(secret.revealForInviteLink),
        );
      },
    );

    test(
      'Fix 3.2: joinCampaignBySecret looks up exactly one derived id and rejects missing room with invite message',
      () async {
        final secret = JoinSecret.generate();
        roomDocPort.getRoomDocumentCalls.clear();

        await expectLater(
          () => partyService.joinCampaignBySecret(
            secret: secret,
            playerName: 'Player',
          ),
          throwsA(
            isA<CampaignNotFoundException>().having(
              (e) => e.message,
              'message',
              equals(
                "This invite link doesn't match an open room. Ask the DM for a new link.",
              ),
            ),
          ),
        );

        expect(roomDocPort.getRoomDocumentCalls, equals([secret.roomId]));
      },
    );

    test(
      'Fix 3.2 control: joinCampaign with old-style code still tries spelling variants',
      () async {
        roomDocPort.getRoomDocumentCalls.clear();

        await expectLater(
          () => partyService.joinCampaign(
            roomCode: 'ABC234',
            playerName: 'Player',
          ),
          throwsA(isA<CampaignNotFoundException>()),
        );

        expect(
          roomDocPort.getRoomDocumentCalls,
          containsAll(['ABC234', 'ROOM-ABC234', 'ROOM_ABC234']),
        );
      },
    );
  });
}
