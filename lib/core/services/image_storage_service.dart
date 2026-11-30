import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PickedImage {
  const PickedImage({required this.bytes, required this.extension});

  final Uint8List bytes;
  final String extension;
}

abstract class ImageStorageService {
  Future<PickedImage?> pickImage();
  Future<String> upload({
    required String bucket,
    required String path,
    required Uint8List bytes,
  });
  Future<String> createSignedUrl({
    required String bucket,
    required String path,
  });
  Future<void> delete({required String bucket, required String path});
}

class SupabaseImageStorageService implements ImageStorageService {
  SupabaseImageStorageService(this._client);

  final SupabaseClient _client;
  final Map<String, String> _signedUrlCache = {};

  @override
  Future<PickedImage?> pickImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 80,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      throw StateError('Please choose an image smaller than 5 MB.');
    }
    final lower = file.name.toLowerCase();
    final extension = lower.endsWith('.png')
        ? 'png'
        : lower.endsWith('.webp')
        ? 'webp'
        : lower.endsWith('.jpg') || lower.endsWith('.jpeg')
        ? 'jpg'
        : '';
    if (extension.isEmpty) {
      throw StateError('Please choose a JPG, PNG or WebP image.');
    }
    return PickedImage(bytes: bytes, extension: extension);
  }

  @override
  Future<String> upload({
    required String bucket,
    required String path,
    required Uint8List bytes,
  }) async {
    await _client.storage.from(bucket).uploadBinary(path, bytes);
    return path;
  }

  @override
  Future<String> createSignedUrl({
    required String bucket,
    required String path,
  }) async {
    final key = '$bucket:$path';
    final cached = _signedUrlCache[key];
    if (cached != null) return cached;
    final url = await _client.storage
        .from(bucket)
        .createSignedUrl(path, 60 * 60);
    _signedUrlCache[key] = url;
    return url;
  }

  @override
  Future<void> delete({required String bucket, required String path}) async {
    await _client.storage.from(bucket).remove([path]);
  }
}
