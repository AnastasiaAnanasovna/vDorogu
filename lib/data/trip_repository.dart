import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../domain/models.dart';
import '../domain/packing_rule_engine.dart';

typedef _Row = Map<String, Object?>;

int _day(DateTime date) => calendarDate(date).millisecondsSinceEpoch;
DateTime _date(_Row row, [String key = 'day']) =>
    DateTime.fromMillisecondsSinceEpoch(row[key] as int, isUtc: true);

class TripRepository {
  TripRepository(this._db);
  final Database _db;

  Future<List<TripOverview>> listTrips() async {
    final rows = await _db.rawQuery(
      '''SELECT t.*, coalesce(p.item_count, 0) AS items,
         coalesce(p.packed_count, 0) AS packed, coalesce(e.spent, 0) AS spent
      FROM trips t
      LEFT JOIN (SELECT trip_id, count(*) AS item_count, sum(packed) AS packed_count
        FROM packing GROUP BY trip_id) p ON p.trip_id = t.id
      LEFT JOIN (SELECT trip_id, sum(amount) AS spent
        FROM expenses GROUP BY trip_id) e ON e.trip_id = t.id
      ORDER BY t.start_day DESC, t.id DESC''',
    );
    return [
      for (final row in rows)
        TripOverview(
          trip: _trip(row),
          itemCount: row['items'] as int,
          packedCount: row['packed'] as int,
          spentKopecks: row['spent'] as int,
        ),
    ];
  }

  Future<TripDetails> load(int tripId) => _db.transaction((tx) async {
    final trips = await tx.query('trips', where: 'id = ?', whereArgs: [tripId]);
    final people = await _rows(tx, 'people', tripId);
    final packing = await _rows(tx, 'packing', tripId);
    final expenses = await _rows(
      tx,
      'expenses',
      tripId,
      orderBy: 'day DESC, id DESC',
    );
    final beneficiaries = <int, List<int>>{};
    for (final row in await _rows(
      tx,
      'expense_people',
      tripId,
      orderBy: 'person_id',
    )) {
      beneficiaries
          .putIfAbsent(row['expense_id'] as int, () => [])
          .add(row['person_id'] as int);
    }
    final plans = await _rows(tx, 'plans', tripId, orderBy: 'day, minute, id');
    final notes = await _rows(tx, 'notes', tripId, orderBy: 'day');
    final photos = await _rows(tx, 'photos', tripId);
    return TripDetails(
      trip: _trip(trips.single),
      participants: people.map(_participant),
      packing: packing.map(_packing),
      expenses: expenses.map((row) => _expense(row, beneficiaries[row['id']]!)),
      plans: plans.map(_plan),
      notes: {for (final row in notes) _date(row): row['note'] as String},
      photos: [
        for (final row in photos)
          DayPhoto(
            id: row['id'] as int,
            date: _date(row),
            localPath: row['local_path'] as String,
          ),
      ],
    );
  });

