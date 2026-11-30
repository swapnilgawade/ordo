# Ordo

Ordo is an app for building ranked lists. You don't drag a new item into
place. Ordo asks a few "which do you prefer?" questions and works out where the
item belongs, using binary search. Even a 1,000-item list needs at most 10
questions.

It runs on iOS, Android, web, Windows, macOS and Linux from one Flutter codebase.

## What works today

- Create, rename and delete lists
- Add items with a name, a note and a photo
- Rank a new item through comparisons, with **Back**, **Too close** and
  **Undo last answer**
- Stop part-way and the item waits in a "Not ranked yet" tray
- Drag to fine-tune the order, or re-rank an item with questions
- Everything is saved on the device (SQLite) and works offline
- Optional sign-in (email code, Google, Apple) to sync lists across devices
- Read-only share links that open on the web without an account
- Export a list as an image, text or a CSV file

## Cloud setup

Sync and share links use [Supabase](https://supabase.com). Follow
[SUPABASE_SETUP.md](SUPABASE_SETUP.md) once to create the tables and turn on
sign-in. Without an account, the app keeps everything on the device.

The project address and publishable key are in `lib/config.dart`. The
publishable key is meant to ship in the app: the database's row-level security
rules decide what it can reach. Never put the service role key in the app.

To check the privacy rules locally: `supabase/tests/run.sh` (needs Postgres).

## How it is built

| Folder | What it holds |
| --- | --- |
| `lib/ranking/` | `InsertionSession` (the binary-search question flow) and `rank_key.dart` (sortable position keys) |
| `lib/data/` | Drift database tables and the `Repository` that screens use |
| `lib/sync/` | `SyncEngine` (push and pull, newest edit wins), the Supabase connection and sign-in |
| `lib/share/` | Share links and text/CSV export |
| `supabase/` | Database setup script and privacy-rule tests |
| `lib/screens/` | Home, list, item editor and compare screens |
| `lib/widgets/` | Shared pieces such as the raised card and item photo |
| `web/` | `sqlite3.wasm` and `drift_worker.js`, which the web build needs for storage |

Each item stores its position as a sortable string key. Moving or inserting an
item changes only that item's key, which keeps sync simple later.

## Running it

Install [Flutter](https://docs.flutter.dev/get-started/install) (stable, 3.50 or
newer), then:

```sh
flutter pub get
dart run build_runner build   # regenerates lib/data/database.g.dart after table changes
flutter run                   # pick a device: Chrome, macOS, an emulator, ...
flutter test
```

To build the website:

```sh
flutter build web --release
```

The web files `sqlite3.wasm` (sqlite3 3.9.2) and `drift_worker.js` (drift 2.35.4)
must match the package versions in `pubspec.lock`. When upgrading drift or
sqlite3, download the matching files from their GitHub releases.
