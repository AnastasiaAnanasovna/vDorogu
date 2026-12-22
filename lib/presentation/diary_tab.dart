import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/photo_storage.dart';
import '../domain/models.dart';
import 'common.dart';
import 'trip_screen.dart';

class DiaryTab extends StatefulWidget {
  const DiaryTab({
    required this.details,
    required this.mutate,
    required this.storage,
    super.key,
  });
  final TripDetails details;
  final TripMutation mutate;
  final PhotoStorage storage;

  @override
  State<DiaryTab> createState() => _DiaryTabState();
}

class _DiaryTabState extends State<DiaryTab> {
  int _index = 0;
  int get _tripId => widget.details.trip.id!;

  @override
  void didUpdateWidget(covariant DiaryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldDay = oldWidget.details.trip.dateAt(_index);
    _index = oldDay
        .difference(widget.details.trip.start)
        .inDays
        .clamp(0, widget.details.trip.dayCount - 1);
  }

  Future<void> _chooseDay() async {
    final trip = widget.details.trip;
    final selected = await showDatePicker(
      context: context,
      initialDate: trip.dateAt(_index),
      firstDate: trip.start,
      lastDate: trip.end,
    );
    if (selected != null && mounted) {
      setState(
        () => _index = calendarDate(selected).difference(trip.start).inDays,
      );
    }
  }

  Future<void> _editPlan(DateTime date, [PlanItem? plan]) async {
    final result = await Navigator.of(context).push<PlanItem>(
      MaterialPageRoute(
        builder: (_) => _PlanForm(date: date, original: plan),
      ),
    );
    if (result != null && mounted) {
      await widget.mutate((repo) => repo.savePlan(_tripId, result));
    }
  }

  Future<void> _deletePlan(PlanItem plan) async {
    if (await confirmDelete(context, 'Удалить «${plan.title}»?') && mounted) {
      await widget.mutate((repo) => repo.deletePlan(_tripId, plan.id!));
    }
  }

