import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/formatters.dart';
import '../models/models.dart';
import '../services/device_id_service.dart';
import '../services/face_store.dart';
import 'demo_repository.dart';
import 'firebase_repository.dart';
import 'repository.dart';

enum AppStage { loading, loggedOut, needsFace, ready }

enum LocState { checking, serviceOff, denied, deniedForever, ok }

class AttendanceResult {
  final AttendanceMark mark;
  final bool offline;
  AttendanceResult(this.mark, this.offline);
}

class Session extends ChangeNotifier {
  Session({required this.firebaseReady});

  final bool firebaseReady;

  AppStage stage = AppStage.loading;
  Repository? repo;
  UserProfile? user;
  String deviceId = '';
  String? startupMessage;

  Project? _project;
  AttendanceDay? _todayRemote;
  List<LeaveRequest> myRequests = [];
  List<OfflineRecord> pending = [];

  Position? position;
  LocState locState = LocState.checking;
  bool online = true;
  bool syncing = false;

  String _todayKey = Fmt.dateKey(DateTime.now());

  StreamSubscription? _projectSub, _todaySub, _reqSub, _posSub, _connSub;
  Timer? _clock;

  bool get isDemo => repo?.isDemo ?? false;
  String get todayKey => _todayKey;

  // ---------- Proyek & geofence ----------

  /// Untuk akun demo, titik geofence selalu berada di lokasi akun saat ini.
  Project? get project {
    final p = _project;
    if (p == null) return null;
    if (isDemo) {
      final pos = position;
      return pos == null ? null : p.copyWith(lat: pos.latitude, lng: pos.longitude);
    }
    return p;
  }

  double? distanceTo(double lat, double lng) {
    final p = project;
    if (p == null) return null;
    return Geolocator.distanceBetween(p.lat, p.lng, lat, lng);
  }

  double? get distance {
    final pos = position;
    if (pos == null) return null;
    return distanceTo(pos.latitude, pos.longitude);
  }

  bool get inRadius {
    final d = distance, p = project;
    if (d == null || p == null) return false;
    return d <= p.radius;
  }

  // ---------- Kehadiran hari ini ----------

  AttendanceDay? get today {
    final u = user;
    if (u == null) return null;
    var d = _todayRemote ?? AttendanceDay(uid: u.uid, projectId: u.projectId, date: _todayKey);
    for (final r in pending.where((r) => r.date == _todayKey)) {
      d = d.merge(r.kind, r.mark);
    }
    if (d.checkIn == null && d.checkOut == null) return null;
    return d;
  }

  AttendanceKind? get nextKind {
    final t = today;
    if (t?.checkIn == null) return AttendanceKind.masuk;
    if (t?.checkOut == null) return AttendanceKind.pulang;
    return null;
  }

  LeaveRequest? get pendingEmergencyToday {
    final now = DateTime.now();
    for (final r in myRequests) {
      if (r.type == RequestType.darurat && r.status == RequestStatus.menunggu && Fmt.sameDay(r.createdAt, now) && r.attendanceKind == nextKind) {
        return r;
      }
    }
    return null;
  }

  LeaveRequest? get leaveToday {
    final now = DateTime.now();
    for (final r in myRequests) {
      if (r.type != RequestType.darurat && r.status == RequestStatus.disetujui && r.coversDay(now)) return r;
    }
    return null;
  }

  bool isPendingOffline(String date, AttendanceKind kind) => pending.any((r) => r.date == date && r.kind == kind);

  // ---------- Siklus hidup ----------

