import 'dart:io';

import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';

/// Identitas perangkat yang dipakai untuk mengikat akun ke perangkat pertama.
class DeviceIdService {
  static String? _cached;

  static Future<String> get() async {
    if (_cached != null) return _cached!;
    String? id;
    if (Platform.isAndroid) {
      id = await const AndroidId().getId();
    } else if (Platform.isIOS) {
      id = (await DeviceInfoPlugin().iosInfo).identifierForVendor;
    }
    _cached = (id == null || id.isEmpty) ? 'unknown-device' : '${Platform.operatingSystem}-$id';
    return _cached!;
  }

  static Future<String> model() async {
    try {
      if (Platform.isAndroid) {
        final i = await DeviceInfoPlugin().androidInfo;
        return '${i.manufacturer} ${i.model}';
      }
      if (Platform.isIOS) {
        final i = await DeviceInfoPlugin().iosInfo;
        return i.utsname.machine;
      }
    } catch (_) {}
    return Platform.operatingSystem;
  }
}
