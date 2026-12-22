enum Season {
  winter('Зима'),
  spring('Весна'),
  summer('Лето'),
  autumn('Осень');

  const Season(this.label);
  final String label;
}

enum Transport {
  train('Поезд'),
  plane('Самолёт'),
  car('Автомобиль'),
  bus('Автобус');

  const Transport(this.label);
  final String label;
}

enum TripFormat {
  city('Отдых в городе'),
  hiking('Природа / Поход'),
  business('Командировка'),
  beach('Пляж');

  const TripFormat(this.label);
  final String label;
}

enum PackingCategory {
  documents('Документы'),
  clothes('Одежда'),
  hygiene('Гигиена'),
  electronics('Техника'),
  medicine('Аптечка'),
  transit('В дорогу'),
  other('Прочее');

  const PackingCategory(this.label);
  final String label;
}

enum ExpenseCategory {
  transport('Транспорт'),
  lodging('Жильё'),
  food('Еда'),
  entertainment('Развлечения'),
  shopping('Покупки'),
  other('Прочее');

  const ExpenseCategory(this.label);
  final String label;
}

DateTime calendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

class Trip {
  Trip({
    this.id,
    required String title,
    required DateTime start,
    required DateTime end,
    required this.season,
    required this.transport,
    required this.format,
    this.budgetKopecks,
  }) : title = title.trim(),
       start = calendarDate(start),
       end = calendarDate(end) {
    if (this.title.isEmpty) throw ArgumentError('Введите название поездки');
    if (this.end.isBefore(this.start)) {
      throw ArgumentError('Окончание раньше начала');
    }
    if (budgetKopecks != null && budgetKopecks! < 0) {
      throw ArgumentError('Бюджет не может быть отрицательным');
    }
  }

  final int? id;
  final String title;
  final DateTime start;
  final DateTime end;
  final Season season;
  final Transport transport;
  final TripFormat format;
  final int? budgetKopecks;

  int get dayCount => end.difference(start).inDays + 1;
  DateTime dateAt(int index) => start.add(Duration(days: index));
  bool containsDate(DateTime date) {
    final day = calendarDate(date);
    return !day.isBefore(start) && !day.isAfter(end);
  }
}

class Participant {
  Participant({this.id, required String name}) : name = name.trim() {
    if (this.name.isEmpty) throw ArgumentError('Введите имя участника');
  }
  final int? id;
  final String name;
}

class PackingItem {
  PackingItem({
    this.id,
    required String title,
    required this.category,
    this.quantity = 1,
    this.isPacked = false,
    this.assignedParticipantId,
  }) : title = title.trim() {
    if (this.title.isEmpty || quantity < 1) {
      throw ArgumentError('Проверьте название и количество вещи');
    }
  }
  final int? id;
  final String title;
  final PackingCategory category;
  final int quantity;
  final bool isPacked;
  final int? assignedParticipantId;
}

class Expense {
  Expense({
    this.id,
    required String title,
    required this.amountKopecks,
    required this.category,
    required DateTime date,
    required this.payerId,
    required Iterable<int> participantIds,
  }) : title = title.trim(),
       date = calendarDate(date),
       participantIds = Set.unmodifiable(participantIds) {
    if (this.title.isEmpty ||
        amountKopecks <= 0 ||
        this.participantIds.isEmpty) {
      throw ArgumentError(
        'Укажите название, положительную сумму и участников расхода',
      );
    }
  }
  final int? id;
  final String title;
  final int amountKopecks;
  final ExpenseCategory category;
  final DateTime date;
  final int payerId;
  final Set<int> participantIds;
}

class PlanItem {
  PlanItem({
    this.id,
    required DateTime date,
    required String title,
    required this.minuteOfDay,
    this.isDone = false,
  }) : date = calendarDate(date),
       title = title.trim() {
    if (this.title.isEmpty || minuteOfDay < 0 || minuteOfDay >= 1440) {
      throw ArgumentError('Проверьте название и время мероприятия');
    }
  }
  final int? id;
  final DateTime date;
  final String title;
  final int minuteOfDay;
  final bool isDone;
}

class DayPhoto {
  const DayPhoto({
    required this.id,
    required this.date,
    required this.localPath,
  });
  final int id;
  final DateTime date;
  final String localPath;
}

class TripOverview {
  const TripOverview({
    required this.trip,
    required this.itemCount,
    required this.packedCount,
    required this.spentKopecks,
  });
  final Trip trip;
  final int itemCount;
  final int packedCount;
  final int spentKopecks;
  double get packingProgress => itemCount == 0 ? 0 : packedCount / itemCount;
}

class TripDetails {
  TripDetails({
    required this.trip,
    required Iterable<Participant> participants,
    required Iterable<PackingItem> packing,
    required Iterable<Expense> expenses,
    required Iterable<PlanItem> plans,
    required Map<DateTime, String> notes,
    required Iterable<DayPhoto> photos,
  }) : participants = List.unmodifiable(participants),
       packing = List.unmodifiable(packing),
       expenses = List.unmodifiable(expenses),
       plans = List.unmodifiable(plans),
       notes = Map.unmodifiable(notes),
       photos = List.unmodifiable(photos);

  final Trip trip;
  final List<Participant> participants;
  final List<PackingItem> packing;
  final List<Expense> expenses;
  final List<PlanItem> plans;
  final Map<DateTime, String> notes;
  final List<DayPhoto> photos;

  late final Map<int, String> participantNames = Map.unmodifiable({
    for (final person in participants) person.id!: person.name,
  });
  late final int spentKopecks = expenses.fold(
    0,
    (total, expense) => total + expense.amountKopecks,
  );
  late final int packedCount = packing.where((item) => item.isPacked).length;
  double get packingProgress =>
      packing.isEmpty ? 0 : packedCount / packing.length;

  TripDetails withPackedItem(PackingItem item, bool packed) =>
      TripDetails._withPacking(this, [
        for (final current in packing)
          if (current.id == item.id)
            PackingItem(
              id: current.id,
              title: current.title,
              category: current.category,
              quantity: current.quantity,
              isPacked: packed,
              assignedParticipantId: current.assignedParticipantId,
            )
          else
            current,
      ]);

  TripDetails._withPacking(TripDetails source, List<PackingItem> packing)
    : trip = source.trip,
      participants = source.participants,
      packing = List.unmodifiable(packing),
      expenses = source.expenses,
      plans = source.plans,
      notes = source.notes,
      photos = source.photos;
}
