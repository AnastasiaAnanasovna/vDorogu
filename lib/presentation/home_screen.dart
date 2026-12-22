import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../domain/share_formatter.dart';
import 'common.dart';
import 'trip_form.dart';
import 'trip_screen.dart';
import 'trip_store.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _buildingDemo = false;

  Future<void> _create(TripStore store) async {
    final id = await Navigator.of(
      context,
    ).push<int>(MaterialPageRoute(builder: (_) => TripForm(store: store)));
    if (mounted && id != null) await _open(store, id);
  }

  Future<void> _open(TripStore store, int id) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TripScreen(store: store, tripId: id),
        ),
      );

  Future<void> _demo(TripStore store) async {
    setState(() => _buildingDemo = true);
    try {
      final id = await store.demo();
      if (mounted) await _open(store, id);
    } catch (error) {
      if (mounted) showProblem(context, error);
    } finally {
      if (mounted) setState(() => _buildingDemo = false);
    }
  }

  void _about() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('О приложении')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.luggage_outlined, size: 64),
            const SizedBox(height: 14),
            Text(
              'ВДорогу',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Сборы, бюджет и дневник поездок',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            const Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle('Приватность'),
                  SizedBox(height: 10),
                  Text(
                    'Все данные и фотографии хранятся только на этом устройстве. «ВДорогу» работает офлайн, без регистрации, рекламы и аналитики.',
                  ),
                  SizedBox(height: 12),
                  Text(
                    kIsWeb
                        ? 'Кнопка «Поделиться» копирует сводку. Её можно вставить в сообщение или заметку.'
                        : 'Кнопка «Поделиться» передаёт выбранный текст в системное меню Android. Вы сами выбираете приложение и получателя.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TripStore>();
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.explore_outlined),
            SizedBox(width: 9),
            Text('ВДорогу'),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _about,
            tooltip: 'О приложении',
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      floatingActionButton: store.trips.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _create(store),
              icon: const Icon(Icons.add),
              label: const Text('Новая поездка'),
            ),
      body: SafeArea(
        top: false,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
          itemCount: store.trips.isEmpty ? 2 : store.trips.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 18),
                child: _TripsHeader(),
              );
            }
            if (store.trips.isEmpty) {
              return Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle(
                      'Поездок пока нет',
                      leading: Icon(Icons.luggage_outlined),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _buildingDemo ? null : () => _create(store),
                      icon: const Icon(Icons.add),
                      label: const Text('Создать первую поездку'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _buildingDemo ? null : () => _demo(store),
                      icon: const Icon(Icons.explore_outlined),
                      label: Text(
                        _buildingDemo ? 'Загрузка…' : 'Загрузить демо-поездку',
                      ),
                    ),
                  ],
                ),
              );
            }
            final overview = store.trips[index - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _TripCard(
                overview: overview,
                onTap: () => _open(store, overview.trip.id!),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TripsHeader extends StatelessWidget {
  const _TripsHeader();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff123d34), Color(0xff176453)],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Мои поездки',
                  style: text.headlineMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 7),
                Text(
                  'Списки вещей, расходы и планы по дням',
                  style: text.bodyLarge?.copyWith(
                    color: const Color(0xffddf2e7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x22ffffff),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.route_outlined,
              size: 31,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.overview, required this.onTap});
  final TripOverview overview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trip = overview.trip;
    final progress = overview.packingProgress;
    final budget = trip.budgetKopecks;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(trip.title, style: theme.textTheme.titleLarge),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${tripDates(trip)} · ${durationLabel(trip.dayCount)}',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              Text(
                'Сборы · ${(progress * 100).round()}%',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: progress,
                semanticsLabel: 'Прогресс сборов',
              ),
              const SizedBox(height: 12),
              Text(
                'Потрачено ${formatMoney(overview.spentKopecks)}${budget == null ? '' : ' / ${formatMoney(budget)}'}',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