  Future<int> saveTrip(Trip trip, List<Participant> participants) =>
      _db.transaction((tx) async {
        if (participants.isEmpty) {
          throw StateError('Добавьте хотя бы одного участника.');
        }
        final id = trip.id;
        if (id == null) {
          final newId = await tx.insert('trips', _tripValues(trip));
          final people = [
            for (final person in participants)
              await _save(tx, 'people', newId, null, {'name': person.name}),
          ];
          for (final item in const PackingRuleEngine().generate(
            trip,
            participantIds: people,
          )) {
            await _savePacking(
              tx,
              newId,
              item,
              personal: item.assignedParticipantId != null,
            );
          }
          return newId;
        }
        for (final table in ['plans', 'notes', 'photos']) {
          final excluded = await tx.query(
            table,
            columns: ['day'],
            where: 'trip_id = ? AND (day < ? OR day > ?)',
            whereArgs: [id, _day(trip.start), _day(trip.end)],
            limit: 1,
          );
          if (excluded.isNotEmpty) {
            throw StateError(
              'Новые даты исключают дни с планами, заметками или фото.',
            );
          }
        }
        final existing = (await _rows(
          tx,
          'people',
          id,
        )).map((row) => row['id'] as int).toSet();
        final retained = participants
            .map((person) => person.id)
            .whereType<int>()
            .toSet();
        if (!existing.containsAll(retained)) {
          throw StateError('Участник относится к другой поездке.');
        }
        for (final personId in existing.difference(retained)) {
          final references = await tx.rawQuery(
            '''SELECT 1 FROM expenses WHERE trip_id = ? AND payer_id = ?
        UNION ALL SELECT 1 FROM expense_people WHERE trip_id = ? AND person_id = ? LIMIT 1''',
            [id, personId, id, personId],
          );
          if (references.isNotEmpty) {
            throw StateError(
              'Участник есть в расходах. Сначала измените связанные расходы.',
            );
          }
          await tx.delete(
            'packing',
            where: 'trip_id = ? AND owner_id = ? AND personal = 1',
            whereArgs: [id, personId],
          );
          await tx.delete(
            'people',
            where: 'id = ? AND trip_id = ?',
            whereArgs: [personId, id],
          );
        }
        final added = <int>[];
        for (final participant in participants) {
          final personId = await _save(tx, 'people', id, participant.id, {
            'name': participant.name,
          });
          if (participant.id == null) added.add(personId);
        }
        if (added.isNotEmpty) {
          for (final item in const PackingRuleEngine().generate(
            trip,
            participantIds: added,
          )) {
            if (item.assignedParticipantId != null) {
              await _savePacking(tx, id, item, personal: true);
            }
          }
        }
        await tx.update(
          'trips',
          _tripValues(trip),
          where: 'id = ?',
          whereArgs: [id],
        );
        return id;
      });

  Future<List<String>> deleteTrip(int tripId) => _db.transaction((tx) async {
    final photos = await _rows(tx, 'photos', tripId);
    await tx.delete('trips', where: 'id = ?', whereArgs: [tripId]);
    return [for (final row in photos) row['local_path'] as String];
  });

  Future<void> savePacking(int tripId, PackingItem item) =>
      _savePacking(_db, tripId, item);

  Future<void> setPacked(int tripId, int itemId, bool packed) async {
    await _db.update(
      'packing',
      {'packed': packed ? 1 : 0},
      where: 'id = ? AND trip_id = ?',
      whereArgs: [itemId, tripId],
    );
  }

  Future<void> deletePacking(int tripId, int itemId) =>
      _delete('packing', tripId, itemId);

  Future<void> saveExpense(int tripId, Expense expense) =>
      _db.transaction((tx) => _saveExpense(tx, tripId, expense));

  Future<void> deleteExpense(int tripId, int expenseId) =>
      _delete('expenses', tripId, expenseId);

  Future<void> savePlan(int tripId, PlanItem plan) =>
      _savePlan(_db, tripId, plan);

  Future<void> setPlanDone(int tripId, int planId, bool done) async {
    await _db.update(
      'plans',
      {'done': done ? 1 : 0},
      where: 'id = ? AND trip_id = ?',
      whereArgs: [planId, tripId],
    );
  }

  Future<void> deletePlan(int tripId, int planId) =>
      _delete('plans', tripId, planId);

