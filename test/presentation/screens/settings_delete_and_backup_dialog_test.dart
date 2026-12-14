import 'package:dangerously_nerdy_5e_toolkit/application/blob/blob_store_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/application/ports/app_restart_port.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/di/injection_container.dart' as di;
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/app_database_service.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/persistence/local_storage_inventory.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/providers/settings_provider.dart';
import 'package:dangerously_nerdy_5e_toolkit/presentation/screens/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    if (di.sl.isRegistered<BlobStorePort>()) {
      di.sl.unregister<BlobStorePort>();
    }
    if (di.sl.isRegistered<AppRestartPort>()) {
      di.sl.unregister<AppRestartPort>();
    }
    di.sl.registerSingleton<BlobStorePort>(blobStore);
    di.sl.registerSingleton<AppRestartPort>(restartPort);
  });

  tearDown(() async {
    if (di.sl.isRegistered<BlobStorePort>()) {
      di.sl.unregister<BlobStorePort>();
    }
    if (di.sl.isRegistered<AppRestartPort>()) {
      di.sl.unregister<AppRestartPort>();
    }
    AppDatabaseService.instance = previousDb;
  });

  Widget buildSubject(SettingsProvider provider) {
    return SettingsScope(
      notifier: provider,
      child: const MaterialApp(
        home: SettingsScreen(),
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

    final clearBtn = find.text('Clear All Data');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    expect(find.text('Delete everything on this device?'), findsOneWidget);
    expect(
      find.text(
        "This permanently deletes everything this app keeps in this browser: characters, campaigns (including the host keys for campaigns you run), homebrew, notes, dice presets, damage calculator builds, minion sessions, map images and settings. It can't be undone.\n\n"
        "It does not delete room data on the server or anything on other players' devices.\n\n"
        'If you might want any of it back, use Export Characters & Homebrew and Export Campaign Snapshot first.',
      ),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Delete Everything'), findsOneWidget);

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

    final clearBtn = find.text('Clear All Data');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Everything'));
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

    final clearBtn = find.text('Clear All Data');
    await tester.scrollUntilVisible(
      clearBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearBtn);
    await tester.pumpAndSettle();
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Everything'));
    await tester.pumpAndSettle();

    expect(restartPort.restartCalls, equals(0));
    expect(
      find.text(
        'Some data could not be deleted: blob_store. Nothing was restarted.',
      ),
      findsOneWidget,
    );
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
}
