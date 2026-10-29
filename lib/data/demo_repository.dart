import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'firebase_repository.dart' show lateMinutesFor;
import 'repository.dart';

/// Akun demo: tidak perlu rekam wajah, titik geofence selalu mengikuti lokasi akun,
/// dan semua data hanya tersimpan di perangkat (tanpa koneksi database).
class DemoAccounts {
  static const password = 'demo123';
  static const projectId = 'demo-proyek';

  static final Map<String, Map<String, dynamic>> users = {
    'DEMO': {
      'uid': 'demo-pekerja',
      'name': 'Pekerja Demo',
      'workerId': 'DEMO',
      'phone': '0800-0000-0001',
      'role': 'pekerja',
      'position': 'Pekerja struktur',
      'company': 'Presentia Demo',
      'projectId': projectId,
      'mandorName': 'Mandor Demo',
      'status': 'aktif',
      'scheduleStart': '07:30',
      'scheduleEnd': '17:00',
    },
    'DEMO-MANDOR': {
      'uid': 'demo-mandor',
      'name': 'Mandor Demo',
      'workerId': 'DEMO-MANDOR',
      'phone': '0800-0000-0002',
      'role': 'mandor',
      'position': 'Mandor lapangan',
      'company': 'Presentia Demo',
      'projectId': projectId,
      'mandorName': 'Admin Proyek',
      'status': 'aktif',
      'scheduleStart': '07:30',
      'scheduleEnd': '17:00',
    },
  };

  static bool matches(String identifier) => users.containsKey(identifier.trim().toUpperCase());
}

class DemoRepository implements Repository {
  static const _storeKey = 'presentia_demo_store';
  static const _sessionKey = 'presentia_demo_session';

  final _changes = StreamController<void>.broadcast();
  Map<String, dynamic> _store = {'attendance': <String, dynamic>{}, 'requests': <dynamic>[], 'radius': 100};
  bool _loaded = false;

  @override
  bool get isDemo => true;

