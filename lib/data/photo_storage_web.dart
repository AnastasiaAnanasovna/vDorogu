import 'dart:math';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import 'trip_repository.dart';

class PhotoStorage {
  PhotoStorage(this._repository);

  final TripRepository _repository;
  final _picker = ImagePicker();
  bool _picking = false;

  Future<void> pick(int tripId, DateTime date) async {
    if (_picking) return;
    _picking = true;
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 88,
      );
      if (photo == null) return;

      final random = Random.secure();
      final token = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await _repository.addPhoto(
        tripId,
        date,
        'photo-$token',
        contents: await photo.readAsBytes(),
      );
    } finally {
      _picking = false;
    }
  }

  Future<Uint8List> readBytes(String localPath) =>
      _repository.loadPhotoContents(localPath);

  // The browser picker has no pending files to recover.
  Future<void> recover() async {}

  // Deleting the photo record also deletes its stored bytes.
  Future<void> remove(String localPath) async {}
}
