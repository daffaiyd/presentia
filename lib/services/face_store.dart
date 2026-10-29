import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Vektor wajah disimpan HANYA di perangkat (terenkripsi), tidak pernah dikirim ke server.
class FaceStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  static String _key(String uid) => 'face_vectors_$uid';

  static Future<bool> has(String uid) async => (await load(uid)).isNotEmpty;

  static Future<List<List<double>>> load(String uid) async {
    try {
      final raw = await _storage.read(key: _key(uid));
      if (raw == null) return [];
      final list = jsonDecode(raw) as List;
      return list.map((e) => (e as List).map((v) => (v as num).toDouble()).toList()).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(String uid, List<List<double>> vectors) async {
    await _storage.write(key: _key(uid), value: jsonEncode(vectors));
  }
}
