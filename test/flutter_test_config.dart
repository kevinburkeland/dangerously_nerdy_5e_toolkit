import 'dart:async';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/modules/dnd5e/dnd5e_ruleset_catalog.dart';
import 'package:vtt_engine_core/crdt/replica_id.dart';
import 'package:vtt_engine_core/crdt/stateful_hlc_clock.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:vtt_ruleset_dnd5e/vtt_ruleset_dnd5e.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/room_document_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/services/logging_service.dart';
import 'test_doubles/fake_room_document_port.dart';
import 'test_doubles/recording_log_sink.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LoggingService.installSink(testLogSink);
  installRulesetCatalog();
  CampaignProfile.defaultRulesetEdition = RulesetEdition.v2024;
  if (!sl.isRegistered<ReplicaId>()) {
    sl.registerSingleton<ReplicaId>(ReplicaId('test_runner_replica'));
  }
  if (!sl.isRegistered<StatefulHlcClock>()) {
    sl.registerSingleton<StatefulHlcClock>(
      StatefulHlcClock(replicaId: sl<ReplicaId>()),
    );
  }
  if (!sl.isRegistered<IRoomDocumentPort>()) {
    sl.registerSingleton<IRoomDocumentPort>(RecordingRoomDocumentPort());
  }
  await testMain();
}
