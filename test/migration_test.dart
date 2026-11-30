import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/data/database.dart';
import 'package:ordo/data/repository.dart';

void main() {
  test('a version 1 database upgrades and keeps its lists', () async {
    // The tables exactly as version 1 created them.
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE rank_lists (id TEXT NOT NULL, title TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL, deleted_at INTEGER NULL, PRIMARY KEY (id));
        CREATE TABLE rank_items (id TEXT NOT NULL, list_id TEXT NOT NULL
          REFERENCES rank_lists (id), name TEXT NOT NULL,
          note TEXT NOT NULL DEFAULT '', photo BLOB NULL, rank_key TEXT NULL,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
          deleted_at INTEGER NULL, PRIMARY KEY (id));
        INSERT INTO rank_lists VALUES ('l1', 'Old list', '', 1, 1, NULL);
        INSERT INTO rank_items VALUES ('i1', 'l1', 'With photo', '', x'0102', 'V', 1, 1, NULL);
      ''');
      raw.userVersion = 1;
    }));
    final repo = Repository(db);
    final ranked = await repo.rankedItems('l1');
    expect(ranked.single.name, 'With photo');
    expect(ranked.single.dirty, isTrue); // waits to be uploaded
    expect(ranked.single.photoDirty, isTrue);
    final lists = await db.select(db.rankLists).get();
    expect(lists.single.dirty, isTrue);
    await db.writeState('k', 'v');
    expect(await db.readState('k'), 'v');
    await db.close();
  });
}
