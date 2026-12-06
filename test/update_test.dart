import 'package:flutter_test/flutter_test.dart';
import 'package:presentia/services/update_service.dart';

void main() {
  group('isNewerVersion', () {
    test('detects newer major, minor, and patch versions including multi-digit', () {
      expect(isNewerVersion('v1.0.3', '1.0.2'), isTrue);
      expect(isNewerVersion('v1.0.10', '1.0.2'), isTrue);
      expect(isNewerVersion('1.1.0', '1.0.9'), isTrue);
      expect(isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(isNewerVersion('v1.0.3+4', '1.0.2+3'), isTrue);
    });

    test('returns false for equal, older, or malformed versions', () {
      expect(isNewerVersion('v1.0.2', '1.0.2'), isFalse);
      expect(isNewerVersion('1.0.1', '1.0.2'), isFalse);
      expect(isNewerVersion('0.9.9', '1.0.0'), isFalse);
      expect(isNewerVersion('', '1.0.2'), isFalse);
      expect(isNewerVersion('invalid', '1.0.2'), isFalse);
    });
  });

  group('parseLatestRelease', () {
    test('extracts presentia.apk asset URL and release notes when newer', () {
      final u = parseLatestRelease(
        {
          'tag_name': 'v1.0.3',
          'name': 'Presentia 1.0.3',
          'body': '- Perbaikan peta dan mode gelap',
          'draft': false,
          'prerelease': false,
          'assets': [
            {
              'name': 'presentia.apk',
              'browser_download_url': 'https://github.com/daffaiyd/presentia-app/releases/download/v1.0.3/presentia.apk',
            },
          ],
        },
        '1.0.2',
      );
      expect(u, isNotNull);
      expect(u!.currentVersion, '1.0.2');
      expect(u.latestVersion, '1.0.3');
      expect(u.notes, '- Perbaikan peta dan mode gelap');
      expect(u.downloadUrl, 'https://github.com/daffaiyd/presentia-app/releases/download/v1.0.3/presentia.apk');
    });

    test('falls back to latest APK URL if asset list has no apk', () {
      final u = parseLatestRelease({'tag_name': 'v1.1.0', 'assets': []}, '1.0.2');
      expect(u, isNotNull);
      expect(u!.downloadUrl, UpdateService.defaultDownloadUrl);
    });

    test('ignores drafts, prereleases, and non-newer versions', () {
      expect(parseLatestRelease({'tag_name': 'v1.0.3', 'draft': true}, '1.0.2'), isNull);
      expect(parseLatestRelease({'tag_name': 'v1.0.3', 'prerelease': true}, '1.0.2'), isNull);
      expect(parseLatestRelease({'tag_name': 'v1.0.2'}, '1.0.2'), isNull);
    });

    test('parses min_version directive from release notes and strips it from display notes', () {
      final required = parseLatestRelease(
        {
          'tag_name': 'v2.0.0',
          'body': 'min_version: 2.0.0\n\n- Brankas wajah terenkripsi\n- Presensi rekan',
          'assets': [],
        },
        '1.0.2',
      );
      expect(required, isNotNull);
      expect(required!.minVersion, '2.0.0');
      expect(required.required, isTrue);
      expect(required.notes, '- Brankas wajah terenkripsi\n- Presensi rekan');

      final optional = parseLatestRelease(
        {
          'tag_name': 'v2.1.0',
          'body': 'min_version: 2.0.0\n- Perbaikan kecil',
          'assets': [],
        },
        '2.0.0',
      );
      expect(optional, isNotNull);
      expect(optional!.minVersion, '2.0.0');
      expect(optional.required, isFalse);
      expect(optional.notes, '- Perbaikan kecil');
    });
  });

  group('parseRemoteAppConfig & mergeUpdates', () {
    test('marks update required when installed version is below minVersion', () {
      final u = parseRemoteAppConfig(
        {
          'minVersion': '2.0.0',
          'latestVersion': '2.0.1',
          'message': 'Pembaruan keamanan wajib dipasang.',
          'downloadUrl': 'https://presentia.my.id/presentia.apk',
        },
        '1.0.2',
      );
      expect(u, isNotNull);
      expect(u!.required, isTrue);
      expect(u.minVersion, '2.0.0');
      expect(u.latestVersion, '2.0.1');
      expect(u.notes, 'Pembaruan keamanan wajib dipasang.');
      expect(u.downloadUrl, 'https://presentia.my.id/presentia.apk');
    });

    test('returns optional update when installed meets minVersion but trails latestVersion', () {
      final u = parseRemoteAppConfig({'minVersion': '2.0.0', 'latestVersion': '2.1.0'}, '2.0.0');
      expect(u, isNotNull);
      expect(u!.required, isFalse);
      expect(u.latestVersion, '2.1.0');
    });

    test('returns null when installed version is up to date', () {
      expect(parseRemoteAppConfig({'minVersion': '2.0.0', 'latestVersion': '2.0.0'}, '2.0.0'), isNull);
    });

    test('merges GitHub release with remote Firestore required flag', () {
      final gh = parseLatestRelease(
        {
          'tag_name': 'v2.0.0',
          'body': '- Fitur baru',
          'assets': [
            {
              'name': 'presentia.apk',
              'browser_download_url': 'https://github.com/daffaiyd/presentia-app/releases/download/v2.0.0/presentia.apk',
            },
          ],
        },
        '1.0.2',
      );
      final remote = parseRemoteAppConfig({'minVersion': '2.0.0', 'message': 'Wajib perbarui.'}, '1.0.2');
      final merged = mergeUpdates(gh, remote);
      expect(merged, isNotNull);
      expect(merged!.required, isTrue);
      expect(merged.latestVersion, '2.0.0');
      expect(merged.downloadUrl, 'https://github.com/daffaiyd/presentia-app/releases/download/v2.0.0/presentia.apk');
      expect(merged.notes, 'Wajib perbarui.');
    });
  });
}
