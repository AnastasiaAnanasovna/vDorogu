import 'dart:math' as math;

import 'models.dart';

class ParticipantBalance {
  const ParticipantBalance({
    required this.participantId,
    required this.paid,
    required this.share,
  });
  final int participantId;
  final int paid;
  final int share;
  int get balance => paid - share;
}

class DebtTransfer {
  const DebtTransfer({
    required this.fromId,
    required this.toId,
    required this.amount,
  });
  final int fromId;
  final int toId;
  final int amount;
}

class DebtSummary {
  DebtSummary({
    required this.total,
    required Iterable<ParticipantBalance> balances,
    required Iterable<DebtTransfer> transfers,
  }) : balances = List.unmodifiable(balances),
       transfers = List.unmodifiable(transfers);
  final int total;
  final List<ParticipantBalance> balances;
  final List<DebtTransfer> transfers;
}

class DebtSimplifier {
  const DebtSimplifier();

  DebtSummary calculate(
    Iterable<int> participantIds,
    Iterable<Expense> expenses,
  ) {
    final people = participantIds.toSet();
    final paid = {for (final id in people) id: 0};
    final shares = {for (final id in people) id: 0};
    var total = 0;
    for (final expense in expenses) {
      if (!people.contains(expense.payerId) ||
          !people.containsAll(expense.participantIds)) {
        throw ArgumentError('Трата ссылается на участника другой поездки');
      }
      final beneficiaries = expense.participantIds.toList()..sort();
      final base = expense.amountKopecks ~/ beneficiaries.length;
      final remainder = expense.amountKopecks % beneficiaries.length;
      paid.update(expense.payerId, (amount) => amount + expense.amountKopecks);
      total += expense.amountKopecks;
      // Ties are resolved by stable participant ID, independently of checkbox order.
      for (final (index, id) in beneficiaries.indexed) {
        shares.update(
          id,
          (amount) => amount + base + (index < remainder ? 1 : 0),
        );
      }
    }

    final balances = [
      for (final id in people)
        ParticipantBalance(
          participantId: id,
          paid: paid[id]!,
          share: shares[id]!,
        ),
    ];
    final debtors = [
      for (final person in balances)
        if (person.balance < 0)
          _Position(person.participantId, -person.balance),
    ];
    final creditors = [
      for (final person in balances)
        if (person.balance > 0) _Position(person.participantId, person.balance),
    ];
    final transfers = <DebtTransfer>[];
    while (debtors.isNotEmpty && creditors.isNotEmpty) {
      debtors.sort(_largestFirst);
      creditors.sort(_largestFirst);
      final debtor = debtors.first;
      final creditor = creditors.first;
      final amount = math.min(debtor.amount, creditor.amount);
      transfers.add(
        DebtTransfer(fromId: debtor.id, toId: creditor.id, amount: amount),
      );
      debtor.amount -= amount;
      creditor.amount -= amount;
      if (debtor.amount == 0) debtors.removeAt(0);
      if (creditor.amount == 0) creditors.removeAt(0);
    }
    return DebtSummary(total: total, balances: balances, transfers: transfers);
  }

  int _largestFirst(_Position first, _Position second) {
    final byAmount = second.amount.compareTo(first.amount);
    return byAmount == 0 ? first.id.compareTo(second.id) : byAmount;
  }
}

class _Position {
  _Position(this.id, this.amount);
  final int id;
  int amount;
}
