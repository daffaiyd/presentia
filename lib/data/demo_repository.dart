import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/crew.dart';
import '../models/models.dart';
import '../services/face_vault.dart';
import 'firebase_repository.dart' show emergencyEvent;
import 'repository.dart';

/// Akun demo: tidak perlu rekam wajah, titik geofence selalu mengikuti lokasi akun,
/// dan semua data hanya tersimpan di perangkat (tanpa koneksi database).
/// Masuk dengan email `DEMO` (karyawan), `DEMO-ATASAN` (atasan keduanya) atau `DEMO-MANDOR`
/// (mandor dengan contoh kru harian), password `demo123`.
class DemoAccounts {
  static const password = 'demo123';
  static const companyId = 'demo-company';
  static const projectId = 'demo-proyek';
  static const workerEid = 'demo-pekerja';
  static const supervisorEid = 'demo-atasan';
  static const mandorEid = 'demo-mandor';
  static const mandorUid = 'demo-uid-mandor';

  static final Map<String, Map<String, dynamic>> people = {
    'DEMO': {'uid': 'demo-uid-pekerja', 'eid': workerEid, 'name': 'Pekerja Demo', 'email': 'demo@presentia.app'},
    'DEMO-ATASAN': {'uid': 'demo-uid-atasan', 'eid': supervisorEid, 'name': 'Atasan Demo', 'email': 'demo-atasan@presentia.app'},
    'DEMO-MANDOR': {'uid': mandorUid, 'eid': mandorEid, 'name': 'Mandor Demo', 'email': 'demo-mandor@presentia.app'},
  };

  static bool matches(String identifier) => people.containsKey(identifier.trim().toUpperCase());

  static const _employees = {
    workerEid: {'no': 'DEMO-01', 'name': 'Pekerja Demo', 'position': 'Pelaksana', 'sup': supervisorEid, 'uid': 'demo-uid-pekerja'},
    supervisorEid: {'no': 'DEMO-02', 'name': 'Atasan Demo', 'position': 'Site Manager', 'sup': null, 'uid': 'demo-uid-atasan'},
    mandorEid: {'no': 'DEMO-03', 'name': 'Mandor Demo', 'position': 'Mandor', 'sup': supervisorEid, 'uid': mandorUid},
  };

  static Employee employee(String eid) {
    final d = _employees[eid] ?? _employees[workerEid]!;
    return Employee.fromMap(eid, companyId, {
      'employeeNo': d['no'],
      'name': d['name'],
      'phone': '',
      'email': '',
      'position': d['position'],
      'supervisorId': d['sup'],
      'supervisorName': d['sup'] == null ? null : 'Atasan Demo',
      'projectIds': [projectId],
      'policy': 'onsite',
      'scheduleStart': '07:30',
      'scheduleEnd': '17:00',
      'workDays': [1, 2, 3, 4, 5, 6],
      'status': 'aktif',
      'uid': d['uid'],
      'faceRegistered': true,
      'isMandor': eid == mandorEid,
    });
  }

  /// Contoh kru untuk akun demo mandor.
  static const sampleCrew = [
    {'id': 'demo-kru-1', 'name': 'Slamet Riyadi', 'role': 'Tukang Batu'},
    {'id': 'demo-kru-2', 'name': 'Joko Susilo', 'role': 'Tukang Besi'},
    {'id': 'demo-kru-3', 'name': 'Wahyu Hidayat', 'role': 'Kenek'},
    {'id': 'demo-kru-4', 'name': 'Agus Setiawan', 'role': 'Laden'},
  ];

  static const company = Company(id: companyId, name: 'Presentia Demo', address: 'Data hanya tersimpan di perangkat ini');
}

class DemoRepository implements Repository {
  static const _storeKey = 'presentia_demo_store_v2';
  static const _sessionKey = 'presentia_demo_session';

  final _changes = StreamController<void>.broadcast();
  Map<String, dynamic> _store = {'events': <dynamic>[], 'requests': <dynamic>[], 'photos': <String, dynamic>{}};
  bool _loaded = false;

  @override
  bool get isDemo => true;

  static Future<bool> hasSession() async => (await SharedPreferences.getInstance()).getString(_sessionKey) != null;

