import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/models.dart';
import 'trip_repository.dart';

class PhotoStorage {
  PhotoStorage(this._repository);
  final TripRepository _repository;
  final _picker = ImagePicker();
  bool _picking = false;

  Future<Directory> _directory() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory(
      path.join(docs.path, 'trip_photos'),
    ).create(recursive: true);
  }

  Future<File> file(String localPath) async =>
      File(path.join((await _directory()).path, path.basename(localPath)));

  Future<Uint8List> readBytes(String localPath) async =>
      (await file(localPath)).readAsBytes();

  Future<void> pick(int tripId, DateTime date) async {
    if (_picking) return;
    _picking = true;
    File? pending;
    try {
      pending = File(path.join((await _directory()).path, '.pending'));
      await pending.writeAsString(
        jsonEncode([tripId, calendarDate(date).millisecondsSinceEpoch]),
        flush: true,
      );
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 88,
      );
      if (picked != null) await _attach(tripId, date, picked);
    } finally {
      _picking = false;
      if (pending != null && await pending.exists()) await pending.delete();
    }
  }

  Future<void> recover() async {
    final dir = await _directory();
    final pending = File(path.join(dir.path, '.pending'));
    final recovered = await _picker.retrieveLostData();
    if (await pending.exists()) {
      try {
        final target =
            jsonDecode(await pending.readAsString()) as List<dynamic>;
        final tripId = target[0] as int;
        final date = DateTime.fromMillisecondsSinceEpoch(
          target[1] as int,
          isUtc: true,
        );
        final trips = await _repository.listTrips();
        if (trips.any(
          (row) => row.trip.id == tripId && row.trip.containsDate(date),
        )) {
          for (final picked in recovered.files ?? <XFile>[]) {
            await _attach(tripId, date, picked);
          }
        }
      } finally {
        await pending.delete();
      }
    }
    final referenced = await _repository.photoPaths();
    await for (final child in dir.list(followLinks: false)) {
      if (child is File && !referenced.contains(path.basename(child.path))) {
        await remove(path.basename(child.path));
      }
    }
  }

  Future<void> _attach(int tripId, DateTime date, XFile source) async {
    final random = Random.secure();
    final token = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final name = 'photo-$token';
    final target = await file(name);
    try {
      await source.saveTo(target.path);
      await _repository.addPhoto(tripId, date, name);
    } catch (_) {
      await remove(name);
      rethrow;
    }
  }

  Future<void> remove(String localPath) async {
    try {
      final target = await file(localPath);
      if (await target.exists()) await target.delete();
    } on FileSystemException {
      // The next startup reconciles files with the database again.
    }
  }
}
