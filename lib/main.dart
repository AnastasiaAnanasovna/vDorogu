import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/database.dart';
import 'core/theme.dart';
import 'data/photo_storage.dart';
import 'data/trip_repository.dart';
import 'presentation/home_screen.dart';
import 'presentation/trip_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VdoroguApp());
}

class VdoroguApp extends StatefulWidget {
  const VdoroguApp({super.key});

  @override
  State<VdoroguApp> createState() => _VdoroguAppState();
}

class _VdoroguAppState extends State<VdoroguApp> {
  late Future<TripStore> _loading = _start();

  Future<TripStore> _start() async {
    await initializeDateFormatting('ru_RU');
    final repository = TripRepository(await openTripDatabase());
    final photos = PhotoStorage(repository);
    final store = TripStore(repository, photos);
    try {
      await photos.recover();
    } catch (error) {
      debugPrint('Не удалось восстановить выбор фотографий: $error');
    }
    await store.refresh();
    return store;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ВДорогу',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ru', 'RU'),
    supportedLocales: const [Locale('ru', 'RU')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    builder: kIsWeb
        ? (context, child) => Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: child,
            ),
          )
        : null,
    home: FutureBuilder<TripStore>(
      future: _loading,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return ChangeNotifierProvider.value(
            value: snapshot.requireData,
            child: const HomeScreen(),
          );
        }
        return Scaffold(
          body: Center(
            child: snapshot.hasError
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Не удалось открыть хранилище поездок.'),
                      TextButton(
                        onPressed: () => setState(() => _loading = _start()),
                        child: const Text('Повторить'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(
                    semanticsLabel: 'Загрузка поездок',
                  ),
          ),
        );
      },
    ),
  );
}
