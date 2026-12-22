import 'package:flutter_test/flutter_test.dart';
import 'package:vdorogu/domain/debt_simplifier.dart';
import 'package:vdorogu/domain/models.dart';
import 'package:vdorogu/domain/packing_rule_engine.dart';
import 'package:vdorogu/domain/share_formatter.dart';

final _date = DateTime.utc(2026, 12, 1);

Expense expense(int amount, int payer, List<int> beneficiaries) => Expense(
  title: 'Расход',
  amountKopecks: amount,
  category: ExpenseCategory.food,
  date: _date,
  payerId: payer,
  participantIds: beneficiaries,
);

Trip trip(Season season, Transport transport, TripFormat format, int days) =>
    Trip(
      title: 'Казань',
      start: _date,
      end: _date.add(Duration(days: days - 1)),
      season: season,
      transport: transport,
      format: format,
    );

void main() {
  const debts = DebtSimplifier();
  const rules = PackingRuleEngine();
  const formatter = ShareFormatter();

  group('DebtSimplifier', () {
    test('двое делят оплаченный одним расход', () {
      final result = debts.calculate(
        [1, 2],
        [
          expense(25000, 1, [1, 2]),
        ],
      );
      expect(result.total, 25000);
      expect(result.balances.map((person) => person.balance), [12500, -12500]);
      final transfer = result.transfers.single;
      expect((transfer.fromId, transfer.toId, transfer.amount), (2, 1, 12500));
    });

    test('четыре участника, перекрёстные расходы и разные доли', () {
      final result = debts.calculate(
        [1, 2, 3, 4],
        [
          expense(12000, 1, [1, 2, 3, 4]),
          expense(6000, 2, [1, 3]),
          expense(4000, 3, [2, 4]),
        ],
      );
      expect(result.balances.map((person) => person.paid), [
        12000,
        6000,
        4000,
        0,
      ]);
      expect(result.balances.map((person) => person.share), [
        6000,
        5000,
        6000,
        5000,
      ]);
      expect(
        result.transfers.map((item) => (item.fromId, item.toId, item.amount)),
        [(4, 1, 5000), (3, 1, 1000), (3, 2, 1000)],
      );
    });

    test('один путешественник покрывает собственную долю', () {
      final result = debts.calculate(
        [1],
        [
          expense(10001, 1, [1]),
        ],
      );
      expect(result.balances.single.share, 10001);
      expect(result.balances.single.balance, 0);
      expect(result.transfers, isEmpty);
    });

    test('нулевые траты и отсутствие участников', () {
      final result = debts.calculate([1, 2], []);
      expect(result.total, 0);
      expect(result.balances.map((person) => person.balance), [0, 0]);
      expect(result.transfers, isEmpty);
      expect(debts.calculate([], []).balances, isEmpty);
    });

    test('остаток копеек распределяется по ID без потерь', () {
      final result = debts.calculate(
        [1, 2, 3],
        [
          expense(100, 3, [3, 1, 2]),
        ],
      );
      expect(result.balances.map((person) => person.share), [34, 33, 33]);
      expect(
        result.transfers.map((item) => (item.fromId, item.toId, item.amount)),
        [(1, 3, 34), (2, 3, 33)],
      );
    });

    test('отклоняет плательщика или получателя доли из другой поездки', () {
      expect(
        () => debts.calculate(
          [1],
          [
            expense(100, 2, [1]),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => debts.calculate(
          [1],
          [
            expense(100, 1, [2]),
          ],
        ),
        throwsArgumentError,
      );
    });
  });

  group('PackingRuleEngine', () {
    test('зима, поезд и командировка на один день', () {
      final items = rules.generate(
        trip(Season.winter, Transport.train, TripFormat.business, 1),
      );
      expect(
        items.map((item) => item.title),
        containsAll(['Термобельё', 'Билет на поезд', 'Деловая одежда']),
      );
      expect(
        items.firstWhere((item) => item.title == 'Носки (пара)').quantity,
        1,
      );
      expect(
        items.map((item) => item.category).toSet(),
        PackingCategory.values.toSet(),
      );
      expect(
        items.every(
          (item) => !item.isPacked && item.assignedParticipantId == null,
        ),
        isTrue,
      );
    });

    test('лето, самолёт и десять дней на пляже', () {
      final items = rules.generate(
        trip(Season.summer, Transport.plane, TripFormat.beach, 10),
      );
      expect(
        items.map((item) => item.title),
        containsAll([
          'Посадочный талон',
          'Пляжное полотенце',
          'Средство для стирки',
        ]),
      );
      expect(
        items.where((item) => item.title == 'Солнцезащитный крем'),
        hasLength(1),
      );
      expect(
        items.firstWhere((item) => item.title == 'Носки (пара)').quantity,
        7,
      );
    });

    test('осень на машине и весна на автобусе дают разные наборы', () {
      final hiking = rules.generate(
        trip(Season.autumn, Transport.car, TripFormat.hiking, 3),
      );
      final city = rules.generate(
        trip(Season.spring, Transport.bus, TripFormat.city, 2),
      );
      expect(
        hiking.map((item) => item.title),
        containsAll(['Дождевик', 'Налобный фонарь', 'Автомобильная зарядка']),
      );
      expect(
        city.map((item) => item.title),
        containsAll(['Зонт', 'Подушка для шеи', 'Удобная обувь']),
      );
      expect(
        city.map((item) => item.title),
        isNot(contains('Налобный фонарь')),
      );
    });
  });

  group('ShareFormatter', () {
    const names = {1: 'Аня', 2: 'Максим', 3: 'Оля'};

    test('персональный список включает свои и общие вещи', () {
      final items = [
        PackingItem(
          title: 'Футболка',
          category: PackingCategory.clothes,
          quantity: 2,
          isPacked: true,
          assignedParticipantId: 1,
        ),
        PackingItem(title: 'Билет', category: PackingCategory.documents),
        PackingItem(
          title: 'Книга',
          category: PackingCategory.other,
          assignedParticipantId: 2,
        ),
      ];
      final personal = formatter.packing(
        tripTitle: 'Казань',
        items: items,
        names: names,
        forParticipantId: 1,
      );
      expect(personal, contains('Для: Аня'));
      expect(personal, contains('Одежда\n☑ Футболка ×2'));
      expect(
        personal,
        contains('Документы\n☐ Билет ×1 — Общая / Не назначено'),
      );
      expect(personal, isNot(contains('Книга')));
      final shared = formatter.packing(
        tripTitle: 'Казань',
        items: items,
        names: names,
      );
      expect(shared, contains('Книга ×1 — Максим'));
    });

    test(
      'финансовая сводка содержит общую сумму, личный отчёт — нужный перевод',
      () {
        final summary = debts.calculate(
          [1, 2, 3],
          [
            expense(10001, 1, [2]),
            expense(20000, 3, [1]),
          ],
        );
        final shared = formatter.budget(
          tripTitle: 'Казань',
          summary: summary,
          names: names,
        );
        expect(shared, contains('Всего потрачено: 300,01\u00a0₽'));
        final personal = formatter.budget(
          tripTitle: 'Казань',
          summary: summary,
          names: names,
          forParticipantId: 2,
        );
        expect(personal, contains('Доля: 100,01\u00a0₽'));
        expect(personal, contains('Максим → Оля: 100,01\u00a0₽'));
        expect(personal, isNot(contains('Аня')));
      },
    );
  });

  test('даты поездки включают первый и последний день', () {
    final model = trip(Season.summer, Transport.car, TripFormat.city, 3);
    expect(model.dayCount, 3);
    expect(model.containsDate(model.dateAt(2)), isTrue);
    expect(model.containsDate(model.dateAt(3)), isFalse);
    expect(
      () => trip(Season.summer, Transport.car, TripFormat.city, 0),
      throwsArgumentError,
    );
  });
}
