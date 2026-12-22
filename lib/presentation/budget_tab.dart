import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../domain/debt_simplifier.dart';
import '../domain/models.dart';
import '../domain/share_formatter.dart';
import 'common.dart';
import 'trip_screen.dart';

class BudgetTab extends StatelessWidget {
  const BudgetTab({required this.details, required this.mutate, super.key});
  final TripDetails details;
  final TripMutation mutate;

  Future<void> _edit(BuildContext context, [Expense? expense]) async {
    final newExpense = await Navigator.of(context).push<Expense>(
      MaterialPageRoute(
        builder: (_) => _ExpenseForm(details: details, original: expense),
      ),
    );
    if (newExpense != null && context.mounted) {
      await mutate((repo) => repo.saveExpense(details.trip.id!, newExpense));
    }
  }

  Future<void> _delete(BuildContext context, Expense expense) async {
    if (await confirmDelete(context, 'Удалить «${expense.title}»?') &&
        context.mounted) {
      await mutate((repo) => repo.deleteExpense(details.trip.id!, expense.id!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final names = details.participantNames;
    final summary = const DebtSimplifier().calculate(
      names.keys,
      details.expenses,
    );
    final total = summary.total;
    final budget = details.trip.budgetKopecks;
    final average =
        (total + details.trip.dayCount ~/ 2) ~/ details.trip.dayCount;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Panel(
          color: theme.colorScheme.primaryContainer,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle(
                'Потрачено за поездку',
                leading: Icon(Icons.account_balance_wallet_outlined),
              ),
              const SizedBox(height: 3),
              Text(formatMoney(total), style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text('В среднем ${formatMoney(average)} в день'),
              const SizedBox(height: 14),
              if (budget == null)
                const Text('Планируемый бюджет не задан.')
              else ...[
                Text('Бюджет · ${formatMoney(budget)}'),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: budget == 0
                      ? (total > 0 ? 1 : 0)
                      : (total / budget).clamp(0.0, 1.0),
                  semanticsLabel: 'Использовано бюджета',
                ),
                if (total > budget)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Превышение · ${formatMoney(total - budget)}'),
                  ),
              ],
              const SizedBox(height: 10),
              TextButton.icon(
                icon: const Icon(Icons.share_outlined),
                label: const Text('Поделиться расчётами'),
                onPressed: () => chooseAndShare(
                  context,
                  title: 'Поделиться расчётами',
                  general: 'Общая финансовая сводка',
                  details: details,
                  format: (id) => const ShareFormatter().budget(
                    tripTitle: details.trip.title,
                    summary: summary,
                    names: names,
                    forParticipantId: id,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Добавить расход'),
          ),
        ),
        if (total != 0) ...[
          const SizedBox(height: 12),
          _Breakdown(expenses: details.expenses, total: total),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: SectionTitle(
            'Участники',
            leading: Icon(Icons.groups_outlined),
          ),
        ),
        for (final balance in summary.balances)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    names[balance.participantId]!,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 18,
                    runSpacing: 10,
                    children: [
                      _Figure('Заплатил', balance.paid),
                      _Figure('Доля', balance.share),
                      _Figure('Баланс', balance.balance),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (summary.balances.length > 1) ...[
          const SizedBox(height: 6),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Итоги взаиморасчётов'),
                const SizedBox(height: 8),
                if (summary.transfers.isEmpty) const Text('Переводы не нужны.'),
                for (final transfer in summary.transfers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${names[transfer.fromId]} → ${names[transfer.toId]}: ${formatMoney(transfer.amount)}',
                    ),
                  ),
              ],
            ),
          ),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: SectionTitle(
            'Расходы',
            leading: Icon(Icons.receipt_long_outlined),
          ),
        ),
        if (details.expenses.isEmpty)
          const Panel(child: Text('Пока нет расходов.')),
        if (details.expenses.isNotEmpty)
          Card(
            child: Column(
              children: [
                for (final expense in details.expenses)
                  ListTile(
                    title: Text(expense.title),
                    onTap: () => _edit(context, expense),
                    subtitle: Text(
                      '${formatMoney(expense.amountKopecks)} · ${expense.category.label}\n${shortDate(expense.date)} · ${names[expense.payerId]}',
                    ),
                    trailing: PopupMenuButton<bool>(
                      tooltip: 'Действия с расходом',
                      onSelected: (edit) {
                        if (edit) {
                          _edit(context, expense);
                        } else {
                          _delete(context, expense);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: true,
                          child: Text('Редактировать'),
                        ),
                        PopupMenuItem(value: false, child: Text('Удалить')),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      Text(formatMoney(value)),
    ],
  );
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.expenses, required this.total});
  final List<Expense> expenses;
  final int total;
  static const _colors = [
    Color(0xff09685c),
    Color(0xff955526),
    Color(0xff4268a4),
    Color(0xff814f88),
    Color(0xff4e731f),
    Color(0xff795758),
  ];

  @override
  Widget build(BuildContext context) {
    final totals = <ExpenseCategory, int>{};
    for (final expense in expenses) {
      totals.update(
        expense.category,
        (amount) => amount + expense.amountKopecks,
        ifAbsent: () => expense.amountKopecks,
      );
    }
    final categories = ExpenseCategory.values
        .where(totals.containsKey)
        .toList();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Расходы по категориям'),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: SizedBox(
              height: 180,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 42,
                  sectionsSpace: categories.length == 1 ? 0 : 2,
                  sections: [
                    for (final category in categories)
                      PieChartSectionData(
                        value: totals[category]!.toDouble(),
                        color: _colors[category.index],
                        radius: 35,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
            ),
          ),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.circle, size: 12, color: _colors[category.index]),
                  const SizedBox(width: 8),
                  Expanded(child: Text(category.label)),
                  Text('${(totals[category]! * 100 / total).round()}%'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({required this.details, this.original});
  final TripDetails details;
  final Expense? original;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.original?.title);
  late final _amount = TextEditingController(
    text: widget.original == null
        ? ''
        : moneyInput(widget.original!.amountKopecks),
  );
  late final _names = widget.details.participantNames;
  late ExpenseCategory _category =
      widget.original?.category ?? ExpenseCategory.food;
  late DateTime _date = widget.original?.date ?? calendarDate(DateTime.now());
  late int _payer = widget.original?.payerId ?? _names.keys.first;
  late final Set<int> _beneficiaries = {
    ...widget.original?.participantIds ?? _names.keys,
  };

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final chosen = await pickDate(context, _date);
    if (mounted && chosen != null) setState(() => _date = calendarDate(chosen));
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      Expense(
        id: widget.original?.id,
        title: _title.text,
        amountKopecks: parseMoney(_amount.text)!,
        category: _category,
        date: _date,
        payerId: _payer,
        participantIds: _beneficiaries,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: widget.original == null ? 'Новый расход' : 'Редактировать расход',
    formKey: _form,
    onSave: _save,
    fields: [
      TextFormField(
        controller: _title,
        maxLength: 100,
        decoration: const InputDecoration(labelText: 'Название расхода'),
        validator: titleError,
      ),
      TextFormField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Сумма, ₽'),
        validator: (value) => (parseMoney(value) ?? 0) > 0
            ? null
            : 'Введите положительную сумму в рублях.',
      ),
      EnumField(
        label: 'Категория',
        value: _category,
        values: ExpenseCategory.values,
        text: (v) => v.label,
        onChanged: (v) => setState(() => _category = v),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: DateButton(label: 'Дата', value: _date, onPressed: _chooseDate),
      ),
      EnumField(
        label: 'Кто оплатил',
        value: _payer,
        values: _names.keys,
        text: (id) => _names[id]!,
        onChanged: (id) => setState(() => _payer = id),
      ),
      FormField<Set<int>>(
        initialValue: {..._beneficiaries},
        validator: (value) =>
            value!.isEmpty ? 'Выберите хотя бы одного участника.' : null,
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('На кого делится поровну'),
            for (final person in _names.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(person.value),
                value: _beneficiaries.contains(person.key),
                onChanged: (checked) {
                  if (checked == true) {
                    _beneficiaries.add(person.key);
                  } else {
                    _beneficiaries.remove(person.key);
                  }
                  field.didChange({..._beneficiaries});
                },
              ),
            if (field.errorText != null)
              Text(
                field.errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ],
  );
}
