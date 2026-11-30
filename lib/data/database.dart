import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// A ranked list, such as "Best films".
@DataClassName('RankList')
class RankLists extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Set instead of removing the row, so deletes can sync later.
  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// True when this row has changes the cloud has not seen yet.
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// One entry in a list.
@DataClassName('RankItem')
class RankItems extends Table {
  TextColumn get id => text()();
  TextColumn get listId => text().references(RankLists, #id)();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// A resized photo, stored with the item so it works on every platform.
  BlobColumn get photo => blob().nullable()();

  /// Sortable position key. Null means the item is not ranked yet.
  TextColumn get rankKey => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// True when this row has changes the cloud has not seen yet.
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  /// Where the photo lives in cloud storage, once uploaded.
  TextColumn get photoPath => text().nullable()();

  /// True when the photo was added, replaced or removed since the last sync.
  BoolColumn get photoDirty => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Small key-value store for sync bookkeeping (signed-in user, cursors).
class SyncStates extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [RankLists, RankItems, SyncStates])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openDefault());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // Version 2 adds sync tracking. Existing rows start as unsynced.
        await m.addColumn(rankLists, rankLists.dirty);
        await m.addColumn(rankItems, rankItems.dirty);
        await m.addColumn(rankItems, rankItems.photoPath);
        await m.addColumn(rankItems, rankItems.photoDirty);
        await m.createTable(syncStates);
        await customStatement(
          'UPDATE rank_items SET photo_dirty = 1 WHERE photo IS NOT NULL',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Removes everything stored on this device (used when signing out).
  Future<void> wipe() => transaction(() async {
    await delete(rankItems).go();
    await delete(rankLists).go();
    await delete(syncStates).go();
  });

  Future<String?> readState(String key) async => (await (select(
    syncStates,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> writeState(String key, String? value) async {
    if (value == null) {
      await (delete(syncStates)..where((s) => s.key.equals(key))).go();
    } else {
      await into(syncStates).insertOnConflictUpdate(
        SyncStatesCompanion.insert(key: key, value: value),
      );
    }
  }

  static QueryExecutor _openDefault() {
    return driftDatabase(
      name: 'ordo',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
