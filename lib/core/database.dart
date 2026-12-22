import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

Future<Database> openTripDatabase({
  DatabaseFactory? factory,
  String? location,
}) async {
  final backend = factory ?? databaseFactory;
  return backend.openDatabase(
    location ?? path.join(await backend.getDatabasesPath(), 'vdorogu.db'),
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        for (final statement in _schema) {
          await db.execute(statement);
        }
      },
    ),
  );
}

const _schema = [
  '''CREATE TABLE trips (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL CHECK(length(trim(title)) > 0),
    start_day INTEGER NOT NULL,
    end_day INTEGER NOT NULL CHECK(end_day >= start_day),
    season TEXT NOT NULL, transport TEXT NOT NULL, format TEXT NOT NULL,
    budget INTEGER CHECK(budget IS NULL OR budget >= 0)
  )''',
  '''CREATE TABLE people (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    name TEXT NOT NULL CHECK(length(trim(name)) > 0),
    UNIQUE(trip_id, id)
  )''',
  '''CREATE TABLE packing (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    title TEXT NOT NULL CHECK(length(trim(title)) > 0), category TEXT NOT NULL,
    quantity INTEGER NOT NULL CHECK(quantity > 0),
    packed INTEGER NOT NULL CHECK(packed IN (0, 1)),
    owner_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
    FOREIGN KEY(trip_id, owner_id) REFERENCES people(trip_id, id)
  )''',
  '''CREATE TABLE expenses (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    title TEXT NOT NULL CHECK(length(trim(title)) > 0),
    amount INTEGER NOT NULL CHECK(amount > 0), category TEXT NOT NULL,
    day INTEGER NOT NULL, payer_id INTEGER NOT NULL,
    UNIQUE(trip_id, id),
    FOREIGN KEY(trip_id, payer_id) REFERENCES people(trip_id, id)
  )''',
  '''CREATE TABLE expense_people (
    trip_id INTEGER NOT NULL,
    expense_id INTEGER NOT NULL,
    person_id INTEGER NOT NULL,
    PRIMARY KEY(expense_id, person_id),
    FOREIGN KEY(trip_id, expense_id) REFERENCES expenses(trip_id, id) ON DELETE CASCADE,
    FOREIGN KEY(trip_id, person_id) REFERENCES people(trip_id, id)
  )''',
  '''CREATE TABLE plans (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    day INTEGER NOT NULL, title TEXT NOT NULL CHECK(length(trim(title)) > 0),
    minute INTEGER NOT NULL CHECK(minute BETWEEN 0 AND 1439),
    done INTEGER NOT NULL CHECK(done IN (0, 1))
  )''',
  '''CREATE TABLE notes (
    trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    day INTEGER NOT NULL, note TEXT NOT NULL,
    PRIMARY KEY(trip_id, day)
  )''',
  '''CREATE TABLE photos (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    trip_id INTEGER NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    day INTEGER NOT NULL, local_path TEXT NOT NULL UNIQUE
  )''',
  'CREATE INDEX packing_trip ON packing(trip_id)',
  'CREATE INDEX plans_trip_day ON plans(trip_id, day, minute)',
  'CREATE INDEX photos_trip_day ON photos(trip_id, day)',
  'CREATE INDEX expense_person ON expense_people(trip_id, person_id)',
];
