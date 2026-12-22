import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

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
import 'package:vdorogu/presentation/home_screen.dart';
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
    expect(details.plans, hasLength(3));
    final overview = (await repository.listTrips()).single;
    expect(overview.spentKopecks, 1445000);
    expect(overview.packedCount, details.packedCount);
    await repository.addPhoto(id, today, 'demo-photo');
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
    ]) {
      expect(await db.query(table), isEmpty, reason: table);
    }
  });

  test(
    'нельзя удалить участника с расходами; иначе вещи становятся общими',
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
      expect(revised.packing.length, details.packing.length);
      expect(
        revised.packing.any((item) => item.assignedParticipantId == removed.id),
        isFalse,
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
    expect(tester.takeException(), isNull);
  });
}