  Future<void> saveNote(int tripId, DateTime date, String note) async {
    if (note.trim().isEmpty) {
      await _db.delete(
        'notes',
        where: 'trip_id = ? AND day = ?',
        whereArgs: [tripId, _day(date)],
      );
    } else {
      await _db.insert('notes', {
        'trip_id': tripId,
        'day': _day(date),
        'note': note.trim(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> addPhoto(
    int tripId,
    DateTime date,
    String localPath, {
    Uint8List? contents,
  }) => _db.transaction((tx) async {
    final photoId = await tx.insert('photos', {
      'trip_id': tripId,
      'day': _day(date),
      'local_path': localPath,
    });
    if (contents != null) {
      await tx.insert('photo_contents', {
        'photo_id': photoId,
        'contents': contents,
      });
    }
  });

  Future<Uint8List> loadPhotoContents(String localPath) async {
    final rows = await _db.rawQuery(
      '''SELECT contents FROM photo_contents
         JOIN photos ON photos.id = photo_contents.photo_id
         WHERE photos.local_path = ?''',
      [localPath],
    );
    if (rows.isEmpty) throw StateError('Фото недоступно');
    return rows.single['contents'] as Uint8List;
  }

  Future<void> deletePhoto(int tripId, int photoId) =>
      _delete('photos', tripId, photoId);

  Future<Set<String>> photoPaths() async => {
    for (final row in await _db.query('photos', columns: ['local_path']))
      row['local_path'] as String,
  };

  Future<int> createDemo(DateTime now) => _db.transaction((tx) async {
    final today = calendarDate(now);
    final yesterday = today.subtract(const Duration(days: 1));
    final tomorrow = today.add(const Duration(days: 1));
    final season = switch (today.month) {
      12 || 1 || 2 => Season.winter,
      3 || 4 || 5 => Season.spring,
      6 || 7 || 8 => Season.summer,
      _ => Season.autumn,
    };
    final trip = Trip(
      title: 'Три дня в Казани',
      start: yesterday,
      end: tomorrow,
      season: season,
      transport: Transport.train,
      format: TripFormat.city,
      budgetKopecks: 1800000,
    );
    final id = await tx.insert('trips', _tripValues(trip));
    final people = [
      for (final name in ['Я', 'Аня', 'Максим'])
        await tx.insert('people', {'trip_id': id, 'name': name}),
    ];
    for (final (index, item)
        in const PackingRuleEngine()
            .generate(trip, participantIds: people)
            .indexed) {
      await _savePacking(
        tx,
        id,
        PackingItem(
          title: item.title,
          category: item.category,
          quantity: item.quantity,
          isPacked: index.isEven,
          assignedParticipantId:
              item.assignedParticipantId ??
              (index % 4 == 0 ? null : people[index % 3]),
        ),
        personal: item.assignedParticipantId != null,
      );
    }
    for (final (index, (title, amount, category, date)) in [
      ('Билеты на поезд', 720000, ExpenseCategory.transport, yesterday),
      ('Апартаменты', 540000, ExpenseCategory.lodging, yesterday),
      ('Ужин на Баумана', 185000, ExpenseCategory.food, today),
    ].indexed) {
      await _saveExpense(
        tx,
        id,
        Expense(
          title: title,
          amountKopecks: amount,
          category: category,
          date: date,
          payerId: people[index],
          participantIds: people,
        ),
      );
    }
    for (final (date, time, title, done) in [
      (yesterday, 630, 'Заселение и прогулка по улице Баумана', true),
      (today, 660, 'Посетить Казанский кремль', false),
      (tomorrow, 1020, 'Отправиться на вокзал', false),
    ]) {
      await _savePlan(
        tx,
        id,
        PlanItem(date: date, title: title, minuteOfDay: time, isDone: done),
      );
    }
    await tx.insert('notes', {
      'trip_id': id,
      'day': _day(yesterday),
      'note': 'Прогулялись по центру и попробовали эчпочмак.',
    });
    return id;
  });

  Future<void> _delete(String table, int tripId, int id) async {
    await _db.delete(
      table,
      where: 'id = ? AND trip_id = ?',
      whereArgs: [id, tripId],
    );
  }
}

Future<List<_Row>> _rows(
  DatabaseExecutor db,
  String table,
  int tripId, {
  String orderBy = 'id',
}) => db.query(
  table,
  where: 'trip_id = ?',
  whereArgs: [tripId],
  orderBy: orderBy,
);

Future<int> _save(
  DatabaseExecutor db,
  String table,
  int tripId,
  int? id,
  _Row values,
) async {
  if (id == null) return db.insert(table, {'trip_id': tripId, ...values});
  final count = await db.update(
    table,
    values,
    where: 'id = ? AND trip_id = ?',
    whereArgs: [id, tripId],
  );
  if (count != 1) throw StateError('Запись больше недоступна.');
  return id;
}

Future<void> _savePacking(
  DatabaseExecutor db,
  int tripId,
  PackingItem item, {
  bool personal = false,
}) async {
  if (item.id != null) {
    final count = await db.rawUpdate(
      '''UPDATE packing SET
      personal = CASE WHEN owner_id IS ? AND title = ? AND category = ? THEN personal ELSE 0 END,
      title = ?, category = ?, quantity = ?, packed = ?, owner_id = ?
      WHERE id = ? AND trip_id = ?''',
      [
        item.assignedParticipantId,
        item.title,
        item.category.name,
        item.title,
        item.category.name,
        item.quantity,
        item.isPacked ? 1 : 0,
        item.assignedParticipantId,
        item.id,
        tripId,
      ],
    );
    if (count != 1) throw StateError('Запись больше недоступна.');
    return;
  }
  await db.insert('packing', {
    'trip_id': tripId,
    'title': item.title,
    'category': item.category.name,
    'quantity': item.quantity,
    'packed': item.isPacked ? 1 : 0,
    'owner_id': item.assignedParticipantId,
    'personal': personal ? 1 : 0,
  });
}

Future<void> _saveExpense(DatabaseExecutor db, int tripId, Expense item) async {
  final id = await _save(db, 'expenses', tripId, item.id, {
    'title': item.title,
    'category': item.category.name,
    'amount': item.amountKopecks,
    'day': _day(item.date),
    'payer_id': item.payerId,
  });
  await db.delete(
    'expense_people',
    where: 'expense_id = ? AND trip_id = ?',
    whereArgs: [id, tripId],
  );
  for (final personId in item.participantIds) {
    await db.insert('expense_people', {
      'trip_id': tripId,
      'expense_id': id,
      'person_id': personId,
    });
  }
}

Future<void> _savePlan(DatabaseExecutor db, int tripId, PlanItem item) async {
  await _save(db, 'plans', tripId, item.id, {
    'title': item.title,
    'day': _day(item.date),
    'minute': item.minuteOfDay,
    'done': item.isDone ? 1 : 0,
  });
}

_Row _tripValues(Trip trip) => {
  'title': trip.title,
  'start_day': _day(trip.start),
  'end_day': _day(trip.end),
  'season': trip.season.name,
  'transport': trip.transport.name,
  'format': trip.format.name,
  'budget': trip.budgetKopecks,
};

Trip _trip(_Row row) => Trip(
  id: row['id'] as int,
  title: row['title'] as String,
  start: _date(row, 'start_day'),
  end: _date(row, 'end_day'),
  season: Season.values.byName(row['season'] as String),
  transport: Transport.values.byName(row['transport'] as String),
  format: TripFormat.values.byName(row['format'] as String),
  budgetKopecks: row['budget'] as int?,
);

Participant _participant(_Row row) =>
    Participant(id: row['id'] as int, name: row['name'] as String);

PackingItem _packing(_Row row) => PackingItem(
  id: row['id'] as int,
  title: row['title'] as String,
  quantity: row['quantity'] as int,
  category: PackingCategory.values.byName(row['category'] as String),
  isPacked: row['packed'] == 1,
  assignedParticipantId: row['owner_id'] as int?,
);

Expense _expense(_Row row, Iterable<int> people) => Expense(
  id: row['id'] as int,
  title: row['title'] as String,
  amountKopecks: row['amount'] as int,
  category: ExpenseCategory.values.byName(row['category'] as String),
  date: _date(row),
  payerId: row['payer_id'] as int,
  participantIds: people,
);

PlanItem _plan(_Row row) => PlanItem(
  id: row['id'] as int,
  title: row['title'] as String,
  date: _date(row),
  minuteOfDay: row['minute'] as int,
  isDone: row['done'] == 1,
);
