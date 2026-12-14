import 'package:meta/meta.dart';

import 'app_database_service.dart';

/// Storage backend backing an entry in [kLocalStorageInventory].
enum LocalStorageStoreKind {
  hiveBox,
  sharedPreferences,
  blobStore,
}

/// Single inventory record describing a local store owned by this application.
@immutable
class LocalStorageInventoryEntry {
  const LocalStorageInventoryEntry({
    required this.id,
    required this.kind,
    required this.label,
    required this.inFullBackup,
    this.reason = '',
    this.containsCampaignSecret = false,
  }) : assert(
          inFullBackup || reason != '',
          'Entries excluded from the personal backup must state a reason.',
        );

  /// Stable store identifier (Hive box name, `shared_preferences`, or `blob_store`).
  final String id;
  final LocalStorageStoreKind kind;

  /// Short user-facing label shown in the personal backup export dialog.
  final String label;

  /// Whether this store's user data is included in the personal backup
  /// ("Export Characters & Homebrew").
  final bool inFullBackup;

  /// One-line explanation when [inFullBackup] is `false`.
  final String reason;

  /// Whether this store holds campaign host secrets (such as `hostKey` or
  /// `hostKeyHash`) that must never appear in the personal backup.
  final bool containsCampaignSecret;
}

/// Canonical inventory of every local store owned by the application.
///
/// Every Hive box in [AppDatabaseService.allBoxNames], SharedPreferences, and
/// the IndexedDB map image store (`BlobStorePort`) is represented here.
const List<LocalStorageInventoryEntry> kLocalStorageInventory =
    <LocalStorageInventoryEntry>[
  LocalStorageInventoryEntry(
    id: AppDatabaseService.boxCharacters,
    kind: LocalStorageStoreKind.hiveBox,
    label: 'characters',
    inFullBackup: true,
  ),
  LocalStorageInventoryEntry(
    id: AppDatabaseService.boxHomebrew,
    kind: LocalStorageStoreKind.hiveBox,
    label: 'homebrew',
    inFullBackup: true,
  ),
  LocalStorageInventoryEntry(
    id: 'shared_preferences',
    kind: LocalStorageStoreKind.sharedPreferences,
    label: 'settings, notes, dice presets, and damage calculator builds',
    inFullBackup: true,
    containsCampaignSecret: true,
  ),
  LocalStorageInventoryEntry(
    id: AppDatabaseService.boxCampaignProfiles,
    kind: LocalStorageStoreKind.hiveBox,
    label: 'campaigns',
    inFullBackup: false,
    reason:
        'Campaigns hold room host metadata and are backed up in Export Campaign Snapshot.',
    containsCampaignSecret: true,
  ),
  LocalStorageInventoryEntry(
    id: AppDatabaseService.boxHomebrewRaw,
    kind: LocalStorageStoreKind.hiveBox,
    label: 'raw homebrew source cache',
    inFullBackup: false,
    reason:
        'Raw import payloads are local-only; parsed homebrew entities are exported.',
  ),
  LocalStorageInventoryEntry(
    id: AppDatabaseService.boxMetadata,
    kind: LocalStorageStoreKind.hiveBox,
    label: 'device metadata',
    inFullBackup: false,
    reason:
        'Device-local metadata (such as replica identity) is never transferred between devices.',
  ),
  LocalStorageInventoryEntry(
    id: 'blob_store',
    kind: LocalStorageStoreKind.blobStore,
    label: 'map images',
    inFullBackup: false,
    reason: 'Map images are omitted from the personal backup because of their size.',
  ),
];

/// Builds the personal backup dialog summary line directly from
/// [kLocalStorageInventory] so the dialog text cannot drift from the stores.
String buildPersonalBackupSummaryLine() {
  final included = kLocalStorageInventory
      .where((e) => e.inFullBackup)
      .map((e) => e.label)
      .join(', ');
  final excluded = kLocalStorageInventory
      .where((e) => !e.inFullBackup)
      .map((e) => e.label)
      .join(', ');
  return 'Holds: $included. Does not hold: $excluded (campaigns are in Export Campaign Snapshot).';
}
