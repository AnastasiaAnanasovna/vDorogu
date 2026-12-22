import 'models.dart';

class PackingRuleEngine {
  const PackingRuleEngine();

  List<PackingItem> generate(Trip trip) {
    final items = <PackingItem>[];
    void add(PackingCategory category, String title, [int quantity = 1]) {
      items.add(
        PackingItem(title: title, category: category, quantity: quantity),
      );
    }

    final changes = trip.dayCount.clamp(1, 7);
    add(PackingCategory.documents, 'Паспорт');
    add(PackingCategory.documents, 'Полис ОМС');
    add(PackingCategory.clothes, 'Нижнее бельё (смена)', changes);
    add(PackingCategory.clothes, 'Носки (пара)', changes);
    add(PackingCategory.clothes, 'Футболка', (changes + 1) ~/ 2);
    add(PackingCategory.hygiene, 'Зубная щётка');
    add(PackingCategory.hygiene, 'Зубная паста');
    add(PackingCategory.hygiene, 'Влажные салфетки');
    add(PackingCategory.electronics, 'Телефон');
    add(PackingCategory.electronics, 'Зарядное устройство');
    add(PackingCategory.medicine, 'Личные лекарства');
    add(PackingCategory.medicine, 'Пластыри');
    add(PackingCategory.transit, 'Многоразовая бутылка');
    add(PackingCategory.transit, 'Перекус');
    add(PackingCategory.other, 'Пакет для грязной одежды');
    if (trip.dayCount >= 7) add(PackingCategory.hygiene, 'Средство для стирки');

    switch (trip.season) {
      case Season.winter:
        add(PackingCategory.clothes, 'Термобельё');
        add(PackingCategory.clothes, 'Шапка и перчатки');
      case Season.spring:
        add(PackingCategory.clothes, 'Демисезонная куртка');
        add(PackingCategory.other, 'Зонт');
      case Season.summer:
        add(PackingCategory.clothes, 'Головной убор');
        add(PackingCategory.hygiene, 'Солнцезащитный крем');
      case Season.autumn:
        add(PackingCategory.clothes, 'Тёплый свитер');
        add(PackingCategory.other, 'Дождевик');
    }

    switch (trip.transport) {
      case Transport.train:
        add(PackingCategory.documents, 'Билет на поезд');
        add(PackingCategory.transit, 'Тапочки для поезда');
      case Transport.plane:
        add(PackingCategory.documents, 'Посадочный талон');
        add(PackingCategory.transit, 'Пакет для жидкостей в ручной клади');
      case Transport.car:
        add(
          PackingCategory.documents,
          'Водительские права и документы на автомобиль',
        );
        add(PackingCategory.electronics, 'Автомобильная зарядка');
      case Transport.bus:
        add(PackingCategory.documents, 'Билет на автобус');
        add(PackingCategory.transit, 'Подушка для шеи');
    }

    switch (trip.format) {
      case TripFormat.city:
        add(PackingCategory.clothes, 'Удобная обувь');
      case TripFormat.hiking:
        add(PackingCategory.clothes, 'Походная обувь');
        add(PackingCategory.electronics, 'Налобный фонарь');
        add(PackingCategory.other, 'Рюкзак');
        add(PackingCategory.hygiene, 'Репеллент');
      case TripFormat.business:
        add(PackingCategory.clothes, 'Деловая одежда');
        add(PackingCategory.electronics, 'Ноутбук и зарядка');
      case TripFormat.beach:
        add(PackingCategory.clothes, 'Купальный костюм');
        add(PackingCategory.other, 'Пляжное полотенце');
        if (trip.season != Season.summer) {
          add(PackingCategory.hygiene, 'Солнцезащитный крем');
        }
    }
    items.sort((first, second) {
      final byCategory = first.category.index.compareTo(second.category.index);
      return byCategory == 0 ? first.title.compareTo(second.title) : byCategory;
    });
    return List.unmodifiable(items);
  }
}
