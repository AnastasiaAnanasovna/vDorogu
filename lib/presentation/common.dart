import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../domain/models.dart';

final _shortDateFormat = DateFormat('d MMM y', 'ru_RU');
final _weekdayDateFormat = DateFormat('EEEE, d MMMM', 'ru_RU');

String shortDate(DateTime date) => _shortDateFormat.format(date);
String weekdayDate(DateTime date) => _weekdayDateFormat.format(date);
String tripDates(Trip trip) => trip.dayCount == 1
    ? shortDate(trip.start)
    : '${shortDate(trip.start)} — ${shortDate(trip.end)}';
String durationLabel(int days) => Intl.plural(
  days,
  one: '$days день',
  few: '$days дня',
  many: '$days дней',
  other: '$days дня',
  locale: 'ru_RU',
);

int? parseMoney(String? input) {
  final raw = input?.trim() ?? '';
  if (!RegExp(r'^\d{1,9}([.,]\d{1,2})?$').hasMatch(raw)) return null;
  final parts = raw.replaceAll(',', '.').split('.');
  return int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
}

String moneyInput(int amount) =>
    '${amount ~/ 100},${(amount % 100).toString().padLeft(2, '0')}';
String? titleError(String? value) =>
    value == null || value.trim().isEmpty ? 'Введите название.' : null;

Future<DateTime?> pickDate(BuildContext context, DateTime initial) =>
    showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );

void showProblem(BuildContext context, Object error) {
  final message = error is StateError
      ? error.message
      : 'Не удалось выполнить действие. Попробуйте ещё раз.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmDelete(
  BuildContext context,
  String title, [
  String? message,
]) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    ) ??
    false;

class Panel extends StatelessWidget {
  const Panel({required this.child, this.color, super.key});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
    color: color,
    child: Padding(padding: const EdgeInsets.all(18), child: child),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {this.action, this.leading, super.key});
  final String title;
  final Widget? action;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (leading case final icon?) ...[icon, const SizedBox(width: 10)],
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      ?action,
    ],
  );
}

class FormPage extends StatelessWidget {
  const FormPage({
    required this.title,
    required this.formKey,
    required this.fields,
    required this.onSave,
    this.busy = false,
    super.key,
  });
  final String title;
  final GlobalKey<FormState> formKey;
  final List<Widget> fields;
  final VoidCallback onSave;
  final bool busy;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Form(
      key: formKey,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          for (final field in fields)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: field),
          FilledButton.icon(
            onPressed: busy ? null : onSave,
            icon: const Icon(Icons.check),
            label: Text(busy ? 'Сохранение…' : 'Сохранить'),
          ),
        ],
      ),
    ),
  );
}

class DateButton extends StatelessWidget {
  const DateButton({
    required this.label,
    required this.value,
    required this.onPressed,
    super.key,
  });
  final String label;
  final DateTime value;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.calendar_today_outlined),
    label: Text('$label: ${shortDate(value)}'),
  );
}

class EnumField<T> extends StatelessWidget {
  const EnumField({
    required this.label,
    required this.value,
    required this.values,
    required this.text,
    required this.onChanged,
    super.key,
  });
  final String label;
  final T value;
  final Iterable<T> values;
  final String Function(T) text;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final choice in values)
        DropdownMenuItem(value: choice, child: Text(text(choice))),
    ],
    onChanged: (choice) {
      if (choice != null) onChanged(choice);
    },
  );
}