  Future<void> _editNote(DateTime date, String old) async {
    final result = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => _NoteForm(initial: old)));
    if (result != null && mounted) {
      await widget.mutate((repo) => repo.saveNote(_tripId, date, result));
    }
  }

  Future<void> _preview(DayPhoto photo) async {
    final delete = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PhotoScreen(photo: photo, storage: widget.storage),
      ),
    );
    if (delete == true && mounted) {
      await widget.mutate((repo) async {
        await repo.deletePhoto(_tripId, photo.id);
        await widget.storage.remove(photo.localPath);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final trip = details.trip;
    final date = trip.dateAt(_index);
    final today = calendarDate(DateTime.now());
    final past = date.isBefore(today);
    final future = date.isAfter(today);
    final dayPlans = details.plans.where((plan) => plan.date == date).toList();
    final dayPhotos = details.photos
        .where((photo) => photo.date == date)
        .toList();
    final note = details.notes[date] ?? '';
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Panel(
          color: theme.colorScheme.primaryContainer,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Предыдущий день',
                    onPressed: _index == 0
                        ? null
                        : () => setState(() => _index--),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: _chooseDay,
                      child: Text('День ${_index + 1} из ${trip.dayCount}'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Следующий день',
                    onPressed: _index + 1 == trip.dayCount
                        ? null
                        : () => setState(() => _index++),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Text(weekdayDate(date), style: theme.textTheme.headlineSmall),
              const SizedBox(height: 6),
              if (past)
                const Chip(
                  avatar: Icon(Icons.check_circle_outline, size: 18),
                  label: Text('Прошедший'),
                ),
              if (!past && !future)
                const Chip(
                  avatar: Icon(Icons.today_outlined, size: 18),
                  label: Text('Сегодня'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('План дня'),
              const SizedBox(height: 8),
              if (dayPlans.isEmpty) const Text('Пока нет мероприятий.'),
              for (final plan in dayPlans)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Checkbox(
                    value: plan.isDone,
                    semanticLabel: 'Выполнено: ${plan.title}',
                    onChanged: (value) => widget.mutate(
                      (repo) => repo.setPlanDone(_tripId, plan.id!, value!),
                    ),
                  ),
                  title: Text(plan.title),
                  subtitle: Text(
                    MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay(
                        hour: plan.minuteOfDay ~/ 60,
                        minute: plan.minuteOfDay % 60,
                      ),
                      alwaysUse24HourFormat: true,
                    ),
                  ),
                  onTap: () => _editPlan(date, plan),
                  trailing: PopupMenuButton<bool>(
                    tooltip: 'Действия с мероприятием',
                    onSelected: (edit) {
                      if (edit) {
                        _editPlan(date, plan);
                      } else {
                        _deletePlan(plan);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: true, child: Text('Редактировать')),
                      PopupMenuItem(value: false, child: Text('Удалить')),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () => _editPlan(date),
                icon: const Icon(Icons.add),
                label: const Text('Добавить мероприятие'),
              ),
            ],
          ),
        ),
        if (!future) ...[
          const SizedBox(height: 14),
          Panel(
            color: past ? theme.colorScheme.secondaryContainer : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Впечатления и фото'),
                const SizedBox(height: 8),
                Text(note.isEmpty ? 'Что запомнилось в этот день?' : note),
                TextButton.icon(
                  onPressed: () => _editNote(date, note),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(
                    note.isEmpty ? 'Добавить заметку' : 'Изменить заметку',
                  ),
                ),
                if (dayPhotos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: SizedBox(
                      height: 106,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: dayPhotos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final photo = dayPhotos[index];
                          return Semantics(
                            button: true,
                            label: 'Открыть фото ${index + 1}',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _preview(photo),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  width: 106,
                                  child: _LocalPhoto(
                                    key: ValueKey(photo.id),
                                    photo: photo,
                                    storage: widget.storage,
                                    thumbnail: true,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () =>
                      widget.mutate((_) => widget.storage.pick(_tripId, date)),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Добавить фото'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PlanForm extends StatefulWidget {
  const _PlanForm({required this.date, this.original});
  final DateTime date;
  final PlanItem? original;

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.original?.title);
  late int _minute = widget.original?.minuteOfDay ?? 600;
  TimeOfDay get _time => TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _chooseTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _minute = picked.hour * 60 + picked.minute);
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      PlanItem(
        id: widget.original?.id,
        date: widget.date,
        title: _title.text,
        minuteOfDay: _minute,
        isDone: widget.original?.isDone ?? false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: widget.original == null
        ? 'Новое мероприятие'
        : 'Редактировать мероприятие',
    formKey: _form,
    onSave: _save,
    fields: [
      Text(shortDate(widget.date)),
      TextFormField(
        controller: _title,
        maxLength: 160,
        validator: titleError,
        decoration: const InputDecoration(labelText: 'Название мероприятия'),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _chooseTime,
          icon: const Icon(Icons.schedule),
          label: Text(
            'Время: ${MaterialLocalizations.of(context).formatTimeOfDay(_time, alwaysUse24HourFormat: true)}',
          ),
        ),
      ),
    ],
  );
}

class _NoteForm extends StatefulWidget {
  const _NoteForm({required this.initial});
  final String initial;

  @override
  State<_NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<_NoteForm> {
  final _form = GlobalKey<FormState>();
  late final _note = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Впечатления о дне',
    formKey: _form,
    onSave: () => Navigator.pop(context, _note.text),
    fields: [
      TextFormField(
        controller: _note,
        minLines: 5,
        maxLines: 12,
        maxLength: 4000,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Заметка',
          alignLabelWithHint: true,
        ),
      ),
    ],
  );
}

class _PhotoScreen extends StatelessWidget {
  const _PhotoScreen({required this.photo, required this.storage});
  final DayPhoto photo;
  final PhotoStorage storage;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Фото дня'),
      actions: [
        IconButton(
          tooltip: 'Удалить фото',
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            if (await confirmDelete(context, 'Удалить фото из дня?') &&
                context.mounted) {
              Navigator.pop(context, true);
            }
          },
        ),
      ],
    ),
    body: SafeArea(
      child: SizedBox.expand(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(
            child: _LocalPhoto(photo: photo, storage: storage),
          ),
        ),
      ),
    ),
  );
}

class _LocalPhoto extends StatefulWidget {
  const _LocalPhoto({
    required this.photo,
    required this.storage,
    this.thumbnail = false,
    super.key,
  });
  final DayPhoto photo;
  final PhotoStorage storage;
  final bool thumbnail;

  @override
  State<_LocalPhoto> createState() => _LocalPhotoState();
}

class _LocalPhotoState extends State<_LocalPhoto> {
  late final Future<Uint8List> _contents = widget.storage.readBytes(
    widget.photo.localPath,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _contents,
    builder: (context, state) {
      if (state.hasError) {
        return const Icon(
          Icons.broken_image_outlined,
          semanticLabel: 'Фото недоступно',
        );
      }
      if (!state.hasData) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Загрузка фото'),
        );
      }
      return Image.memory(
        state.requireData,
        fit: widget.thumbnail ? BoxFit.cover : BoxFit.contain,
        cacheWidth: widget.thumbnail ? 320 : null,
        errorBuilder: (_, _, _) => const Icon(
          Icons.broken_image_outlined,
          semanticLabel: 'Фото недоступно',
        ),
      );
    },
  );
}
