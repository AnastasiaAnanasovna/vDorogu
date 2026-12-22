import 'package:intl/intl.dart';

import 'debt_simplifier.dart';
import 'models.dart';

final _rubleFormat = NumberFormat.decimalPattern('ru_RU');

String formatMoney(int kopecks) {
  final rubles = _rubleFormat.format(kopecks.abs() ~/ 100);
  final fraction = (kopecks.abs() % 100).toString().padLeft(2, '0');
  return '${kopecks < 0 ? '−' : ''}$rubles,$fraction\u00a0₽';
}

class ShareFormatter {
  const ShareFormatter();

  String packing({
    required String tripTitle,
    required Iterable<PackingItem> items,
    required Map<int, String> names,
    int? forParticipantId,
  }) {
    final buffer = StringBuffer('Чек-лист поездки «$tripTitle»');
    if (forParticipantId != null) {
      buffer.write('\nДля: ${names[forParticipantId]!}');
    }
    final selected = items
        .where(
          (item) =>
              forParticipantId == null ||
              item.assignedParticipantId == null ||
              item.assignedParticipantId == forParticipantId,
        )
        .toList();
    if (selected.isEmpty) buffer.write('\n\nСписок пока пуст.');
    for (final category in PackingCategory.values) {
      final group = selected.where((item) => item.category == category);
      if (group.isEmpty) continue;
      buffer.write('\n\n${category.label}');
      for (final item in group) {
        final owner =
            names[item.assignedParticipantId] ?? 'Общая / Не назначено';
        buffer.write(
          '\n${item.isPacked ? '☑' : '☐'} ${item.title} ×${item.quantity}',
        );
        if (forParticipantId == null || item.assignedParticipantId == null) {
          buffer.write(' — $owner');
        }
      }
    }
    return buffer.toString();
  }

  String budget({
    required String tripTitle,
    required DebtSummary summary,
    required Map<int, String> names,
    int? forParticipantId,
  }) {
    final buffer = StringBuffer('Бюджет поездки «$tripTitle»');
    if (forParticipantId == null) {
      buffer.write('\nВсего потрачено: ${formatMoney(summary.total)}');
    } else {
      buffer.write('\nДля: ${names[forParticipantId]!}');
    }
    final selected = summary.balances.where(
      (person) =>
          forParticipantId == null || person.participantId == forParticipantId,
    );
    for (final person in selected) {
      buffer.write('\n\n${names[person.participantId]}');
      buffer.write(
        '\nЗаплатил: ${formatMoney(person.paid)}\nДоля: ${formatMoney(person.share)}\nБаланс: ${formatMoney(person.balance)}',
      );
    }
    final transfers = summary.transfers.where(
      (transfer) =>
          forParticipantId == null ||
          transfer.fromId == forParticipantId ||
          transfer.toId == forParticipantId,
    );
    if (transfers.isEmpty) {
      buffer.write('\n\nПереводы не нужны.');
    } else {
      buffer.write('\n\nИтоги взаиморасчётов');
      for (final transfer in transfers) {
        buffer.write(
          '\n${names[transfer.fromId]} → ${names[transfer.toId]}: ${formatMoney(transfer.amount)}',
        );
      }
    }
    return buffer.toString();
  }
}
