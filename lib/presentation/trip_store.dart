import 'package:flutter/foundation.dart';

import '../data/photo_storage.dart';
import '../data/trip_repository.dart';
import '../domain/models.dart';

class TripStore extends ChangeNotifier {
  TripStore(this.repository, this.photos);
  final TripRepository repository;
  final PhotoStorage photos;
  List<TripOverview> trips = const [];

  Future<void> refresh() async {
    trips = await repository.listTrips();
    notifyListeners();
  }

  Future<int> saveTrip(Trip trip, List<Participant> people) async {
    final id = await repository.saveTrip(trip, people);
    await refresh();
    return id;
  }

  Future<void> deleteTrip(int id) async {
    final paths = await repository.deleteTrip(id);
    for (final path in paths) {
      await photos.remove(path);
    }
    await refresh();
  }

  Future<int> demo() async {
    final id = await repository.createDemo(DateTime.now());
    await refresh();
    return id;
  }
}
