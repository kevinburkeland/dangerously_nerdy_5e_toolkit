import 'package:flutter_test/flutter_test.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/cascading_transport_router.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/clock_sync_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/combat_encounter_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_sync_orchestrator.dart';
import 'package:vtt_engine_core/ports/i_campaign_repository.dart';
import 'package:vtt_engine_core/ports/i_character_repository.dart';
import 'package:vtt_engine_core/ports/i_network_time_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/map/active_map_controller.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_session_starter.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/party_room_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/homebrew_import_orchestrator.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_channel_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/adapters/p2p/local_wifi_adapter.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_campaign_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/repositories/local_character_repository.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';

import '../../test_doubles/hive_test_harness.dart';

void main() {
  final harness = HiveTestHarness();

  setUp(() async {
    sl.reset();
    await harness.setUp('di_test_');
  });

  tearDown(() async {
    sl.reset();
    await harness.tearDown();
  });

  group('InjectionContainer Unit Tests', () {
    test('registers and resolves singletons and lazy singletons', () {
      sl.registerSingleton<String>('hello_world');
      expect(sl<String>(), equals('hello_world'));

      int factoryCallCount = 0;
      sl.registerLazySingleton<int>(() {
        factoryCallCount++;
        return 42;
      });

      expect(factoryCallCount, equals(0));
      expect(sl<int>(), equals(42));
      expect(factoryCallCount, equals(1));
      expect(sl<int>(), equals(42));
      expect(factoryCallCount, equals(1)); // Cached as singleton
    });

    test(
        'initServiceLocator registers repositories and application services without singletons',
        () async {
      await initServiceLocator();

      expect(sl.isRegistered<AppDatabaseService>(), isTrue);
      expect(sl.isRegistered<ICharacterRepository>(), isTrue);
      expect(sl.isRegistered<ICampaignRepository>(), isTrue);
      expect(sl.isRegistered<CombatEncounterService>(), isTrue);
      expect(sl.isRegistered<INetworkTimePort>(), isTrue);
      expect(sl.isRegistered<ClockSyncService>(), isTrue);
      expect(sl.isRegistered<CascadingTransportRouter>(), isTrue);
      expect(sl.isRegistered<IP2pTransportPort>(), isTrue);
      expect(sl.isRegistered<RoomSyncOrchestrator>(), isTrue);

      final charRepo = sl<ICharacterRepository>();
      expect(charRepo, isA<LocalCharacterRepository>());

      final campRepo = sl<ICampaignRepository>();
      expect(campRepo, isA<LocalCampaignRepository>());

      final combatService = sl<CombatEncounterService>();
      expect(combatService.characterRepo, equals(charRepo));
      expect(combatService.campaignRepo, equals(campRepo));

      final router = sl<CascadingTransportRouter>();
      expect(router, isA<CascadingTransportRouter>());
      expect(sl<IP2pTransportPort>(), equals(router));
      expect(router.localWifiAdapter, isA<LocalWifiTransportAdapter>());
      expect(identical(sl<BlobChannelPort>(), router.webRtcAdapter), isTrue);

      final orchestrator = sl<RoomSyncOrchestrator>();
      expect(orchestrator, isA<RoomSyncOrchestrator>());
    });

    test('Pass 3.2: proves exactly ONE shared StatefulHlcClock singleton in DI',
        () async {
      await initServiceLocator();

      expect(sl.isRegistered<ReplicaId>(), isTrue);
      expect(sl.isRegistered<StatefulHlcClock>(), isTrue);

      final clock = sl<StatefulHlcClock>();
      final replicaId = sl<ReplicaId>();

      expect(clock.replicaId, equals(replicaId));

      final combatService = sl<CombatEncounterService>();
      final partyService = sl<PartyRoomService>();
      final homebrewOrchestrator = sl<HomebrewImportOrchestrator>();
      final roomSyncOrchestrator = sl<RoomSyncOrchestrator>();
      final campaignRepo = sl<ICampaignRepository>() as LocalCampaignRepository;

      // Identity assertions: exact same object injected into all active writers
      expect(identical(clock, combatService.clock), isTrue,
          reason: 'CombatEncounterService must receive the DI clock singleton');
      expect(identical(clock, partyService.clock), isTrue,
          reason: 'PartyRoomService must receive the DI clock singleton');
      expect(identical(clock, homebrewOrchestrator.clock), isTrue,
          reason:
              'HomebrewImportOrchestrator must receive the DI clock singleton');
      expect(identical(clock, roomSyncOrchestrator.clock), isTrue,
          reason: 'RoomSyncOrchestrator must receive the DI clock singleton');
      expect(identical(clock, campaignRepo.clock), isTrue,
          reason: 'LocalCampaignRepository must receive the DI clock singleton');
    });

    test('throws StateError when resolving an unregistered dependency', () {
      expect(() => sl<DateTime>(), throwsStateError);
    });

    test(
        'SS5: The registered starter holds identical instances to sl<RoomSyncOrchestrator>() and sl<ActiveMapController>()',
        () async {
      await initServiceLocator();

      expect(sl.isRegistered<RoomSessionStarter>(), isTrue);
      expect(sl.isRegistered<RoomSyncOrchestrator>(), isTrue);
      expect(sl.isRegistered<ActiveMapController>(), isTrue);

      final starter = sl<RoomSessionStarter>();
      expect(
          identical(starter.orchestrator, sl<RoomSyncOrchestrator>()), isTrue);
      expect(identical(starter.maps, sl<ActiveMapController>()), isTrue);
    });
  });
}
