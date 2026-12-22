import 'package:flutter/material.dart';

import '../domain/models.dart';
import 'common.dart';
import 'trip_store.dart';

class TripForm extends StatefulWidget {
  const TripForm({required this.store, this.details, super.key});
  final TripStore store;
  final TripDetails? details;

  @override
  State<TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<TripForm> {
  final _form = GlobalKey<FormState>();
  Trip? get _original => widget.details?.trip;
  late final _title = TextEditingController(text: _original?.title);
  late final _budget = TextEditingController(
    text: _original?.budgetKopecks == null
        ? ''
        : moneyInput(_original!.budgetKopecks!),
  );
  late DateTime _start = _original?.start ?? calendarDate(DateTime.now());
  late DateTime _end = _original?.end ?? _start;
  late Season _season =
      _original?.season ?? Season.values[(_start.month % 12) ~/ 3];
  late Transport _transport = _original?.transport ?? Transport.train;
  late TripFormat _format = _original?.format ?? TripFormat.city;
  late final _people = [
    for (final person
        in (widget.details?.participants ?? [Participant(name: 'Я')]))
      _PersonField(person.id, person.name),
  ];
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _budget.dispose();
    for (final person in _people) {
      person.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseDate(bool start) async {
    final date = await pickDate(context, start ? _start : _end);
    if (date == null || !mounted) return;
    setState(() {
      if (start) {
        _start = calendarDate(date);
      } else {
        _end = calendarDate(date);
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_end.isBefore(_start)) {
      showProblem(context, StateError('Дата окончания раньше даты начала.'));
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await widget.store.saveTrip(
        Trip(
          id: _original?.id,
          title: _title.text,
          start: _start,
          end: _end,
          season: _season,
          transport: _transport,
          format: _format,
          budgetKopecks: parseMoney(_budget.text),
        ),
        [
          for (final person in _people)
            Participant(id: person.id, name: person.controller.text),
        ],
      );
      if (mounted) Navigator.pop(context, id);
    } catch (error) {
      if (mounted) showProblem(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: _original == null ? 'Новая поездка' : 'Редактировать поездку',
    formKey: _form,
    onSave: _save,
    busy: _saving,
    fields: [
      TextFormField(
        controller: _title,
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Название поездки'),
        validator: titleError,
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          DateButton(
            label: 'Начало',
            value: _start,
            onPressed: () => _chooseDate(true),
          ),
          DateButton(
            label: 'Окончание',
            value: _end,
            onPressed: () => _chooseDate(false),
          ),
        ],
      ),
      Text(
        _end.isBefore(_start)
            ? 'Окончание должно быть не раньше начала.'
            : durationLabel(_end.difference(_start).inDays + 1),
      ),
      EnumField(
        label: 'Сезон',
        value: _season,
        values: Season.values,
        text: (v) => v.label,
        onChanged: (v) => setState(() => _season = v),
      ),
      EnumField(
        label: 'Транспорт',
        value: _transport,
        values: Transport.values,
        text: (v) => v.label,
        onChanged: (v) => setState(() => _transport = v),
      ),
      EnumField(
        label: 'Формат',
        value: _format,
        values: TripFormat.values,
        text: (v) => v.label,
        onChanged: (v) => setState(() => _format = v),
      ),
      TextFormField(
        controller: _budget,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Планируемый бюджет, ₽',
          hintText: 'Необязательно',
        ),
        validator: (value) => value!.trim().isEmpty || parseMoney(value) != null
            ? null
            : 'Введите сумму от 0 до 999 999 999,99.',
      ),
      const SectionTitle('Участники'),
      for (final person in _people)
        Row(
          key: ObjectKey(person),
          children: [
            Expanded(
              child: TextFormField(
                controller: person.controller,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Имя'),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Введите имя.' : null,
              ),
            ),
            IconButton(
              tooltip: 'Убрать участника',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: _people.length == 1
                  ? null
                  : () {
                      setState(() => _people.remove(person));
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => person.controller.dispose(),
                      );
                    },
            ),
          ],
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _people.add(_PersonField(null, ''))),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Добавить участника'),
        ),
      ),
    ],
  );
}

class _PersonField {
  _PersonField(this.id, String name)
    : controller = TextEditingController(text: name);
  final int? id;
  final TextEditingController controller;
}
