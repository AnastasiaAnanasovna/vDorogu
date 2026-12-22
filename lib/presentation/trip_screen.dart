import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/trip_repository.dart';
import '../domain/models.dart';
import 'budget_tab.dart';
import 'common.dart';
import 'diary_tab.dart';
import 'packing_tab.dart';
import 'trip_form.dart';
import 'trip_store.dart';

typedef TripMutation =
    Future<void> Function(
      Future<void> Function(TripRepository repository) operation,
    );

class TripScreen extends StatefulWidget {
  const TripScreen({required this.store, required this.tripId, super.key});
  final TripStore store;
  final int tripId;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  TripDetails? _details;
  bool _loading = true;
  bool _busy = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final details = await widget.store.repository.load(widget.tripId);
      if (mounted) setState(() => _details = details);
    } catch (error) {
      if (mounted) showProblem(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _change(Future<void> Function(TripRepository) operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation(widget.store.repository);
      await _load();
      await widget.store.refresh();
    } catch (error) {
      if (mounted) showProblem(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => TripForm(store: widget.store, details: _details),
      ),
    );
    if (id != null && mounted) await _load();
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      'Удалить поездку?',
      'Вещи, расходы, планы, заметки и фотографии этой поездки будут удалены.',
    );
    if (!mounted || !confirmed) return;
    setState(() => _busy = true);
    try {
      await widget.store.deleteTrip(widget.tripId);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showProblem(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      appBar: AppBar(
        title: Text(details?.trip.title ?? 'Поездка'),
        actions: [
          if (details != null)
            PopupMenuButton<String>(
              tooltip: 'Действия с поездкой',
              enabled: !_busy,
              onSelected: (action) {
                if (action == 'edit') {
                  _edit();
                } else {
                  _delete();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: Text('Редактировать поездку'),
                ),
                PopupMenuItem(value: 'delete', child: Text('Удалить поездку')),
              ],
            ),
        ],
      ),
      body: details == null
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator(semanticsLabel: 'Загрузка')
                  : TextButton(
                      onPressed: _load,
                      child: const Text('Повторить загрузку'),
                    ),
            )
          : SafeArea(
              top: false,
              child: AbsorbPointer(
                absorbing: _busy,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${tripDates(details.trip)} · ${durationLabel(details.trip.dayCount)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    if (_busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Сохранение',
                      ),
                    Expanded(
                      child: IndexedStack(
                        index: _tab,
                        children: [
                          PackingTab(details: details, mutate: _change),
                          BudgetTab(details: details, mutate: _change),
                          DiaryTab(
                            details: details,
                            mutate: _change,
                            storage: widget.store.photos,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: details == null
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (index) => setState(() => _tab = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.checklist),
                  label: 'Сборы',
                ),
                NavigationDestination(
                  icon: Icon(Icons.account_balance_wallet_outlined),
                  label: 'Бюджет',
                ),
                NavigationDestination(
                  icon: Icon(Icons.event_note_outlined),
                  label: 'Дни',
                ),
              ],
            ),
    );
  }
}

Future<void> chooseAndShare(
  BuildContext context, {
  required String title,
  required String general,
  required TripDetails details,
  required String Function(int?) format,
}) async {
  final selection = await showModalBottomSheet<({int? participantId})>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .66,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: SectionTitle(title),
            ),
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(general),
              onTap: () => Navigator.pop(context, (participantId: null)),
            ),
            for (final person in details.participants)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(person.name),
                subtitle: const Text('Персональная сводка'),
                onTap: () => Navigator.pop(context, (participantId: person.id)),
              ),
          ],
        ),
      ),
    ),
  );
  if (selection == null || !context.mounted) return;
  try {
    await SharePlus.instance.share(
      ShareParams(text: format(selection.participantId), subject: title),
    );
  } catch (error) {
    if (context.mounted) {
      showProblem(context, StateError('Не удалось открыть меню «Поделиться».'));
    }
  }
}
