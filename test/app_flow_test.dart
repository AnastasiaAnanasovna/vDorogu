import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite3/open.dart';
import 'package:vdorogu/core/database.dart';
import 'package:vdorogu/core/theme.dart';
import 'package:vdorogu/data/photo_storage.dart';
import 'package:vdorogu/data/trip_repository.dart';
import 'package:vdorogu/domain/models.dart';
import 'package:vdorogu/domain/packing_rule_engine.dart';
import 'package:vdorogu/presentation/common.dart';
import 'package:vdorogu/presentation/home_screen.dart';
import 'package:vdorogu/presentation/packing_tab.dart';
import 'package:vdorogu/presentation/trip_store.dart';

void main() {
  late Database db;
  late TripRepository repository;
  final today = calendarDate(DateTime.now());

  setUpAll(() async {
    if (Platform.isWindows) {
      open.overrideFor(
        OperatingSystem.windows,
        () => DynamicLibrary.open('winsqlite3.dll'),
      );
    }
    await initializeDateFormatting('ru_RU');
  });

  setUp(() async {
    db = await openTripDatabase(
      factory: createDatabaseFactoryFfi(noIsolate: true),
      location: inMemoryDatabasePath,
    );
    repository = TripRepository(db);
  });

  tearDown(() async => db.close());

  test('демо сохраняется, а удаление очищает связанные записи', () async {
    final id = await repository.createDemo(today);
    final details = await repository.load(id);
    expect(details.trip.dayCount, 3);
    expect(details.participants.map((item) => item.name), [
      'Я',
      'Аня',
      'Максим',
    ]);
    expect(
      details.packing.any((item) => item.assignedParticipantId != null),
      isTrue,
    );
    expect(details.expenses, hasLength(3));
    final participantIds = details.participants.map((p) => p.id).toSet();
    for (final title in ['Паспорт', 'Зубная щётка']) {
      final items = details.packing.where((item) => item.title == title);
      expect(items, hasLength(3));
      expect(
        items.map((item) => item.assignedParticipantId).toSet(),
        participantIds,
      );
    }
    expect(
      details.packing.where((item) => item.title == 'Пластыри'),
      hasLength(1),
    );
    expect(details.plans, hasLength(3));
    final overview = (await repository.listTrips()).single;
    expect(overview.spentKopecks, 1445000);
    expect(overview.packedCount, details.packedCount);
    final photoBytes = Uint8List.fromList([17, 42, 255]);
    await repository.addPhoto(id, today, 'demo-photo', contents: photoBytes);
    expect(await repository.loadPhotoContents('demo-photo'), photoBytes);
    expect(await repository.deleteTrip(id), ['demo-photo']);
    expect(await repository.listTrips(), isEmpty);
    for (final table in [
      'people',
      'packing',
      'expenses',
      'expense_people',
      'plans',
      'notes',
      'photos',
      'photo_contents',
    ]) {
      expect(await db.query(table), isEmpty, reason: table);
    }
  });

  test(
    'при удалении участника убираются личные копии, общие вещи сохраняются',
    () async {
      final id = await repository.createDemo(today);
      final details = await repository.load(id);
      final removed = details.participants.last;
      final retained = details.participants.take(2).toList();
      await expectLater(
        repository.saveTrip(details.trip, retained),
        throwsStateError,
      );
      expect((await repository.load(id)).participants, hasLength(3));
      for (final expense in details.expenses) {
        await repository.deleteExpense(id, expense.id!);
      }
      await repository.saveTrip(details.trip, [
        Participant(id: retained.first.id, name: 'Переименован'),
        retained.last,
      ]);
      final revised = await repository.load(id);
      expect(revised.participants.first.name, 'Переименован');
      final removedPersonal = details.packing.where(
        (item) =>
            item.assignedParticipantId == removed.id &&
            PackingRuleEngine.personalRules[item.title] == item.category,
      );
      expect(
        revised.packing.length,
        details.packing.length - removedPersonal.length,
      );
      expect(
        revised.packing.any((item) => item.assignedParticipantId == removed.id),
        isFalse,
      );
    },
  );

  test(
    'новый участник получает свой список без сброса старых отметок',
    () async {
      final id = await repository.createDemo(today);
      final details = await repository.load(id);
      final passports = details.packing.where(
        (item) => item.title == 'Паспорт',
      );
      final first = passports.first;
      await repository.setPacked(id, first.id!, true);
      await repository.saveTrip(details.trip, [
        ...details.participants,
        Participant(name: 'Оля'),
      ]);
      final revised = await repository.load(id);
      final revisedPassports = revised.packing.where(
        (item) => item.title == 'Паспорт',
      );
      expect(revisedPassports, hasLength(4));
      expect(
        revisedPassports.firstWhere((item) => item.id == first.id).isPacked,
        isTrue,
      );
      final added = revised.participants.last.id;
      expect(
        revisedPassports
            .singleWhere((item) => item.assignedParticipantId == added)
            .isPacked,
        isFalse,
      );
      expect(
        revised.packing.where((item) => item.title == 'Пластыри'),
        hasLength(1),
      );
    },
  );

  test(
    'обновление старого чек-листа сохраняет отметку с известным владельцем',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'vdorogu-migration-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final factory = createDatabaseFactoryFfi(noIsolate: true);
      final location = '${folder.path}${Platform.pathSeparator}migration.db';
      final legacy = await factory.openDatabase(
        location,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (oldDb, _) async {
            await oldDb.execute(
              'CREATE TABLE people (id INTEGER PRIMARY KEY, trip_id INTEGER)',
            );
            await oldDb.execute(
              '''CREATE TABLE packing (id INTEGER PRIMARY KEY, trip_id INTEGER,
          title TEXT, category TEXT, quantity INTEGER, packed INTEGER, owner_id INTEGER)''',
            );
          },
        ),
      );
      try {
        for (final id in [11, 12, 13]) {
          await legacy.insert('people', {'id': id, 'trip_id': 1});
        }
        await legacy.insert('packing', {
          'id': 1,
          'trip_id': 1,
          'title': 'Паспорт',
          'category': 'documents',
          'quantity': 1,
          'packed': 1,
          'owner_id': 12,
        });
        await legacy.insert('packing', {
          'id': 2,
          'trip_id': 1,
          'title': 'Зубная щётка',
          'category': 'hygiene',
          'quantity': 1,
          'packed': 1,
        });
        await legacy.insert('packing', {
          'id': 3,
          'trip_id': 1,
          'title': 'Пластыри',
          'category': 'medicine',
          'quantity': 1,
          'packed': 1,
        });
      } finally {
        await legacy.close();
      }
      final upgraded = await openTripDatabase(
        factory: factory,
        location: location,
      );
      addTearDown(upgraded.close);
      final rows = await upgraded.query('packing');
      for (final title in ['Паспорт', 'Зубная щётка']) {
        final personal = rows.where((row) => row['title'] == title);
        expect(personal, hasLength(3));
        expect(personal.map((row) => row['owner_id']).toSet(), {11, 12, 13});
        expect(personal.every((row) => row['personal'] == 1), isTrue);
      }
      expect(rows.firstWhere((row) => row['id'] == 1)['packed'], 1);
      expect(
        rows
            .where((row) => row['title'] == 'Зубная щётка')
            .every((row) => row['packed'] == 0),
        isTrue,
      );
      expect(
        rows.singleWhere((row) => row['title'] == 'Пластыри')['packed'],
        1,
      );
    },
  );

  test('ссылки на другую поездку отклоняются и расход откатывается', () async {
    final first = await repository.createDemo(today);
    final second = await repository.createDemo(today);
    final firstTrip = await repository.load(first);
    final secondTrip = await repository.load(second);
    await expectLater(
      repository.saveExpense(
        first,
        Expense(
          title: 'Ошибка',
          amountKopecks: 500,
          category: ExpenseCategory.other,
          date: today,
          payerId: firstTrip.participants.first.id!,
          participantIds: [secondTrip.participants.first.id!],
        ),
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect((await repository.load(first)).expenses, hasLength(3));
  });

  testWidgets('чек-лист идёт по участникам, затем общие вещи', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final details = TripDetails(
      trip: Trip(
        id: 1,
        title: 'Тест',
        start: today,
        end: today,
        season: Season.winter,
        transport: Transport.train,
        format: TripFormat.city,
      ),
      participants: [
        Participant(id: 3, name: 'Я'),
        Participant(id: 2, name: 'Аня'),
        Participant(id: 1, name: 'Максим'),
      ],
      packing: [
        PackingItem(
          id: 1,
          title: 'Пластыри',
          category: PackingCategory.medicine,
        ),
        PackingItem(
          id: 2,
          title: 'Билет',
          category: PackingCategory.documents,
          assignedParticipantId: 1,
        ),
        PackingItem(
          id: 3,
          title: 'Щётка',
          category: PackingCategory.hygiene,
          assignedParticipantId: 3,
        ),
        PackingItem(
          id: 4,
          title: 'Полис',
          category: PackingCategory.documents,
          assignedParticipantId: 2,
        ),
        PackingItem(
          id: 5,
          title: 'Паспорт',
          category: PackingCategory.documents,
          assignedParticipantId: 3,
        ),
      ],
      expenses: [],
      plans: [],
      notes: {},
      photos: [],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PackingTab(details: details, mutate: (_) async {}),
        ),
      ),
    );
    final order = [
      find.widgetWithText(SectionTitle, 'Я'),
      find.text('Паспорт ×1'),
      find.text('Щётка ×1'),
      find.widgetWithText(SectionTitle, 'Аня'),
      find.text('Полис ×1'),
      find.widgetWithText(SectionTitle, 'Максим'),
      find.text('Билет ×1'),
      find.widgetWithText(SectionTitle, 'Общие вещи'),
      find.text('Пластыри ×1'),
    ];
    for (final (index, finder) in order.indexed) {
      expect(finder, findsOneWidget);
      if (index > 0) {
        expect(
          tester.getTopLeft(finder).dy,
          greaterThan(tester.getTopLeft(order[index - 1]).dy),
        );
      }
    }
    await tester.tap(find.widgetWithText(ChoiceChip, 'Аня'));
    await tester.pumpAndSettle();
    expect(find.text('Полис ×1'), findsOneWidget);
    expect(find.text('Паспорт ×1'), findsNothing);
    expect(find.text('Пластыри ×1'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Свободные'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SectionTitle, 'Общие вещи'), findsOneWidget);
    expect(find.text('Пластыри ×1'), findsOneWidget);
    expect(find.text('Полис ×1'), findsNothing);
  });

  testWidgets('демо открывает сборы, бюджет и дневник на узком экране', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = TripStore(repository, PhotoStorage(repository));
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru', 'RU'),
        supportedLocales: const [Locale('ru', 'RU')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(Brightness.light),
        home: ChangeNotifierProvider.value(
          value: store,
          child: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Поездок пока нет'), findsOneWidget);
    await tester.tap(find.text('Загрузить демо-поездку'));
    await tester.pumpAndSettle();
    expect(find.text('Три дня в Казани'), findsWidgets);
    expect(find.text('Прогресс сборов'), findsOneWidget);
    final tripId = store.trips.single.trip.id!;
    final passport = find
        .byWidgetPredicate(
          (widget) =>
              widget is Checkbox && widget.semanticLabel == 'Собрано: Паспорт',
        )
        .first;
    final wasPacked = tester.widget<Checkbox>(passport).value!;
    await tester.ensureVisible(passport);
    await tester.tap(passport);
    await tester.pump();
    expect(tester.widget<Checkbox>(passport).value, !wasPacked);
    await tester.pumpAndSettle();
    final saved = await tester.runAsync(() => repository.load(tripId));
    expect(
      saved!.packing.firstWhere((item) => item.title == 'Паспорт').isPacked,
      !wasPacked,
    );
    expect(store.trips.single.packedCount, saved.packedCount);
    await tester.drag(
      find.byType(ListView).hitTestable().first,
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Свободные'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Свободные'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Бюджет'));
    await tester.pumpAndSettle();
    expect(find.text('Расходы по категориям'), findsOneWidget);
    await tester.tap(find.text('Дни'));
    await tester.pumpAndSettle();
    expect(find.text('Прошедший'), findsOneWidget);
    expect(find.text('Впечатления и фото'), findsOneWidget);
    await tester.tap(find.byTooltip('Следующий день'));
    await tester.pumpAndSettle();
    expect(find.text('Сегодня'), findsOneWidget);
    await tester.tap(find.byTooltip('Следующий день'));
    await tester.pumpAndSettle();
    expect(find.text('Впечатления и фото'), findsNothing);
    await tester.tap(find.text('Сборы'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Свободные'))
          .selected,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
