import 'dart:convert';

import 'package:dangerously_nerdy_5e_toolkit/application/ports/log_sink.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/services/character_status_writer.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/character_telemetry_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_codec.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/party/character_status_limits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

class _CapturingLogSink implements LogSink {
  final List<String> nonFatalReasons = [];

  @override
  void info(String sanitizedMessage) {}

  @override
  void warning(String sanitizedMessage, [Object? error]) {}

  @override
  void nonFatal(
    Object? exception,
    StackTrace? stackTrace, {
    required String sanitizedReason,
  }) {
    nonFatalReasons.add(sanitizedReason);
  }

  @override
  void fatal(
    Object? exception,
    StackTrace stackTrace, {
    required String sanitizedReason,
  }) {}
}

class _InMemoryCountingCampaignRepo implements ICampaignRepository {
  final Map<String, CampaignProfile> _store = {};
  int updateProfileCalls = 0;

  @override
  String? get activeProfileId => _store.keys.firstOrNull;

  @override
  CampaignProfile? get activeProfile =>
      activeProfileId == null ? null : _store[activeProfileId!];

  @override
  List<CampaignProfile> get allProfiles => _store.values.toList();

  @override
  Future<List<CampaignProfile>> loadAllProfiles() async => allProfiles;

  @override
  Future<CampaignProfile?> getProfile(String id) async => _store[id];

  @override
  Future<CampaignProfile?> getActiveProfile() async => activeProfile;

  @override
  Future<CampaignProfile> updateProfile(
    String id,
    CampaignProfile Function(CampaignProfile current) transform,
  ) async {
    updateProfileCalls++;
    final current = _store[id]!;
    final next = transform(current);
    _store[id] = next;
    return next;
  }

  @override
  Future<void> putProfile(CampaignProfile profile) async {
    _store[profile.id] = profile;
  }

  @override
  Future<void> deleteProfile(String id) async {
    _store.remove(id);
  }

  @override
  Future<void> setActiveProfileId(String id) async {}

  @override
  Stream<CampaignProfile?> watchActiveProfile() => const Stream.empty();

  @override
  Stream<List<CampaignProfile>> watchAllProfiles() => const Stream.empty();
}

void main() {
  group('Fix 2.2: writeCharacterStatus pre-write check', () {
    test('refuses a status with a 129-character name without calling updateProfile', () async {
      final repo = _InMemoryCountingCampaignRepo();
      final profile = CampaignProfile.initial(
        id: 'camp_writer_1',
        name: 'Writer Test',
        nodeId: 'n1',
      );
      await repo.putProfile(profile);

      final overName = 'N' * (CharacterStatusLimits.maxStatusNameLength + 1);
      final rawInvalidJson = jsonEncode({
        'id': 'char_1',
        'n': overName,
        'name': overName,
        'sp': 'elf',
        'cl': const <Object>[],
        'hp': 10,
        'mhp': 10,
        'thp': 0,
        'ac': 12,
        'lvl': 1,
        'pp': 10,
        'exh': 0,
        'dss': 0,
        'dsf': 0,
        're': 'v2024',
      });

      final logSink = _CapturingLogSink();
      var tick = 1000;
      final wrote = await writeCharacterStatus(
        repo: repo,
        profileId: profile.id,
        characterSlug: 'char_1',
        statusJson: rawInvalidJson,
        nextTimestamp: () => HybridLogicalClock(
          physicalTime: tick++,
          logicalCounter: 0,
          nodeId: 'n1',
        ),
        validateStatus: validateCharacterStatusForWriter,
        logSink: logSink,
      );

      expect(wrote, isFalse);
      expect(repo.updateProfileCalls, equals(0));
      expect((await repo.getProfile(profile.id))!.partyStatusOf('char_1'), isNull);
      expect(logSink.nonFatalReasons, hasLength(1));
      expect(logSink.nonFatalReasons.first, contains('char_1'));
      expect(logSink.nonFatalReasons.first, contains('field=n'));
    });

    test('control: writes a valid status normally', () async {
      final repo = _InMemoryCountingCampaignRepo();
      final profile = CampaignProfile.initial(
        id: 'camp_writer_2',
        name: 'Writer Control',
        nodeId: 'n1',
      );
      await repo.putProfile(profile);

      final validJson = encodeCharacterStatus(
        CharacterTelemetryDto(
          id: 'char_ok',
          name: 'Lyra Vale',
          speciesSlug: 'elf',
          currentHp: 12,
          maxHp: 14,
        ),
      );

      final logSink = _CapturingLogSink();
      var tick = 2000;
      final wrote = await writeCharacterStatus(
        repo: repo,
        profileId: profile.id,
        characterSlug: 'char_ok',
        statusJson: validJson,
        nextTimestamp: () => HybridLogicalClock(
          physicalTime: tick++,
          logicalCounter: 0,
          nodeId: 'n1',
        ),
        validateStatus: validateCharacterStatusForWriter,
        logSink: logSink,
      );

      expect(wrote, isTrue);
      expect(repo.updateProfileCalls, equals(1));
      expect(logSink.nonFatalReasons, isEmpty);
      expect(
        (await repo.getProfile(profile.id))!.partyStatusOf('char_ok'),
        equals(validJson),
      );
    });
  });
}