  static Future<bool> hasSession() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_sessionKey) != null;
  }

  Future<void> _load() async {
    if (_loaded) return;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_storeKey);
    if (raw != null) {
      try {
        _store = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    _store['attendance'] ??= <String, dynamic>{};
    _store['requests'] ??= <dynamic>[];
    _store['radius'] ??= 100;
    _loaded = true;
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_storeKey, jsonEncode(_store));
    _changes.add(null);
  }

  Stream<T> _watch<T>(T Function() compute) async* {
    await _load();
    yield compute();
    await for (final _ in _changes.stream) {
      yield compute();
    }
  }

  dynamic _json(dynamic v) => encodeDates(v, (d) => d.millisecondsSinceEpoch);

  UserProfile _profile(String key) {
    final m = DemoAccounts.users[key]!;
    return UserProfile.fromMap(m['uid'] as String, m, isDemo: true);
  }

  @override
  Future<UserProfile> signIn(String identifier, String password, String deviceId) async {
    final key = identifier.trim().toUpperCase();
    if (!DemoAccounts.users.containsKey(key)) throw AuthFailure('ID Pekerja atau nomor HP tidak terdaftar.');
    if (password != DemoAccounts.password) throw AuthFailure('Password salah. Periksa kembali password Anda.');
    await _load();
    final p = await SharedPreferences.getInstance();
    await p.setString(_sessionKey, key);
    return _profile(key);
  }

  @override
  Future<UserProfile?> restore(String deviceId) async {
    final p = await SharedPreferences.getInstance();
    final key = p.getString(_sessionKey);
    if (key == null || !DemoAccounts.users.containsKey(key)) return null;
    await _load();
    return _profile(key);
  }

  @override
  Future<void> signOut() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_sessionKey);
  }

  @override
  Future<void> markFaceRegistered(String uid) async {}

  @override
  Stream<Project?> watchProject(String projectId) => _watch(() => Project(
        id: DemoAccounts.projectId,
        name: 'Proyek Demo',
        address: 'Mengikuti lokasi Anda saat ini',
        lat: 0,
        lng: 0,
        radius: toInt(_store['radius'], 100),
      ));

  @override
  Future<void> updateProjectLocation(String projectId, double lat, double lng, int radius, String byName) async {
    await _load();
    // Titik akun demo selalu mengikuti lokasi pengguna; hanya radius yang disimpan.
    _store['radius'] = radius;
    await _persist();
  }

  Map<String, dynamic> get _att => Map<String, dynamic>.from(_store['attendance'] as Map);

  @override
  Stream<AttendanceDay?> watchDay(String uid, String date) => _watch(() {
        final m = _att['${uid}_${date.replaceAll('-', '')}'];
        return m == null ? null : AttendanceDay.fromMap(m as Map);
      });

  @override
  Stream<List<AttendanceDay>> watchMonth(String uid, String month) => _watch(() {
        final list = _att.values
            .map((e) => AttendanceDay.fromMap(e as Map))
            .where((d) => d.uid == uid && d.date.startsWith(month))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        return list;
      });

  Future<void> _putMark(String uid, String projectId, String date, AttendanceKind kind, AttendanceMark mark) async {
    await _load();
    final id = '${uid}_${date.replaceAll('-', '')}';
    final att = _att;
    final existing = att[id] == null ? AttendanceDay(uid: uid, projectId: projectId, date: date) : AttendanceDay.fromMap(att[id] as Map);
    att[id] = _json(existing.merge(kind, mark).toMap());
    _store['attendance'] = att;
    await _persist();
  }

  @override
  Future<void> saveMark({
    required UserProfile user,
    required String projectId,
    required String date,
    required AttendanceKind kind,
    required AttendanceMark mark,
    required String deviceId,
  }) =>
      _putMark(user.uid, projectId, date, kind, mark);

  List<LeaveRequest> get _reqs =>
      (_store['requests'] as List).map((e) => LeaveRequest.fromMap((e as Map)['id'].toString(), e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Future<void> _saveReqs(List<LeaveRequest> list) async {
    _store['requests'] = list.map((r) => _json({...r.toMap(), 'id': r.id})).toList();
    await _persist();
  }

  @override
  Future<LeaveRequest> submitRequest(LeaveRequest draft, {File? photo}) async {
    await _load();
    final id = const Uuid().v4();
    var r = LeaveRequest.fromMap(id, draft.toMap());
    if (photo != null) {
      final dir = await getApplicationDocumentsDirectory();
      final dest = File('${dir.path}/demo_$id.jpg');
      await photo.copy(dest.path);
      r = r.copyWith(photoUrl: dest.path);
    }
    await _saveReqs([..._reqs, r]);
    return r;
  }

  @override
  Stream<List<LeaveRequest>> watchMyRequests(String uid) => _watch(() => _reqs.where((r) => r.uid == uid).toList());

  @override
  Stream<LeaveRequest?> watchRequest(String id) => _watch(() {
        for (final r in _reqs) {
          if (r.id == id) return r;
        }
        return null;
      });

  @override
  Stream<List<LeaveRequest>> watchProjectRequests(String projectId) =>
      _watch(() => _reqs.where((r) => r.projectId == projectId).toList());

  @override
  Future<void> reviewRequest(LeaveRequest r, bool approve, UserProfile reviewer) async {
    await _load();
    final updated = r.copyWith(
      status: approve ? RequestStatus.disetujui : RequestStatus.ditolak,
      reviewedByName: reviewer.name,
      reviewedAt: DateTime.now(),
    );
    await _saveReqs(_reqs.map((e) => e.id == r.id ? updated : e).toList());
    if (approve && r.type == RequestType.darurat) {
      final kind = r.attendanceKind ?? AttendanceKind.masuk;
      final t = r.createdAt;
      final date = '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
      await _putMark(
        r.uid,
        r.projectId,
        date,
        kind,
        AttendanceMark(
          time: t,
          lat: r.lat ?? 0,
          lng: r.lng ?? 0,
          accuracy: r.accuracy ?? 0,
          distance: r.distance ?? 0,
          inRadius: false,
          lateMinutes: kind == AttendanceKind.masuk ? lateMinutesFor(t, r.scheduleStart) : 0,
          source: 'darurat',
        ),
      );
    }
  }
}
