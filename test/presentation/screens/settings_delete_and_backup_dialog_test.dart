import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/ports/app_restart_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/local_storage_inventory.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/landing_screen.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vtt_engine_core/vtt_engine_core.dart';

import '../../test_doubles/fake_blob_store.dart';

class _InMemoryBox extends Fake implements Box<dynamic> {
  _InMemoryBox(this.name);

  @override
  final String name;
  final Map<Object?, Object?> _data = <Object?, Object?>{};

  @override
  bool get isOpen => true;

  @override
  Iterable<dynamic> get keys => _data.keys;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _data.containsKey(key) ? _data[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(dynamic key) async {
    _data.remove(key);
  }

  @override
  Future<int> clear() async {
    final n = _data.length;
    _data.clear();
    return n;
  }

  @override
  Future<void> close() async {}
}

class _FakeAppRestartPort implements AppRestartPort {
  int restartCalls = 0;

  @override
  void restart() {
    restartCalls++;
  }
}

void main() {
  late AppDatabaseService previousDb;
  late FakeBlobStore blobStore;
  late _FakeAppRestartPort restartPort;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    previousDb = AppDatabaseService.instance;
    final boxes = <String, _InMemoryBox>{};
    final inMemDb = AppDatabaseService.custom(
      hiveInit: () async {},
      hiveBoxOpener: (name) async => boxes.putIfAbsent(name, () => _InMemoryBox(name)),
    );
    await inMemDb.init();
    AppDatabaseService.instance = inMemDb;

    blobStore = FakeBlobStore();
    restartPort = _FakeAppRestartPort();
  });

  tearDown(() async {
    AppDatabaseService.instance = previousDb;
  });

  Widget buildSubject(SettingsProvider provider) {
    return SettingsScope(
      notifier: provider,
      child: MaterialApp(
        home: SettingsScreen(
          appRestartPort: restartPort,
          blobStore: blobStore,
        ),
      ),
    );
  }

  testWidgets('Delete Everything dialog shows exact warning text and Cancel calls nothing',
      (WidgetTester tester) async {
    final provider = SettingsProvider();
    await AppDatabaseService.instance
        .put(AppDatabaseService.boxCharacters, 'keep_key', 'keep_val');

    await tester.pumpWidget(buildSubject(provider));
    await tester.pumpAndSettle();

    final clearBtn = find.text('Delete My Data on This Device');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    expect(find.text('Delete your data on this device?'), findsOneWidget);
    expect(
      find.text(
        "Only your own data in this browser is deleted. Other players' devices and the room data on the server are not changed.\n\n"
        "This permanently deletes everything this app keeps in this browser: characters, campaigns (including the host keys for campaigns you run), homebrew, notes, dice presets, damage calculator builds, minion sessions, map images and settings. It can't be undone.\n\n"
        'If you might want any of it back, use Export Characters & Homebrew and Export Campaign Snapshot first.',
      ),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Delete My Data'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(restartPort.restartCalls, equals(0));
    expect(
      AppDatabaseService.instance.get(AppDatabaseService.boxCharacters, 'keep_key'),
      equals('keep_val'),
    );
  });

  testWidgets('tapping Delete Everything wipes all stores and calls AppRestartPort.restart()',
      (WidgetTester tester) async {
    final provider = SettingsProvider();
    await AppDatabaseService.instance
        .put(AppDatabaseService.boxCharacters, 'wipe_key', 'wipe_val');

    await tester.pumpWidget(buildSubject(provider));
    await tester.pumpAndSettle();

    final clearBtn = find.text('Delete My Data on This Device');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete My Data'));
    await tester.pumpAndSettle();

    expect(restartPort.restartCalls, equals(1));
    expect(
      AppDatabaseService.instance.getKeys(AppDatabaseService.boxCharacters),
      isEmpty,
    );
  });

  testWidgets('failed wipe shows failure message naming failed store and does not restart',
      (WidgetTester tester) async {
    final provider = SettingsProvider();
    blobStore.throwOnClearAll = true;

    await tester.pumpWidget(buildSubject(provider));
    await tester.pumpAndSettle();

    final clearBtn = find.text('Delete My Data on This Device');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete My Data'));
    await tester.pumpAndSettle();

    expect(restartPort.restartCalls, equals(0));
    expect(
      find.text(
        'Some data could not be deleted: blob_store. Nothing was restarted.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'Fix 2.2: production wiring builds SettingsScreen so Delete My Data clears map blobs and restarts once',
      (WidgetTester tester) async {
    sl.reset();
    addTearDown(() {
      sl.reset();
    });
    await initServiceLocator(
      databaseService: AppDatabaseService.instance,
      blobStore: blobStore,
      appRestart: restartPort,
    );

    final sampleBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);
    await blobStore.put(
      BlobRef(
        sha256Hex: sha256.convert(sampleBytes).toString(),
        byteSize: sampleBytes.length,
        width: 1,
        height: 1,
        format: BlobFormat.jpeg,
      ),
      sampleBytes,
      campaignId: 'camp_wiring_test',
    );
    expect(blobStore.count, equals(1));

    final provider = SettingsProvider();
    await tester.pumpWidget(
      SettingsScope(
        notifier: provider,
        child: MaterialApp(
          home: buildProductionSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final clearBtn = find.text('Delete My Data on This Device');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete My Data'));
    await tester.pumpAndSettle();

    expect(blobStore.count, equals(0));
    expect(restartPort.restartCalls, equals(1));
  });

  testWidgets('Export Characters & Homebrew dialog lists every inventory Holds / Does not hold label',
      (WidgetTester tester) async {
    final provider = SettingsProvider();

    await tester.pumpWidget(buildSubject(provider));
    await tester.pumpAndSettle();

    final exportBtn = find.text('Export Characters & Homebrew');
    await tester.scrollUntilVisible(
      exportBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(exportBtn);
    await tester.pumpAndSettle();
    await tester.tap(exportBtn);
    await tester.pumpAndSettle();

    final expectedSummary = buildPersonalBackupSummaryLine();
    expect(find.text(expectedSummary), findsOneWidget);

    final parts = expectedSummary.split('Does not hold:');
    expect(parts.length, equals(2));
    final holdsPart = parts[0];
    final doesNotHoldPart = parts[1];

    for (final entry in kLocalStorageInventory) {
      if (entry.inFullBackup) {
        expect(holdsPart, contains(entry.label));
      } else {
        expect(doesNotHoldPart, contains(entry.label));
      }
    }
  });

  test(
    'Fix 2.3 repo-text bar: old Clear All Data and Delete everything on this device? strings appear nowhere under lib/',
    () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);
      final violations = <String>[];
      for (final file in libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.contains('Clear All Data') ||
              line.contains('Delete everything on this device?')) {
            violations.add('${file.path}:${i + 1}: ${line.trim()}');
          }
        }
      }
      expect(
        violations,
        isEmpty,
        reason: 'Old delete-dialog wording still found under lib/:\n'
            '${violations.join('\n')}',
      );
    },
    tags: ['repo-text'],
  );
}
