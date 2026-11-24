import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Data wajah terdaftar ([FaceRecognition.buildTemplate]) disimpan HANYA di perangkat (terenkripsi),
/// tidak pernah dikirim ke server. Bentuk isinya ditentukan implementasi pengenalan wajah.
class FaceStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  static String _key(String uid) => 'face_template_$uid';

  static Future<bool> has(String uid) async => (await load(uid)) != null;

  static Future<String?> load(String uid) async {
    try {
      final raw = await _storage.read(key: _key(uid));
      return raw == null || raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String uid, String template) => _storage.write(key: _key(uid), value: template);
}
