import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../domain/share_formatter.dart';
import 'common.dart';
import 'trip_screen.dart';

class PackingTab extends StatefulWidget {
  const PackingTab({
    required this.details,
    required this.mutate,
    this.onPacked,
    super.key,
  });
  final TripDetails details;
  final TripMutation mutate;
  final Future<void> Function(PackingItem item, bool packed)? onPacked;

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

  Widget _itemRow(PackingItem item, {required bool first, required bool last}) {
    final colors = Theme.of(context).colorScheme;
    const corner = Radius.circular(16);
    return ListTile(
      key: ValueKey(item.id),
      tileColor: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: first ? corner : Radius.zero,
          bottom: last ? corner : Radius.zero,
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
      leading: Checkbox(
        value: item.isPacked,
        semanticLabel: 'Собрано: ${item.title}',
        onChanged: (value) {
          final onPacked = widget.onPacked;
          if (onPacked != null) {
            onPacked(item, value!);
          } else {
            widget.mutate((repo) => repo.setPacked(_tripId, item.id!, value!));
          }
        },
      ),
      title: Text('${item.title} ×${item.quantity}'),
      onTap: () => _edit(item),
      trailing: PopupMenuButton<_PackingAction>(
        tooltip: 'Действия с вещью',
        onSelected: (action) {
          switch (action) {
            case _PackingAction.assign:
              _assign(item);
            case _PackingAction.edit:
              _edit(item);
            case _PackingAction.delete:
              _delete(item);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: _PackingAction.assign,
            child: Text('Назначить ответственного'),
          ),
          PopupMenuItem(
            value: _PackingAction.edit,
            child: Text('Редактировать'),
          ),
          PopupMenuItem(value: _PackingAction.delete, child: Text('Удалить')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final names = details.participantNames;
    final groups = <int?, Map<PackingCategory, List<PackingItem>>>{};
    for (final item in details.packing) {
      final owner = item.assignedParticipantId;
      if (_filter != null && _filter != (owner ?? 0)) continue;
      final categories = groups.putIfAbsent(owner, () => {});
      categories.putIfAbsent(item.category, () => []).add(item);
    }
    for (final categories in groups.values) {
      for (final items in categories.values) {
        items.sort((first, second) {
          final byTitle = first.title.toLowerCase().compareTo(
            second.title.toLowerCase(),
          );
          return byTitle != 0 ? byTitle : first.id!.compareTo(second.id!);
        });
      }
    }
    final sections = <int?, String>{...names, null: 'Общие вещи'};
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final children = <Widget Function()>[
      () => Panel(
        color: colors.primaryContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle(
              'Прогресс сборов',
              leading: Icon(Icons.inventory_2_outlined),
            ),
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
      () => const SizedBox(height: 12),
      () => Wrap(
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
      () => const SizedBox(height: 8),
      () => Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: _edit,
          icon: const Icon(Icons.add),
          label: const Text('Добавить вещь'),
        ),
      ),
      if (groups.isEmpty)
        () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Text('Здесь пока нет вещей.'),
        ),
      for (final section in sections.entries)
        if (groups.containsKey(section.key)) ...[
          () => Padding(
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 6),
            child: SectionTitle(
              section.value,
              leading: Icon(
                section.key == null
                    ? Icons.groups_outlined
                    : Icons.person_outline,
              ),
            ),
          ),
          for (final category in PackingCategory.values)
            if (groups[section.key]![category] case final items?) ...[
              () => Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 4, 6),
                child: Text(
                  category.label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              for (final (index, item) in items.indexed)
                () => _itemRow(
                  item,
                  first: index == 0,
                  last: index == items.length - 1,
                ),
            ],
        ],
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: children.length,
      itemBuilder: (_, index) => children[index](),
    );
  }
}

enum _PackingAction { assign, edit, delete }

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
