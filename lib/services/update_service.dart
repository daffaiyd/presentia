import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Informasi pembaruan aplikasi dari rilis GitHub publik `daffaiyd/presentia-app`.
class AppUpdate {
  final String currentVersion;
  final String latestVersion;
  final String title;
  final String notes;
  final String downloadUrl;

  const AppUpdate({
    required this.currentVersion,
    required this.latestVersion,
    required this.title,
    required this.notes,
    required this.downloadUrl,
  });
}

class UpdateCheckResult {
  final AppUpdate? update;
  final bool failed;
  const UpdateCheckResult({this.update, this.failed = false});
}

/// Menghapus awalan "v", metadata build ("+3") dan akhiran prarilis ("-beta.1").
String normalizeVersion(String raw) {
  var s = raw.trim();
  if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
  final plus = s.indexOf('+');
  if (plus >= 0) s = s.substring(0, plus);
  final dash = s.indexOf('-');
  if (dash >= 0) s = s.substring(0, dash);
  return s.trim();
}

List<int>? _parseParts(String raw) {
  final norm = normalizeVersion(raw);
  if (norm.isEmpty) return null;
  final pieces = norm.split('.');
  final nums = <int>[];
  for (final p in pieces) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    nums.add(n);
  }
  return nums;
}

/// Mengembalikan true bila [latest] lebih baru daripada [current] (SemVer numerik).
bool isNewerVersion(String latest, String current) {
  final a = _parseParts(latest);
  final b = _parseParts(current);
  if (a == null || b == null) return false;
  final len = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < len; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av != bv) return av > bv;
  }
  return false;
}

/// Mem-parsing respons JSON GitHub Releases (`/releases/latest`) menjadi [AppUpdate],
/// atau null bila draf, prarilis, atau versi tidak lebih baru dari [currentVersion].
AppUpdate? parseLatestRelease(Map<String, dynamic> json, String currentVersion) {
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = (json['tag_name'] as String?)?.trim() ?? '';
  if (tag.isEmpty || !isNewerVersion(tag, currentVersion)) return null;

  var downloadUrl = UpdateService.defaultDownloadUrl;
  final assets = json['assets'];
  if (assets is List) {
    for (final item in assets) {
      if (item is Map) {
        final name = (item['name'] as String?)?.toLowerCase() ?? '';
        final url = (item['browser_download_url'] as String?)?.trim() ?? '';
        if (name.endsWith('.apk') && url.startsWith('https://')) {
          downloadUrl = url;
          break;
        }
      }
    }
  }

  final latest = normalizeVersion(tag);
  final cur = normalizeVersion(currentVersion);
  final title = ((json['name'] as String?)?.trim() ?? '').isNotEmpty ? (json['name'] as String).trim() : 'Presentia $latest';
  final notes = (json['body'] as String?)?.trim() ?? '';

  return AppUpdate(
    currentVersion: cur,
    latestVersion: latest,
    title: title,
    notes: notes,
    downloadUrl: downloadUrl,
  );
}

class UpdateService {
  static const latestReleaseApi = 'https://api.github.com/repos/daffaiyd/presentia-app/releases/latest';
  static const defaultDownloadUrl = 'https://github.com/daffaiyd/presentia-app/releases/latest/download/presentia.apk';
  static const _dismissedKey = 'presentia.dismissedUpdate';

  static String? _cachedVersion;

  static Future<String> currentVersion() async {
    if (_cachedVersion != null && _cachedVersion!.isNotEmpty) return _cachedVersion!;
    try {
      final info = await PackageInfo.fromPlatform();
      _cachedVersion = info.version;
      return info.version;
    } catch (_) {
      return '';
    }
  }

  static Future<String?> dismissedVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_dismissedKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> dismissVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedKey, normalizeVersion(version));
    } catch (_) {}
  }

  static Future<UpdateCheckResult> checkForUpdate({String? installedVersion}) async {
    final current = installedVersion ?? await currentVersion();
    if (current.isEmpty) return const UpdateCheckResult(failed: true);

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(latestReleaseApi)).timeout(const Duration(seconds: 8));
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'Presentia-App/$current');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const UpdateCheckResult(failed: true);
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return const UpdateCheckResult(failed: true);
      return UpdateCheckResult(update: parseLatestRelease(decoded, current));
    } catch (e) {
      debugPrint('update check: $e');
      return const UpdateCheckResult(failed: true);
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> openDownload(AppUpdate update) async {
    final uri = Uri.tryParse(update.downloadUrl);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