  Future<void> _load() async {
    if (_loaded) return;
    final raw = (await SharedPreferences.getInstance()).getString(_storeKey);
    if (raw != null) {
      try {
        _store = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }
    _store['events'] ??= <dynamic>[];
    _store['requests'] ??= <dynamic>[];
    _store['photos'] ??= <String, dynamic>{};
    _store['crew'] ??= <String, dynamic>{
      DemoAccounts.mandorUid: [for (final w in DemoAccounts.sampleCrew) {...w, 'phone': '', 'active': true}],
    };
    _store['crewDays'] ??= <String, dynamic>{};
    _loaded = true;
  }

  Future<void> _persist() async {
    await (await SharedPreferences.getInstance()).setString(_storeKey, jsonEncode(_store));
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

  Person _person(String key) {
    final p = DemoAccounts.people[key]!;
    return Person(
      uid: p['uid'] as String,
      name: p['name'] as String,
      email: p['email'] as String,
      employment: EmploymentRef(companyId: DemoAccounts.companyId, employeeId: p['eid'] as String, companyName: DemoAccounts.company.name),
    );
  }

  // ------------------------------------------------------------------ akun

  @override
  Future<Person?> currentPerson() async {
    final key = (await SharedPreferences.getInstance()).getString(_sessionKey);
    if (key == null || !DemoAccounts.people.containsKey(key)) return null;
    await _load();
    return _person(key);
  }

  @override
  Future<Person> signInEmail(String email, String password) async {
    final key = email.trim().toUpperCase();
    if (!DemoAccounts.people.containsKey(key)) throw AuthFailure('Akun demo tidak dikenal.');
    if (password != DemoAccounts.password) throw AuthFailure('Email atau password salah.');
    await _load();
    await (await SharedPreferences.getInstance()).setString(_sessionKey, key);
    return _person(key);
  }

  @override
  Future<Person> registerEmail(String name, String email, String password) => throw AuthFailure('Tidak tersedia untuk akun demo.');
  @override
  Future<Person> signInGoogle() => throw AuthFailure('Tidak tersedia untuk akun demo.');
  @override
  Future<void> sendPasswordReset(String email) => throw AuthFailure('Tidak tersedia untuk akun demo.');

  @override
  Future<void> signOut() async => (await SharedPreferences.getInstance()).remove(_sessionKey);

  // Akun demo tidak memakai email sungguhan, jadi selalu dianggap terverifikasi.
  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<bool> checkEmailVerified() async => true;

  // ------------------------------------------------------------------ kepegawaian

  @override
  Future<InvitePreview> checkInvite(String code) => throw AuthFailure('Tidak tersedia untuk akun demo.');
  @override
  Future<Person> redeemInvite(Person me, InvitePreview invite) => throw AuthFailure('Tidak tersedia untuk akun demo.');
  @override
  Future<Person> clearEmployment(Person me) async => me;

  @override
  Stream<Employee?> watchEmployee(EmploymentRef ref) => _watch(() => DemoAccounts.employee(ref.employeeId));
  @override
  Future<Employee?> getEmployee(EmploymentRef ref) async => DemoAccounts.employee(ref.employeeId);
  @override
  Future<Company?> getCompany(String companyId) async => DemoAccounts.company;

  @override
  Stream<List<Project>> watchProjects(String companyId) => _watch(() => const [
        Project(id: DemoAccounts.projectId, name: 'Proyek Demo', address: 'Mengikuti lokasi Anda saat ini', lat: 0, lng: 0, radius: 100),
      ]);

  @override
  Future<void> markFaceRegistered(EmploymentRef ref) async {}

  @override
  Future<void> recordLivenessExploit(EmploymentRef ref, {required int nextCount, required bool flagged, required String reason}) async {}
  @override
  Future<FaceVault?> getFaceVault(String companyId, String employeeId) async => null;
  @override
  Future<void> saveFaceVault(String companyId, FaceVault vault, {String? emailLookupId, String? employeeNoLookupId}) async {}
  @override
  Future<void> updateVaultShiftHint(String companyId, String employeeId, VaultShiftHint? hint) async {}
  @override
  Future<FaceVault?> lookupColleagueVault(String companyId, String identifier) async => null;
  @override
  Future<void> saveColleagueEvent(AttendanceEvent event, {VaultShiftHint? nextShift}) async {}

  @override
  Stream<List<EmploymentHistory>> watchEmploymentHistory(String uid) => _watch(() => [
        EmploymentHistory(
          companyId: DemoAccounts.companyId,
          companyName: DemoAccounts.company.name,
          employeeId: DemoAccounts.people.values.firstWhere((p) => p['uid'] == uid, orElse: () => DemoAccounts.people['DEMO']!)['eid'] as String,
          employeeNo: '',
          position: '',
        ),
      ]);

  // ------------------------------------------------------------------ presensi

  List<AttendanceEvent> get _events =>
      (_store['events'] as List).map((e) => AttendanceEvent.fromJson(e as Map)).toList()..sort((a, b) => a.time.compareTo(b.time));

  @override
  Stream<List<AttendanceEvent>> watchMyMonth(String companyId, String uid, String month) =>
      _watch(() => _events.where((e) => e.uid == uid && e.month == month).toList());

  @override
  Stream<List<AttendanceEvent>> watchMyDates(String companyId, String uid, List<String> dates) =>
      _watch(() => _events.where((e) => e.uid == uid && dates.contains(e.date)).toList());

  @override
  Future<void> saveEvent(AttendanceEvent e) async {
    await _load();
    final list = _store['events'] as List;
    if (list.any((x) => (x as Map)['id'] == e.id)) return;
    list.add(e.toJson());
    await _persist();
  }

  // ------------------------------------------------------------------ pengajuan

  List<LeaveRequest> get _reqs =>
      (_store['requests'] as List).map((e) => LeaveRequest.fromMap((e as Map)['id'].toString(), e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Future<void> _saveReqs(List<LeaveRequest> list) async {
    _store['requests'] = list.map((r) => _json({...r.toMap(), 'id': r.id})).toList();
    await _persist();
  }

  @override
  Stream<List<LeaveRequest>> watchMyRequests(String companyId, String uid) => _watch(() => _reqs.where((r) => r.uid == uid).toList());

  @override
  Stream<LeaveRequest?> watchRequest(String companyId, String id) => _watch(() {
        for (final r in _reqs) {
          if (r.id == id) return r;
        }
        return null;
      });

  @override
  Future<LeaveRequest> submitRequest(String companyId, LeaveRequest draft, {Uint8List? photo}) async {
    await _load();
    final id = const Uuid().v4();
    final r = LeaveRequest.fromMap(id, {...draft.toMap(), 'hasPhoto': photo != null, 'createdAt': DateTime.now()});
    if (photo != null) (_store['photos'] as Map)[id] = base64Encode(photo);
    await _saveReqs([..._reqs, r]);
    return r;
  }

  @override
  Future<void> cancelRequest(String companyId, LeaveRequest r) async {
    await _load();
    await _saveReqs(_reqs.map((e) => e.id == r.id ? e.copyWith(status: RequestStatus.dibatalkan, reviewedAt: DateTime.now()) : e).toList());
  }

  @override
  Future<Uint8List?> loadPhoto(String companyId, String requestId) async {
    await _load();
    final data = (_store['photos'] as Map)[requestId];
    return data is String ? base64Decode(data) : null;
  }

  // ------------------------------------------------------------------ atasan

  @override
  Stream<List<LeaveRequest>> watchApprovals(String companyId, String supervisorEid) =>
      _watch(() => _reqs.where((r) => r.approverId == supervisorEid).toList());

  @override
  Stream<List<Employee>> watchTeam(String companyId, String supervisorEid) =>
      _watch(() => supervisorEid == DemoAccounts.supervisorEid
          ? [DemoAccounts.employee(DemoAccounts.mandorEid), DemoAccounts.employee(DemoAccounts.workerEid)]
          : const <Employee>[]);

  @override
  Stream<List<AttendanceEvent>> watchEmployeeDates(String companyId, String employeeId, List<String> dates) =>
      _watch(() => _events.where((e) => e.employeeId == employeeId && dates.contains(e.date)).toList());

  @override
  Future<void> reviewRequest(String companyId, LeaveRequest r, bool approve, Person reviewer, {String? note}) async {
    await _load();
    final updated = r.copyWith(
      status: approve ? RequestStatus.disetujui : RequestStatus.ditolak,
      reviewedByName: reviewer.name,
      reviewedAt: DateTime.now(),
      reviewNote: note,
    );
    await _saveReqs(_reqs.map((e) => e.id == r.id ? updated : e).toList());
    if (approve && r.type == RequestType.darurat) await saveEvent(emergencyEvent(companyId, r));
  }

  // ------------------------------------------------------------------ kru mandor

  List<CrewWorker> _crew(String uid) {
    final list = ((_store['crew'] as Map)[uid] as List? ?? const [])
        .map((e) => CrewWorker.fromMap((e as Map)['id'].toString(), e))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Map _days(String uid) => ((_store['crewDays'] as Map)[uid] ??= <String, dynamic>{}) as Map;

  @override
  Stream<List<CrewWorker>> watchCrew(String uid) => _watch(() => _crew(uid));

  @override
  Future<void> saveCrewWorker(String uid, CrewWorker w) async {
    await _load();
    final others = _crew(uid).where((x) => x.id != w.id);
    (_store['crew'] as Map)[uid] = [for (final x in [...others, w]) {...x.toMap(), 'id': x.id}];
    await _persist();
  }

  @override
  Stream<CrewDay?> watchCrewDay(String uid, String date) => _watch(() {
        final m = _days(uid)[date];
        return m is Map ? CrewDay.fromMap(date, m) : null;
      });

  @override
  Stream<List<CrewDay>> watchCrewDays(String uid, String from, String to) => _watch(() => [
        for (final e in _days(uid).entries)
          if (e.value is Map && e.key.toString().compareTo(from) >= 0 && e.key.toString().compareTo(to) <= 0)
            CrewDay.fromMap(e.key.toString(), e.value as Map),
      ]);

  @override
  Future<void> saveCrewDay(String uid, CrewDay d) async {
    await _load();
    _days(uid)[d.date] = d.toMap();
    await _persist();
  }
}