  Future<void> start() async {
    deviceId = await DeviceIdService.get();
    try {
      if (await DemoRepository.hasSession()) {
        final r = DemoRepository();
        final u = await r.restore(deviceId);
        if (u != null) {
          repo = r;
          user = u;
          await _enterApp();
          return;
        }
      }
      if (firebaseReady && FirebaseAuth.instance.currentUser != null) {
        final r = FirebaseRepository();
        UserProfile? u;
        try {
          u = await r.restore(deviceId).timeout(const Duration(seconds: 12));
        } catch (_) {
          u = await _cachedProfile(FirebaseAuth.instance.currentUser!.uid);
        }
        if (u != null) {
          repo = r;
          user = u;
          if (!await FaceStore.has(u.uid)) {
            if (u.faceRegistered) {
              startupMessage = 'Data wajah tidak ditemukan di perangkat ini. Hubungi admin proyek untuk pendaftaran ulang wajah.';
              await r.signOut();
              repo = null;
              user = null;
            } else {
              stage = AppStage.needsFace;
              notifyListeners();
              return;
            }
          } else {
            await _enterApp();
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('restore error: $e');
    }
    stage = AppStage.loggedOut;
    notifyListeners();
  }

  /// Login. Mengembalikan stage berikutnya.
  Future<AppStage> login(String identifier, String password) async {
    final demo = DemoAccounts.matches(identifier);
    if (!demo && !firebaseReady) {
      throw AuthFailure('Server presensi belum dikonfigurasi. Hubungi admin proyek.');
    }
    final r = demo ? DemoRepository() : FirebaseRepository();
    final u = await r.signIn(identifier, password, deviceId);
    if (!demo && !await FaceStore.has(u.uid)) {
      if (u.faceRegistered) {
        await r.signOut();
        throw AuthFailure('Data wajah tidak ditemukan di perangkat ini. Hubungi admin proyek untuk pendaftaran ulang wajah.');
      }
      repo = r;
      user = u;
      await _cacheProfile(u);
      stage = AppStage.needsFace;
      notifyListeners();
      return stage;
    }
    repo = r;
    user = u;
    if (!demo) await _cacheProfile(u);
    await _enterApp();
    return stage;
  }

  Future<void> completeFaceEnrollment(List<List<double>> vectors) async {
    final u = user!;
    await FaceStore.save(u.uid, vectors);
    try {
      await repo!.markFaceRegistered(u.uid);
    } catch (_) {}
    await _enterApp();
  }

  Future<void> logout() async {
    _stopStreams();
    await repo?.signOut();
    repo = null;
    user = null;
    _project = null;
    _todayRemote = null;
    myRequests = [];
    pending = [];
    stage = AppStage.loggedOut;
    notifyListeners();
  }

  Future<void> _enterApp() async {
    final u = user!;
    _project = await _cachedProject(u.projectId);
    pending = await _loadPending(u.uid);
    stage = AppStage.ready;
    notifyListeners();
    _startStreams();
  }

  void _startStreams() {
    final u = user!;
    final r = repo!;
    _stopStreams();
    _projectSub = r.watchProject(u.projectId).listen((p) {
      if (p != null) {
        _project = p;
        if (!r.isDemo) _cacheProject(p);
        notifyListeners();
      }
    }, onError: (e) => debugPrint('project stream: $e'));
    _subscribeToday();
    _reqSub = r.watchMyRequests(u.uid).listen((list) {
      myRequests = list;
      notifyListeners();
    }, onError: (e) => debugPrint('requests stream: $e'));
    _startLocation();
    _startConnectivity();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      final k = Fmt.dateKey(DateTime.now());
      if (k != _todayKey) {
        _todayKey = k;
        _subscribeToday();
      }
      notifyListeners();
    });
  }

  void _subscribeToday() {
    _todaySub?.cancel();
    _todayRemote = null;
    _todaySub = repo!.watchDay(user!.uid, _todayKey).listen((d) {
      _todayRemote = d;
      notifyListeners();
    }, onError: (e) => debugPrint('today stream: $e'));
  }

  void _stopStreams() {
    _projectSub?.cancel();
    _todaySub?.cancel();
    _reqSub?.cancel();
    _posSub?.cancel();
    _connSub?.cancel();
    _clock?.cancel();
    _projectSub = _todaySub = _reqSub = _posSub = _connSub = null;
    _clock = null;
  }

  @override
  void dispose() {
    _stopStreams();
    super.dispose();
  }

  // ---------- Lokasi ----------

  Future<LocState> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocState.serviceOff;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) return LocState.deniedForever;
    if (perm == LocationPermission.denied) return LocState.denied;
    return LocState.ok;
  }

  Future<void> _startLocation() async {
    locState = await _ensurePermission();
    notifyListeners();
    if (locState != LocState.ok) return;
    _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3),
    ).listen((p) {
      position = p;
      notifyListeners();
    }, onError: (e) => debugPrint('position stream: $e'));
    try {
      position ??= await Geolocator.getLastKnownPosition();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> retryLocation() => _startLocation();

  Future<void> openLocationSettings() async {
    if (locState == LocState.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  void onResume() {
    if (stage == AppStage.ready && locState != LocState.ok) _startLocation();
  }

  /// Posisi terbaru yang akurat untuk pencatatan kehadiran.
  Future<Position?> freshPosition() async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 15)),
      );
      position = p;
      notifyListeners();
      return p;
    } catch (_) {
      return position;
    }
  }

  // ---------- Koneksi & presensi offline ----------

  Future<void> _startConnectivity() async {
    final c = Connectivity();
    try {
      final initial = await c.checkConnectivity();
      online = initial.any((r) => r != ConnectivityResult.none);
    } catch (_) {}
    notifyListeners();
    _connSub?.cancel();
    _connSub = c.onConnectivityChanged.listen((results) {
      final was = online;
      online = results.any((r) => r != ConnectivityResult.none);
      notifyListeners();
      if (!was && online) syncOffline();
    });
    if (online && pending.isNotEmpty) syncOffline();
  }

  Future<AttendanceResult> recordAttendance(AttendanceKind kind, Position pos) async {
    final u = user!;
    final p = project!;
    final now = DateTime.now();
    final dist = distanceTo(pos.latitude, pos.longitude) ?? 0;
    final mark = AttendanceMark(
      time: now,
      lat: pos.latitude,
      lng: pos.longitude,
      accuracy: pos.accuracy,
      distance: dist,
      inRadius: dist <= p.radius,
      lateMinutes: kind == AttendanceKind.masuk ? lateMinutesFor(now, u.scheduleStart) : 0,
      earlyMinutes: kind == AttendanceKind.pulang ? earlyMinutesFor(now, u.scheduleEnd) : 0,
    );
    final date = Fmt.dateKey(now);
    if (repo!.isDemo) {
      await repo!.saveMark(user: u, projectId: p.id, date: date, kind: kind, mark: mark, deviceId: deviceId);
      return AttendanceResult(mark, false);
    }
    if (online) {
      try {
        await repo!
            .saveMark(user: u, projectId: p.id, date: date, kind: kind, mark: mark, deviceId: deviceId)
            .timeout(const Duration(seconds: 12));
        return AttendanceResult(mark, false);
      } catch (_) {}
    }
    final rec = OfflineRecord(id: const Uuid().v4(), uid: u.uid, projectId: p.id, date: date, kind: kind, mark: mark.withSource('offline'));
    pending = [...pending, rec];
    await _savePending(u.uid);
    notifyListeners();
    return AttendanceResult(rec.mark, true);
  }

  /// Mengirim catatan presensi offline ke server. Mengembalikan jumlah yang berhasil.
  Future<int> syncOffline() async {
    final u = user;
    if (u == null || syncing || pending.isEmpty || isDemo) return 0;
    syncing = true;
    notifyListeners();
    var done = 0;
    for (final r in List<OfflineRecord>.from(pending)) {
      try {
        await repo!
            .saveMark(user: u, projectId: r.projectId, date: r.date, kind: r.kind, mark: r.mark, deviceId: deviceId)
            .timeout(const Duration(seconds: 15));
        pending = pending.where((e) => e.id != r.id).toList();
        await _savePending(u.uid);
        done++;
      } catch (_) {
        break;
      }
    }
    syncing = false;
    notifyListeners();
    return done;
  }

  Future<LeaveRequest> submitRequest(LeaveRequest draft, {File? photo}) async {
    if (!isDemo && photo != null && !online) {
      throw AuthFailure('Butuh koneksi internet untuk mengunggah foto pendukung.');
    }
    return repo!.submitRequest(draft, photo: photo);
  }

  Future<void> updateProjectLocation(double lat, double lng, int radius) async {
    await repo!.updateProjectLocation(user!.projectId, lat, lng, radius, user!.name);
  }

  // ---------- Cache lokal ----------

  static const _pendingPrefix = 'offline_queue_';

  Future<List<OfflineRecord>> _loadPending(String uid) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('$_pendingPrefix$uid');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => OfflineRecord.fromJson(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePending(String uid) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('$_pendingPrefix$uid', jsonEncode(pending.map((e) => e.toJson()).toList()));
  }

  Future<void> _cacheProfile(UserProfile u) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('cache_profile', jsonEncode({...u.toMap(), 'uid': u.uid}));
  }

  Future<UserProfile?> _cachedProfile(String uid) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('cache_profile');
    if (raw == null) return null;
    final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (m['uid'] != uid) return null;
    final u = UserProfile.fromMap(uid, m);
    return u.deviceId == deviceId ? u : null;
  }

  Future<void> _cacheProject(Project pr) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('cache_project_${pr.id}', jsonEncode(pr.toMap()));
  }

  Future<Project?> _cachedProject(String id) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('cache_project_$id');
    if (raw == null) return null;
    return Project.fromMap(id, Map<String, dynamic>.from(jsonDecode(raw) as Map));
  }
}
