import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../domain/share_formatter.dart';
import 'common.dart';
import 'trip_screen.dart';

class PackingTab extends StatefulWidget {
  const PackingTab({required this.details, required this.mutate, super.key});
  final TripDetails details;
  final TripMutation mutate;

  @override
  State<PackingTab> createState() => _PackingTabState();
}

class _PackingTabState extends State<PackingTab> {
  int? _filter;
  int get _tripId => widget.details.trip.id!;

  @override
  void didUpdateWidget(covariant PackingTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final filter = _filter;
    if (filter != null &&
        filter != 0 &&
        !widget.details.participantNames.containsKey(filter)) {
      _filter = null;
    }
  }

  Future<void> _edit([PackingItem? item]) async {
    final result = await Navigator.of(context).push<PackingItem>(
      MaterialPageRoute(
        builder: (_) =>
            _PackingForm(item: item, people: widget.details.participantNames),
      ),
    );
    if (result != null && mounted) {
      await widget.mutate((repo) => repo.savePacking(_tripId, result));
    }
  }

  Future<void> _assign(PackingItem item) async {
    final chosen = await showModalBottomSheet<({int? id})>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: SectionTitle('Ответственный'),
            ),
            ListTile(
              title: const Text('Общая / Не назначено'),
              selected: item.assignedParticipantId == null,
              onTap: () => Navigator.pop(context, (id: null)),
            ),
            for (final entry in widget.details.participantNames.entries)
              ListTile(
                title: Text(entry.value),
                selected: item.assignedParticipantId == entry.key,
                onTap: () => Navigator.pop(context, (id: entry.key)),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await widget.mutate(
      (repo) => repo.savePacking(
        _tripId,
        PackingItem(
          id: item.id,
          title: item.title,
          category: item.category,
          quantity: item.quantity,
          isPacked: item.isPacked,
          assignedParticipantId: chosen.id,
        ),
      ),
    );
  }

  Future<void> _delete(PackingItem item) async {
    if (await confirmDelete(context, 'Удалить «${item.title}»?') && mounted) {
      await widget.mutate((repo) => repo.deletePacking(_tripId, item.id!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final names = details.participantNames;
    final selected = details.packing
        .where(
          (item) =>
              _filter == null ||
              item.assignedParticipantId == (_filter == 0 ? null : _filter),
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Прогресс сборов'),
              const SizedBox(height: 6),
              Text(
                '${details.packedCount} из ${details.packing.length} · ${(details.packingProgress * 100).round()}%',
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: details.packingProgress,
                semanticsLabel: 'Прогресс сборов',
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                icon: const Icon(Icons.share_outlined),
                label: const Text('Поделиться списком'),
                onPressed: () => chooseAndShare(
                  context,
                  title: 'Поделиться списком',
                  general: 'Общий список',
                  details: details,
                  format: (person) => const ShareFormatter().packing(
                    tripTitle: details.trip.title,
                    items: details.packing,
                    names: names,
                    forParticipantId: person,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (id, label) in <(int?, String)>[
              (null, 'Все вещи'),
              (0, 'Свободные'),
              ...names.entries.map((e) => (e.key, e.value)),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _filter == id,
                onSelected: (_) => setState(() => _filter = id),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: _edit,
            icon: const Icon(Icons.add),
            label: const Text('Добавить вещь'),
          ),
        ),
        if (selected.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Здесь пока нет вещей.'),
          ),
        for (final category in PackingCategory.values)
          if (selected.any((item) => item.category == category)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
              child: SectionTitle(category.label),
            ),
            Card(
              child: Column(
                children: [
                  for (final item in selected.where(
                    (item) => item.category == category,
                  ))
                    ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(4, 2, 2, 2),
                      leading: Checkbox(
                        value: item.isPacked,
                        semanticLabel: 'Собрано: ${item.title}',
                        onChanged: (value) => widget.mutate(
                          (repo) => repo.setPacked(_tripId, item.id!, value!),
                        ),
                      ),
                      title: Text('${item.title} ×${item.quantity}'),
                      onTap: () => _edit(item),
                      subtitle: Align(
                        alignment: Alignment.centerLeft,
                        child: ActionChip(
                          label: Text(
                            names[item.assignedParticipantId] ??
                                'Общая / Не назначено',
                          ),
                          onPressed: () => _assign(item),
                        ),
                      ),
                      trailing: PopupMenuButton<bool>(
                        tooltip: 'Действия с вещью',
                        onSelected: (edit) {
                          if (edit) {
                            _edit(item);
                          } else {
                            _delete(item);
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
      ],
    );
  }
}

class _PackingForm extends StatefulWidget {
  const _PackingForm({required this.item, required this.people});
  final PackingItem? item;
  final Map<int, String> people;

  @override
  State<_PackingForm> createState() => _PackingFormState();
}

class _PackingFormState extends State<_PackingForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.item?.title);
  late final _quantity = TextEditingController(
    text: (widget.item?.quantity ?? 1).toString(),
  );
  late PackingCategory _category =
      widget.item?.category ?? PackingCategory.other;
  late int _owner = widget.item?.assignedParticipantId ?? 0;

  @override
  void dispose() {
    _title.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      PackingItem(
        id: widget.item?.id,
        title: _title.text,
        category: _category,
        quantity: int.parse(_quantity.text.trim()),
        isPacked: widget.item?.isPacked ?? false,
        assignedParticipantId: _owner == 0 ? null : _owner,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: widget.item == null ? 'Новая вещь' : 'Редактировать вещь',
    formKey: _form,
    onSave: _save,
    fields: [
      TextFormField(
        controller: _title,
        maxLength: 100,
        decoration: const InputDecoration(labelText: 'Название вещи'),
        validator: titleError,
      ),
      TextFormField(
        controller: _quantity,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Количество'),
        validator: (value) {
          final number = int.tryParse(value!.trim());
          return number != null && number > 0 && number <= 9999
              ? null
              : 'Введите число от 1 до 9999.';
        },
      ),
      EnumField(
        label: 'Категория',
        value: _category,
        values: PackingCategory.values,
        text: (v) => v.label,
        onChanged: (v) => setState(() => _category = v),
      ),
      EnumField(
        label: 'Ответственный',
        value: _owner,
        values: [0, ...widget.people.keys],
        text: (id) => widget.people[id] ?? 'Общая / Не назначено',
        onChanged: (id) => setState(() => _owner = id),
      ),
    ],
  );
}
