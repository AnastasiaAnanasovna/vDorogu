import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final _pendingPacking = <int>{};
  int _tab = 0;
  final _pages = PageController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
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
    if (_busy || _pendingPacking.isNotEmpty) return;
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

  Future<void> _setPacked(PackingItem item, bool packed) async {
    final itemId = item.id!;
    if (_busy || item.isPacked == packed || !_pendingPacking.add(itemId)) {
      return;
    }
    var updated = _details!.withPackedItem(item, packed);
    setState(() => _details = updated);
    final store = widget.store;
    try {
      await store.repository.setPacked(widget.tripId, itemId, packed);
    } catch (error) {
      updated = _details!.withPackedItem(item, item.isPacked);
      if (mounted) {
        setState(() => _details = updated);
        showProblem(context, error);
      } else {
        _details = updated;
      }
    } finally {
      _pendingPacking.remove(itemId);
      if (_pendingPacking.isEmpty) store.updatePackingProgress(_details!);
    }
  }

  Future<void> _edit() async {
    if (_pendingPacking.isNotEmpty) return;
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => TripForm(store: widget.store, details: _details),
      ),
    );
    if (id != null && mounted) await _load();
  }

  Future<void> _delete() async {
    if (_pendingPacking.isNotEmpty) return;
    final confirmed = await confirmDelete(
      context,
      'Удалить поездку?',
      'Вещи, расходы, планы, заметки и фотографии этой поездки будут удалены.',
    );
    if (!mounted || !confirmed || _pendingPacking.isNotEmpty) return;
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
                    _TripDateHeader(trip: details.trip),
                    if (_busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Сохранение',
                      ),
                    Expanded(
                      child: PageView.builder(
                        controller: _pages,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: 3,
                        itemBuilder: (context, index) => _RetainedTab(
                          child: switch (index) {
                            0 => PackingTab(
                              details: details,
                              mutate: _change,
                              onPacked: _setPacked,
                            ),
                            1 => BudgetTab(details: details, mutate: _change),
                            _ => DiaryTab(
                              details: details,
                              mutate: _change,
                              storage: widget.store.photos,
                            ),
                          },
                        ),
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
              onDestinationSelected: (index) {
                _pages.jumpToPage(index);
                setState(() => _tab = index);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.checklist),
                  selectedIcon: Icon(Icons.checklist_rtl_rounded),
                  label: 'Сборы',
                ),
                NavigationDestination(
                  icon: Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                  label: 'Бюджет',
                ),
                NavigationDestination(
                  icon: Icon(Icons.event_note_outlined),
                  selectedIcon: Icon(Icons.event_note_rounded),
                  label: 'Дни',
                ),
              ],
            ),
    );
  }
}

class _TripDateHeader extends StatelessWidget {
  const _TripDateHeader({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 2),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.calendar_today_outlined,
            size: 17,
            color: theme.colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${tripDates(trip)} · ${durationLabel(trip.dayCount)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RetainedTab extends StatefulWidget {
  const _RetainedTab({required this.child});
  final Widget child;

  @override
  State<_RetainedTab> createState() => _RetainedTabState();
}

class _RetainedTabState extends State<_RetainedTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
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
  final content = format(selection.participantId);
  if (kIsWeb) {
    try {
      await Clipboard.setData(ClipboardData(text: content));
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Сводка скопирована')));
      }
    } catch (_) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            scrollable: true,
            content: SelectableText(content),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Закрыть'),
              ),
            ],
          ),
        );
      }
    }
    return;
  }
  try {
    await SharePlus.instance.share(ShareParams(text: content, subject: title));
  } catch (error) {
    if (context.mounted) {
      showProblem(context, StateError('Не удалось открыть меню «Поделиться».'));
    }
  }
}
