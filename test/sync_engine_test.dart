import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/data/database.dart';
import 'package:ordo/data/repository.dart';
import 'package:ordo/sync/sync_engine.dart';

import 'support/fake_remote.dart';

/// One device: its own database, repository and sync engine.
class Device {
  Device(FakeRemote remote, DateTime Function() clock)
    : db = AppDatabase(NativeDatabase.memory()) {
    repo = Repository(db, clock: clock);
    engine = SyncEngine(db, remote);
  }
  final AppDatabase db;
  late final Repository repo;
  late final SyncEngine engine;

  Future<List<String>> names(String listId) async =>
      (await repo.rankedItems(listId)).map((i) => i.name).toList();

  Future<void> append(String listId, String name, {Uint8List? photo}) async {
    final id = await repo.addItem(listId, name, photo: photo);
    final ranked = await repo.rankedItems(listId);
    await repo.placeAt(id, ranked, ranked.length);
  }
}

void main() {
  late FakeRemote remote;
  late DateTime now;
  late Device phone;
  late Device laptop;

  DateTime clock() => now = now.add(const Duration(seconds: 1));

  setUp(() {
    remote = FakeRemote();
    now = DateTime(2026, 11, 30, 10);
    phone = Device(remote, clock);
    laptop = Device(remote, clock);
  });
  tearDown(() async {
    await phone.db.close();
    await laptop.db.close();
  });

  test('a list made on one device appears on another', () async {
    final listId = await phone.repo.createList('Best films');
    await phone.append(listId, 'Heat');
    await phone.append(listId, 'Alien');
    await phone.engine.sync();
    await laptop.engine.sync();

    final summaries = await laptop.repo.watchListSummaries().first;
    expect(summaries.single.list.title, 'Best films');
    expect(await laptop.names(listId), ['Heat', 'Alien']);
  });

  test('synced rows are no longer marked as changed', () async {
    final listId = await phone.repo.createList('A');
    await phone.append(listId, 'x');
    await phone.engine.sync();
    final lists = await phone.db.select(phone.db.rankLists).get();
    final items = await phone.db.select(phone.db.rankItems).get();
    expect(lists.every((l) => !l.dirty), isTrue);
    expect(items.every((i) => !i.dirty), isTrue);
  });

  test('a reorder and a rename travel both ways', () async {
    final listId = await phone.repo.createList('Letters');
    for (final n in ['a', 'b', 'c']) {
      await phone.append(listId, n);
    }
    await phone.engine.sync();
    await laptop.engine.sync();

    // Laptop moves "c" to the top; phone renames the list.
    final ranked = await laptop.repo.rankedItems(listId);
    await laptop.repo.placeAt(ranked[2].id, ranked.sublist(0, 2), 0);
    await phone.repo.renameList(listId, 'ABC');
    await laptop.engine.sync();
    await phone.engine.sync();
    await laptop.engine.sync();

    expect(await phone.names(listId), ['c', 'a', 'b']);
    final laptopLists = await laptop.repo.watchListSummaries().first;
    expect(laptopLists.single.list.title, 'ABC');
  });

  test('the newest edit wins when both devices change the same item', () async {
    final listId = await phone.repo.createList('L');
    await phone.append(listId, 'old');
    await phone.engine.sync();
    await laptop.engine.sync();
    final itemId = (await phone.repo.rankedItems(listId)).single.id;

    await phone.repo.updateItem(itemId, name: 'phone edit'); // earlier
    await laptop.repo.updateItem(itemId, name: 'laptop edit'); // later
    // The later edit reaches the server first; the earlier one arrives late.
    await laptop.engine.sync();
    await phone.engine.sync();
    await laptop.engine.sync();

    expect(await phone.names(listId), ['laptop edit']);
    expect(await laptop.names(listId), ['laptop edit']);
  });

  test('an unsent newer local change is not overwritten by a pull', () async {
    final listId = await phone.repo.createList('L');
    await phone.append(listId, 'v1');
    await phone.engine.sync();
    await laptop.engine.sync();
    final itemId = (await phone.repo.rankedItems(listId)).single.id;

    await laptop.repo.updateItem(itemId, name: 'v2');
    await laptop.engine.sync();
    await phone.repo.updateItem(itemId, name: 'v3'); // newer, not yet sent
    await phone.engine.sync();

    expect(await phone.names(listId), ['v3']);
    expect(remote.items[itemId]!['name'], 'v3');
  });

  test('deleting a list removes it everywhere', () async {
    final listId = await phone.repo.createList('Temp');
    await phone.append(listId, 'x');
    await phone.engine.sync();
    await laptop.engine.sync();
    await laptop.repo.deleteList(listId);
    await laptop.engine.sync();
    await phone.engine.sync();
    expect(await phone.repo.watchListSummaries().first, isEmpty);
    expect(await phone.names(listId), isEmpty);
  });

  test('photos upload, download, change and get removed', () async {
    final listId = await phone.repo.createList('Pics');
    await phone.append(listId, 'cat', photo: Uint8List.fromList([1, 2, 3]));
    await phone.engine.sync();
    await laptop.engine.sync();
    final itemId = (await laptop.repo.rankedItems(listId)).single.id;
    expect((await laptop.repo.item(itemId))!.photo, [1, 2, 3]);
    expect(remote.photos, hasLength(1));

    await laptop.repo.updateItem(itemId, photo: Uint8List.fromList([9]));
    await laptop.engine.sync();
    await phone.engine.sync();
    expect((await phone.repo.item(itemId))!.photo, [9]);
    expect(remote.photos.values.single, [9]); // old photo deleted

    await phone.repo.updateItem(itemId, clearPhoto: true);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect((await laptop.repo.item(itemId))!.photo, isNull);
    expect(remote.photos, isEmpty);
  });

  test('syncing twice with no changes sends nothing new', () async {
    final listId = await phone.repo.createList('L');
    await phone.append(listId, 'x');
    await phone.engine.sync();
    final stamp = remote.items.values.single['server_updated_at'];
    await phone.engine.sync();
    expect(remote.items.values.single['server_updated_at'], stamp);
  });

  test('un-ranking an item syncs as "not ranked yet"', () async {
    final listId = await phone.repo.createList('L');
    await phone.append(listId, 'x');
    await phone.engine.sync();
    await laptop.engine.sync();
    final itemId = (await phone.repo.rankedItems(listId)).single.id;
    await phone.repo.unrank(itemId);
    await phone.engine.sync();
    await laptop.engine.sync();
    expect(await laptop.names(listId), isEmpty);
    expect((await laptop.repo.item(itemId))!.rankKey, isNull);
  });
}
