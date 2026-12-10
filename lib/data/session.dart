import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/formatters.dart';
import '../models/attendance.dart';
import '../models/models.dart';
import '../services/face_recognition.dart' show kLivenessFlagThreshold;
import '../services/face_store.dart';
import '../services/face_vault.dart';
import '../services/update_service.dart';
import 'demo_repository.dart';
import 'firebase_repository.dart';
import 'repository.dart';

enum AppStage { loading, signedOut, needsEmailVerification, needsInvite, blocked, needsSecuritySetup, needsSecurityChallenge, needsFace, ready }

enum LocState { checking, serviceOff, denied, deniedForever, ok }

class AttendanceResult {
  final AttendanceEvent event;
  final bool offline;

  /// Menit lembur bila melebihi batas perusahaan (untuk ditawarkan sebagai pengajuan lembur).
  final int overtimeToOffer;

  /// Terisi bila presensi ini dicatat untuk rekan satu perusahaan.
  final String? colleagueName;
  AttendanceResult(this.event, this.offline, {this.overtimeToOffer = 0, this.colleagueName});
}

/// Aksi presensi berikutnya untuk tombol di Beranda.
class AttendanceAction {
  final AttendanceKind kind;
  final Project? project;
  const AttendanceAction(this.kind, this.project);

  String get label => switch (kind) {
        AttendanceKind.masuk => 'Absen Masuk',
        AttendanceKind.pindah => 'Pindah ke ${project?.name ?? 'lokasi lain'}',
        AttendanceKind.pulang => 'Absen Pulang',
      };
}

class Session extends ChangeNotifier {
  Session({required this.firebaseReady});

  final bool firebaseReady;

  AppStage stage = AppStage.loading;
  Repository? repo;
  Person? person;
  Company? company;
  Employee? employee;
  FaceVault? faceVault;
  List<SecurityAnswer>? _pendingSecurityAnswers;

  /// Pesan untuk layar masuk / kode undangan (mis. "akun dilepas dari perusahaan").
  String? notice;

  /// Alasan aplikasi tidak bisa dipakai (stage == blocked).
  String? blockedReason;

  /// Email yang menunggu verifikasi (stage == needsEmailVerification).
  String? verifyEmail;

  List<Project> _projects = [];
  List<AttendanceEvent> _recent = [];
  List<LeaveRequest> myRequests = [];
  List<AttendanceEvent> pending = [];
  List<LeaveRequest> approvals = [];
  List<Employee> team = [];

  Position? position;
  LocState locState = LocState.checking;
  bool online = true;
  bool syncing = false;

  String appVersion = '';
  AppUpdate? availableUpdate;
  bool checkingUpdate = false;
  String? _dismissedUpdateVersion;
  DateTime? _lastUpdateCheck;

  bool get requiresUpdate => !isDemo && availableUpdate?.required == true;
  bool get shouldPromptUpdate =>
      availableUpdate != null && !availableUpdate!.required && availableUpdate!.latestVersion != _dismissedUpdateVersion;

  String _todayKey = Fmt.dateKey(DateTime.now());
  StreamSubscription? _empSub, _projSub, _recentSub, _reqSub, _apprSub, _teamSub, _posSub, _connSub;
  Timer? _clock;

  bool get isDemo => repo?.isDemo ?? false;
  String get todayKey => _todayKey;
  String get cid => person?.employment?.companyId ?? '';
  EmploymentRef? get ref => person?.employment;
  bool get isSupervisor => team.isNotEmpty || approvals.isNotEmpty;

  /// Mandor yang mengelola kru harian; ditandai admin di panel. Hanya mereka yang melihat Kru Saya.
  bool get isMandor => employee?.isMandor == true && employee!.isActive;

  /// Proyek untuk lembar kru hari ini: lokasi presensi yang sedang berjalan, lalu lokasi terdekat.
  Project? get crewProject {
    final current = projectById(currentShift?.currentVisit?.projectId);
    if (current != null) return current;
    final here = projectHere();
    if (here != null) return here;
    return myProjects.length == 1 ? myProjects.first : nearestProject();
  }
  int get pendingApprovals => approvals.where((r) => r.status == RequestStatus.menunggu).length;
  bool get attendanceRequired => employee?.policy != AttendancePolicy.none;

  // ---------- lokasi & proyek

  /// Proyek aktif yang ditugaskan. Untuk akun demo, titiknya selalu di lokasi akun.
  List<Project> get myProjects {
    final e = employee;
    if (e == null) return const [];
    final list = _projects.where((p) => p.isActive && e.projectIds.contains(p.id)).toList();
    if (isDemo) {
      final pos = position;
      return pos == null ? const [] : list.map((p) => p.copyWith(lat: pos.latitude, lng: pos.longitude)).toList();
    }
    return list;
  }

  Project? projectById(String? id) {
    for (final p in myProjects) {
      if (p.id == id) return p;
    }
    for (final p in _projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  double? distanceTo(Project p, [double? lat, double? lng]) {
    final la = lat ?? position?.latitude, ln = lng ?? position?.longitude;
    if (la == null || ln == null) return null;
    return Geolocator.distanceBetween(p.lat, p.lng, la, ln);
  }

  /// Proyek aktif yang ditugaskan untuk daftar ID proyek tertentu (dipakai juga untuk Presensi Rekan).
  List<Project> projectsForIds(List<String> ids) => _projects.where((p) => p.isActive && ids.contains(p.id)).toList();

  /// Proyek dari [ids] yang radiusnya mencakup posisi saat ini.
  Project? projectHereFor(List<String> ids, [double? lat, double? lng]) {
    Project? best;
    double bestD = double.infinity;
    for (final p in projectsForIds(ids)) {
      final d = distanceTo(p, lat, lng);
      if (d != null && d <= p.radius && d < bestD) {
        best = p;
        bestD = d;
      }
    }
    return best;
  }

  /// Proyek yang radiusnya mencakup posisi saat ini (yang terdekat bila lebih dari satu).
  Project? projectHere([double? lat, double? lng]) {
    Project? best;
    double bestD = double.infinity;
    for (final p in myProjects) {
      final d = distanceTo(p, lat, lng);
      if (d != null && d <= p.radius && d < bestD) {
        best = p;
        bestD = d;
      }
    }
    return best;
  }

  Project? nearestProject([double? lat, double? lng]) {
    Project? best;
    double bestD = double.infinity;
    for (final p in myProjects) {
      final d = distanceTo(p, lat, lng);
      if (d != null && d < bestD) {
        best = p;
        bestD = d;
      }
    }
    return best;
  }

  /// Proyek yang ditampilkan di Beranda: lokasi kunjungan berjalan, lokasi saat ini, atau yang terdekat.
  Project? get focusProject => projectById(currentShift?.currentVisit?.projectId) ?? projectHere() ?? nearestProject() ?? (myProjects.isEmpty ? null : myProjects.first);

  // ---------- presensi

  List<AttendanceEvent> get events {
    final ids = _recent.map((e) => e.id).toSet();
    return [..._recent, ...pending.where((e) => !ids.contains(e.id))];
  }

  Shift? get currentShift => openShift(events, DateTime.now());
  Shift? get todayShift => currentShift ?? shiftOn(events, _todayKey);

  LeaveRequest? get leaveToday {
    final now = DateTime.now();
    for (final r in myRequests) {
      if ((r.type == RequestType.izin || r.type == RequestType.sakit) && r.status == RequestStatus.disetujui && r.coversDay(now)) return r;
    }
    return null;
  }

  LeaveRequest? get pendingEmergencyToday {
    final now = DateTime.now();
    final open = currentShift != null;
    for (final r in myRequests) {
      if (r.type != RequestType.darurat || r.status != RequestStatus.menunggu) continue;
      if (!Fmt.sameDay(r.eventTime ?? r.createdAt, now)) continue;
      if ((r.attendanceKind == AttendanceKind.masuk) != open) return r;
    }
    return null;
  }

  bool isPendingOffline(String id) => pending.any((e) => e.id == id);

  /// Alasan tombol presensi tidak dapat dipakai saat ini (null = boleh).
  String? get blockReason {
    final e = employee;
    if (e == null) return 'Memuat data karyawan…';
    if (e.policy == AttendancePolicy.none) return 'Presensi tidak diwajibkan untuk Anda.';
    if (leaveToday != null) return 'Anda tercatat ${leaveToday!.title.toLowerCase()} hari ini.';
    final shift = currentShift;
    if (shift == null && todayShift != null && !todayShift!.isOpen) return 'Presensi hari ini sudah lengkap.';
    if (pendingEmergencyToday != null) return 'Absen Darurat Anda sedang ditinjau atasan.';
    if (e.policy == AttendancePolicy.onsite && myProjects.isEmpty) return 'Anda belum ditugaskan ke proyek mana pun. Hubungi admin.';
    if (locState != LocState.ok) return 'Aktifkan izin lokasi untuk melakukan presensi.';
    if (position == null) return 'Sedang mencari lokasi Anda…';
    if (e.policy == AttendancePolicy.onsite && projectHere() == null) return 'Anda di luar radius lokasi kerja. Gunakan Absen Darurat bila ada kendala.';
    return null;
  }

  /// Aksi utama berikutnya (null bila presensi tidak bisa dilakukan sekarang).
  AttendanceAction? get nextAction {
    if (blockReason != null) return null;
    final here = projectHere();
    final shift = currentShift;
    if (shift == null) return AttendanceAction(AttendanceKind.masuk, here ?? nearestProject());
    final current = shift.currentVisit?.projectId;
    if (here != null && here.id != current) return AttendanceAction(AttendanceKind.pindah, here);
    return AttendanceAction(AttendanceKind.pulang, projectById(current) ?? here);
  }

  /// Aksi kedua (pulang) saat aksi utama adalah pindah lokasi.
  AttendanceAction? get secondaryAction {
    final a = nextAction;
    if (a == null || a.kind != AttendanceKind.pindah) return null;
    return AttendanceAction(AttendanceKind.pulang, a.project);
  }

  /// Jenis presensi untuk Absen Darurat (di luar radius).
  AttendanceKind get emergencyKind => currentShift == null ? AttendanceKind.masuk : AttendanceKind.pulang;

  // ---------- siklus hidup

  Future<void> start() async {
    unawaited(_initUpdateCheck());
    try {
      if (await DemoRepository.hasSession()) {
        final r = DemoRepository();
        final p = await r.currentPerson();
        if (p != null) {
          repo = r;
          person = p;
          await _resolve();
          return;
        }
      }
      if (firebaseReady && FirebaseAuth.instance.currentUser != null) {
        final r = FirebaseRepository();
        Person? p;
        try {
          p = await r.currentPerson().timeout(const Duration(seconds: 12));
          if (p != null) await _cachePerson(p);
        } on EmailNotVerified catch (e) {
          _awaitVerification(r, e.email);
          return;
        } catch (_) {
          p = await _cachedPerson(FirebaseAuth.instance.currentUser!.uid);
        }
        if (p != null) {
          repo = r;
          person = p;
          await _resolve();
          return;
        }
      }
    } catch (e) {
      debugPrint('start error: $e');
    }
    _setStage(AppStage.signedOut);
  }

  Future<void> signInEmail(String email, String password) async {
    final demo = DemoAccounts.matches(email);
    if (!demo && !firebaseReady) throw AuthFailure('Server presensi belum dikonfigurasi.');
    final r = demo ? DemoRepository() : FirebaseRepository();
    await _signIn(r, () => r.signInEmail(email.trim(), password));
  }

  Future<void> register(String name, String email, String password) async {
    if (!firebaseReady) throw AuthFailure('Server presensi belum dikonfigurasi.');
    final r = FirebaseRepository();
    await _signIn(r, () => r.registerEmail(name, email.trim(), password));
  }

  Future<void> signInGoogle() async {
    if (!firebaseReady) throw AuthFailure('Server presensi belum dikonfigurasi.');
    final r = FirebaseRepository();
    await _signIn(r, r.signInGoogle);
  }

  Future<void> _signIn(Repository r, Future<Person> Function() fn) async {
    try {
      await _enter(r, await fn());
    } on EmailNotVerified catch (e) {
      _awaitVerification(r, e.email);
    }
  }

  // ---------- verifikasi email

  void _awaitVerification(Repository r, String email) {
    repo = r;
    person = null;
    verifyEmail = email;
    _setStage(AppStage.needsEmailVerification);
  }

  /// Memeriksa apakah tautan verifikasi sudah dibuka; bila ya, lanjut seperti masuk biasa.
  Future<bool> checkEmailVerified() async {
    final r = repo;
    if (r == null || !await r.checkEmailVerified()) return false;
    final p = await r.currentPerson();
    if (p == null) return false;
    verifyEmail = null;
    await _enter(r, p);
    return true;
  }

  Future<void> resendEmailVerification() => repo!.sendEmailVerification();

  Future<void> sendPasswordReset(String email) => FirebaseRepository().sendPasswordReset(email.trim());

  Future<void> _enter(Repository r, Person p) async {
    repo = r;
    person = p;
    notice = null;
    if (!r.isDemo) await _cachePerson(p);
    await _resolve();
  }

  Future<InvitePreview> checkInvite(String code) => repo!.checkInvite(code);

  Future<void> redeemInvite(InvitePreview invite) async {
    person = await repo!.redeemInvite(person!, invite);
    await _cachePerson(person!);
    notice = null;
    await _resolve();
  }

  /// Menentukan tahap aplikasi dari akun dan data kepegawaiannya.
  Future<void> _resolve() async {
    _stopStreams();
    final p = person!;
    final r = repo!;
    final ref = p.employment;
    if (ref == null) {
      employee = null;
      company = null;
      return _setStage(AppStage.needsInvite);
    }
    Employee? e;
    try {
      e = await r.getEmployee(ref);
      if (e != null && !r.isDemo) await _cacheEmployee(e);
      company = await r.getCompany(ref.companyId);
      if (company != null && !r.isDemo) await _cacheCompany(company!);
    } catch (_) {
      // Offline: pakai salinan terakhir di perangkat.
      e = await _cachedEmployee(p.uid);
      company = await _cachedCompany(ref.companyId);
    }
    if (e == null || e.uid != p.uid) return _unlinked(ref.companyName);
    employee = e;
    if (!await _checkEmployee(e)) return;
    _projects = await _cachedProjects(ref.companyId);
    pending = await _loadPending(p.uid);
    _setStage(AppStage.ready);
    _startStreams();
  }

  /// Memeriksa status, pertanyaan keamanan, dan data wajah. Mengatur stage bila tidak boleh lanjut.
  Future<bool> _checkEmployee(Employee e) async {
    final r = repo!;
    if (!e.isActive) {
      _block('Data karyawan Anda di ${company?.name ?? 'perusahaan'} dinonaktifkan. Hubungi admin perusahaan.');
      return false;
    }
    if (r.isDemo) return true;
    final local = await FaceStore.has(person!.uid);
    if (!e.faceRegistered) {
      if (_pendingSecurityAnswers != null) {
        _setStage(AppStage.needsFace);
      } else {
        _setStage(AppStage.needsSecuritySetup);
      }
      return false;
    }
    if (!local) {
      try {
        faceVault = await r.getFaceVault(e.companyId, e.id);
      } catch (_) {}
      if (faceVault != null && faceVault!.slots.length == 3) {
        _setStage(AppStage.needsSecurityChallenge);
        return false;
      }
      _block('Data wajah tidak ditemukan di perangkat ini. Minta admin perusahaan mereset wajah Anda, lalu buka ulang aplikasi.');
      return false;
    }
    unawaited(_syncVaultMetadata(e));
    return true;
  }

  /// Menyimpan 3 pertanyaan keamanan sementara sebelum masuk ke perekaman wajah otomatis.
  void setPendingSecurityAnswers(List<SecurityAnswer> answers) {
    _pendingSecurityAnswers = List<SecurityAnswer>.from(answers);
    _setStage(AppStage.needsFace);
  }

  /// Membuka brankas wajah terenkripsi saat pindah perangkat memakai 1 dari 10 pertanyaan keamanan.
  Future<bool> unlockDeviceWithAnswer(String questionId, String answer) async {
    final v = faceVault;
    if (v == null || person == null) return false;
    final unlocked = await FaceVaultCrypto.unlock(v, questionId, answer);
    if (unlocked == null) return false;
    await FaceStore.save(person!.uid, unlocked.template);
    await _resolve();
    return true;
  }

  int _localExploitCount = 0;

  /// Mencatat percobaan gerakan tidak sesuai pada liveness; menandai akun setelah ambang tercapai.
  Future<void> recordLivenessExploit(String reason) async {
    final r = ref;
    final e = employee;
    if (isDemo || repo == null || r == null || e == null || !e.isActive) return;
    final base = e.livenessExploitCount > _localExploitCount ? e.livenessExploitCount : _localExploitCount;
    final next = base + 1;
    _localExploitCount = next;
    final flagged = e.livenessFlagged || next >= kLivenessFlagThreshold;
    try {
      await repo!.recordLivenessExploit(r, nextCount: next, flagged: flagged, reason: reason);
    } catch (ex) {
      debugPrint('recordLivenessExploit: $ex');
    }
  }

  /// Mengambil brankas wajah milik sendiri (untuk pembaruan wajah mandiri di Profil).
  Future<FaceVault?> loadMyVault() async {
    if (isDemo || employee == null || repo == null) return null;
    final v = await repo!.getFaceVault(cid, employee!.id);
    faceVault = v;
    return v;
  }

  /// Memperbarui data wajah mandiri setelah pengguna lulus tantangan pertanyaan keamanan.
  Future<void> updateFaceWithUnlocked(UnlockedVault unlocked, String newTemplate) async {
    final e = employee;
    final p = person;
    final v = faceVault;
    if (e == null || p == null || v == null || repo == null) return;
    final updated = await FaceVaultCrypto.reencryptTemplate(
      _withEmployeeMeta(v, e),
      unlocked,
      newTemplate,
    );
    await FaceStore.save(p.uid, newTemplate);
    final emailKey = p.email.trim().isEmpty ? null : await FaceVaultCrypto.lookupDocId('email', p.email);
    final noKey = e.employeeNo.trim().isEmpty ? null : await FaceVaultCrypto.lookupDocId('no', e.employeeNo);
    await repo!.saveFaceVault(cid, updated, emailLookupId: emailKey, employeeNoLookupId: noKey);
    faceVault = updated;
    notifyListeners();
  }

  FaceVault _withEmployeeMeta(FaceVault v, Employee e) {
    final shift = currentShift ?? todayShift;
    final hint = shift == null
        ? v.lastShift
        : VaultShiftHint(
            date: shift.date,
            open: shift.isOpen,
            projectId: shift.currentVisit?.projectId,
            projectName: shift.currentVisit?.projectName ?? '',
            firstCheckIn: shift.masuk?.time,
          );
    return FaceVault(
      employeeId: e.id,
      uid: person!.uid,
      v: v.v,
      iter: v.iter,
      iv: v.iv,
      ciphertext: v.ciphertext,
      mac: v.mac,
      slots: v.slots,
      secretHash: v.secretHash,
      name: e.name,
      employeeNo: e.employeeNo,
      position: e.position,
      policy: e.policy.name,
      projectIds: e.projectIds,
      scheduleStart: e.scheduleStart,
      scheduleEnd: e.scheduleEnd,
      workDays: e.workDays,
      lastShift: hint,
    );
  }

  Future<void> _syncVaultMetadata(Employee e) async {
    if (isDemo || repo == null || person == null) return;
    try {
      final v = faceVault ?? await repo!.getFaceVault(e.companyId, e.id);
      if (v == null) return;
      final refreshed = _withEmployeeMeta(v, e);
      faceVault = refreshed;
      final emailKey = person!.email.trim().isEmpty ? null : await FaceVaultCrypto.lookupDocId('email', person!.email);
      final noKey = e.employeeNo.trim().isEmpty ? null : await FaceVaultCrypto.lookupDocId('no', e.employeeNo);
      await repo!.saveFaceVault(e.companyId, refreshed, emailLookupId: emailKey, employeeNoLookupId: noKey);
    } catch (_) {}
  }

  /// Mencari brankas terenkripsi milik rekan satu perusahaan lewat email atau nomor karyawan.
  Future<FaceVault?> findColleagueVault(String identifier) async {
    if (isDemo || repo == null || cid.isEmpty) return null;
    final v = await repo!.lookupColleagueVault(cid, identifier);
    if (v == null) return null;
    if (v.employeeId == employee?.id || v.uid == person?.uid) {
      throw AuthFailure('Ini akun Anda sendiri. Gunakan tombol presensi di Beranda.');
    }
    return v;
  }

  /// Menentukan aksi berikutnya (Masuk / Pindah / Pulang) untuk presensi rekan.
  AttendanceAction? nextActionForColleague(FaceVault colleague, [double? lat, double? lng]) {
    final policy = colleague.policy == 'flexible'
        ? AttendancePolicy.flexible
        : (colleague.policy == 'none' ? AttendancePolicy.none : AttendancePolicy.onsite);
    if (policy == AttendancePolicy.none) return null;
    final here = projectHereFor(colleague.projectIds, lat, lng);
    if (policy == AttendancePolicy.onsite && here == null) return null;

    final shift = colleague.lastShift;
    final isOpen = shift != null &&
        shift.open &&
        (shift.firstCheckIn == null || DateTime.now().difference(shift.firstCheckIn!).inHours < 20);
    if (!isOpen) {
      return AttendanceAction(AttendanceKind.masuk, here ?? (projectsForIds(colleague.projectIds).isEmpty ? null : projectsForIds(colleague.projectIds).first));
    }
    if (here != null && here.id != shift.projectId) {
      return AttendanceAction(AttendanceKind.pindah, here);
    }
    return AttendanceAction(AttendanceKind.pulang, projectById(shift.projectId) ?? here);
  }

  /// Mencatat presensi atas nama rekan satu perusahaan setelah lulus pertanyaan keamanan + scan wajah.
  Future<AttendanceResult> recordColleagueAttendance({
    required FaceVault colleague,
    required String colleagueSecret,
    required AttendanceKind kind,
    required Project? project,
    required Position pos,
  }) async {
    final now = DateTime.now();
    final fakeEmp = Employee(
      id: colleague.employeeId,
      companyId: cid,
      employeeNo: colleague.employeeNo,
      name: colleague.name,
      phone: '',
      email: '',
      position: colleague.position,
      projectIds: colleague.projectIds,
      policy: colleague.policy == 'flexible' ? AttendancePolicy.flexible : AttendancePolicy.onsite,
      scheduleStart: colleague.scheduleStart,
      scheduleEnd: colleague.scheduleEnd,
      workDays: colleague.workDays,
      status: 'aktif',
      uid: colleague.uid,
      faceRegistered: true,
    );
    final openShiftHint = colleague.lastShift != null && colleague.lastShift!.open ? colleague.lastShift : null;
    final date = kind == AttendanceKind.masuk || openShiftHint == null ? shiftDateFor(now, fakeEmp) : openShiftHint.date;
    final dist = project == null ? null : distanceTo(project, pos.latitude, pos.longitude);
    var late = 0, early = 0, overtime = 0;
    if (kind == AttendanceKind.masuk && fakeEmp.worksOn(Fmt.parseDateKey(date))) {
      late = lateMinutesFor(now, fakeEmp.scheduleStart);
    }
    if (kind == AttendanceKind.pulang) (early, overtime) = earlyAndOvertime(now, date, fakeEmp);

    final ev = AttendanceEvent(
      id: const Uuid().v4().replaceAll('-', ''),
      companyId: cid,
      employeeId: colleague.employeeId,
      uid: colleague.uid,
      date: date,
      kind: kind,
      projectId: project?.id,
      projectName: project?.name ?? '',
      time: now,
      lat: pos.latitude,
      lng: pos.longitude,
      accuracy: pos.accuracy,
      distance: dist,
      inRadius: project != null && dist != null && dist <= project.radius,
      source: 'rekan',
      deviceId: '',
      lateMinutes: late,
      earlyMinutes: early,
      overtimeMinutes: overtime,
      recordedByUid: person!.uid,
      recordedByName: employee?.name ?? person!.name,
      rekanProof: colleagueSecret,
    );

    final nextShift = VaultShiftHint(
      date: date,
      open: kind != AttendanceKind.pulang,
      projectId: kind == AttendanceKind.pulang ? null : project?.id,
      projectName: kind == AttendanceKind.pulang ? '' : (project?.name ?? ''),
      firstCheckIn: kind == AttendanceKind.masuk ? now : (openShiftHint?.firstCheckIn ?? now),
    );
    await repo!.saveColleagueEvent(ev, nextShift: nextShift);
    return AttendanceResult(ev, false, colleagueName: colleague.name);
  }

  Future<void> _unlinked(String companyName) async {
    try {
      person = await repo!.clearEmployment(person!);
      await _cachePerson(person!);
    } catch (_) {}
    notice = 'Akun Anda tidak lagi tertaut ke $companyName. Masukkan kode undangan baru bila perlu.';
    employee = null;
    _setStage(AppStage.needsInvite);
  }

  void _block(String reason) {
    blockedReason = reason;
    _setStage(AppStage.blocked);
  }

  /// Muat ulang setelah masalah (mis. admin mengaktifkan kembali atau mereset wajah).
  Future<void> retry() async {
    _setStage(AppStage.loading);
    try {
      final p = await repo!.currentPerson();
      if (p != null) person = p;
    } catch (_) {}
    await _resolve();
  }

  /// [template] berasal dari [FaceRecognition.buildTemplate]; disimpan lokal dan dienkripsi ke server.
  Future<void> completeFaceEnrollment(String template) async {
    final p = person!;
    final e = employee;
    await FaceStore.save(p.uid, template);
    if (!isDemo && e != null && repo != null) {
      final answers = _pendingSecurityAnswers;
      if (answers != null && answers.length == 3) {
        final vault = await FaceVaultCrypto.create(
          employeeId: e.id,
          uid: p.uid,
          template: template,
          answers: answers,
          name: e.name,
          employeeNo: e.employeeNo,
          position: e.position,
          policy: e.policy.name,
          projectIds: e.projectIds,
          scheduleStart: e.scheduleStart,
          scheduleEnd: e.scheduleEnd,
          workDays: e.workDays,
        );
        final emailKey = p.email.trim().isEmpty ? null : await FaceVaultCrypto.lookupDocId('email', p.email);
        final noKey = e.employeeNo.trim().isEmpty ? null : await FaceVaultCrypto.lookupDocId('no', e.employeeNo);
        await repo!.saveFaceVault(e.companyId, vault, emailLookupId: emailKey, employeeNoLookupId: noKey);
        faceVault = vault;
      }
      _pendingSecurityAnswers = null;
      try {
        await repo!.markFaceRegistered(ref!);
      } catch (_) {}
    }
    employee = employee == null ? null : Employee.fromMap(employee!.id, employee!.companyId, {...employee!.toMap(), 'faceRegistered': true});
    await _resolve();
  }

  Future<void> logout() async {
    _stopStreams();
    await repo?.signOut();
    repo = null;
    person = null;
    employee = null;
    company = null;
    faceVault = null;
    _pendingSecurityAnswers = null;
    _localExploitCount = 0;
    _projects = [];
    _recent = [];
    myRequests = [];
    pending = [];
    approvals = [];
    team = [];
    notice = null;
    blockedReason = null;
    verifyEmail = null;
    _setStage(AppStage.signedOut);
  }

  void _setStage(AppStage s) {
    stage = s;
    notifyListeners();
  }

  // ---------- data langsung

  void _startStreams() {
    final p = person!;
    final r = repo!;
    final ref = p.employment!;
    _stopStreams();
    _empSub = r.watchEmployee(ref).listen((e) async {
      if (e == null || e.uid != p.uid) {
        _stopStreams();
        return _unlinked(ref.companyName);
      }
      final old = employee;
      employee = e;
      if (e.livenessExploitCount == 0 && !e.livenessFlagged && (old?.livenessExploitCount ?? 0) > 0) {
        _localExploitCount = 0;
      } else if (e.livenessExploitCount > _localExploitCount) {
        _localExploitCount = e.livenessExploitCount;
      }
      if (!r.isDemo) _cacheEmployee(e);
      // Admin menonaktifkan atau mereset wajah saat aplikasi terbuka.
      if (!e.isActive || (old?.faceRegistered == true && !e.faceRegistered)) {
        _stopStreams();
        return _resolve();
      }
      notifyListeners();
    }, onError: (e) => debugPrint('employee stream: $e'));
    _projSub = r.watchProjects(ref.companyId).listen((list) {
      _projects = list;
      if (!r.isDemo) _cacheProjects(ref.companyId, list);
      notifyListeners();
    }, onError: (e) => debugPrint('projects stream: $e'));
    _subscribeRecent();
    _reqSub = r.watchMyRequests(ref.companyId, p.uid).listen((list) {
      myRequests = list;
      notifyListeners();
    }, onError: (e) => debugPrint('requests stream: $e'));
    _apprSub = r.watchApprovals(ref.companyId, ref.employeeId).listen((list) {
      approvals = list;
      notifyListeners();
    }, onError: (e) => debugPrint('approvals stream: $e'));
    _teamSub = r.watchTeam(ref.companyId, ref.employeeId).listen((list) {
      team = list;
      notifyListeners();
    }, onError: (e) => debugPrint('team stream: $e'));
    _startLocation();
    _startConnectivity();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      final k = Fmt.dateKey(DateTime.now());
      if (k != _todayKey) {
        _todayKey = k;
        _subscribeRecent();
      }
      notifyListeners();
    });
  }

  /// Kejadian kemarin dan hari ini (cukup untuk shift malam yang melewati tengah malam).
  List<String> get recentDates => [Fmt.dateKey(DateTime.now().subtract(const Duration(days: 1))), _todayKey];

  void _subscribeRecent() {
    _recentSub?.cancel();
    _recentSub = repo!.watchMyDates(cid, person!.uid, recentDates).listen((list) {
      _recent = list;
      notifyListeners();
    }, onError: (e) => debugPrint('recent stream: $e'));
  }

  void _stopStreams() {
    for (final s in [_empSub, _projSub, _recentSub, _reqSub, _apprSub, _teamSub, _posSub, _connSub]) {
      s?.cancel();
    }
    _empSub = _projSub = _recentSub = _reqSub = _apprSub = _teamSub = _posSub = _connSub = null;
    _clock?.cancel();
    _clock = null;
  }

  @override
  void dispose() {
    _stopStreams();
    super.dispose();
  }

  // ---------- lokasi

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
    final last = _lastUpdateCheck;
    if (last == null || DateTime.now().difference(last) > const Duration(hours: 6)) {
      unawaited(checkForUpdate());
    }
  }

  Future<void> _initUpdateCheck() async {
    appVersion = await UpdateService.currentVersion();
    _dismissedUpdateVersion = await UpdateService.dismissedVersion();
    notifyListeners();
    await checkForUpdate();
  }

  Future<UpdateCheckResult> checkForUpdate({bool manual = false}) async {
    if (checkingUpdate) return UpdateCheckResult(update: availableUpdate);
    checkingUpdate = true;
    if (manual) notifyListeners();
    try {
      if (appVersion.isEmpty) appVersion = await UpdateService.currentVersion();
      final res = await UpdateService.checkForUpdate(
        installedVersion: appVersion,
        readRemoteConfig: firebaseReady ? FirebaseRepository.readAppConfig : null,
      );
      _lastUpdateCheck = DateTime.now();
      if (!res.failed) availableUpdate = res.update;
      return res;
    } finally {
      checkingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> dismissUpdatePopup() async {
    final v = availableUpdate?.latestVersion;
    if (v == null) return;
    _dismissedUpdateVersion = v;
    notifyListeners();
    await UpdateService.dismissVersion(v);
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

  // ---------- koneksi & presensi offline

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

  /// Mencatat presensi (masuk / pindah / pulang) setelah wajah terverifikasi.
  Future<AttendanceResult> recordAttendance(AttendanceKind kind, Project? project, Position pos) async {
    final e = employee!;
    final now = DateTime.now();
    final shift = currentShift;
    final date = kind == AttendanceKind.masuk || shift == null ? shiftDateFor(now, e) : shift.date;
    final dist = project == null ? null : distanceTo(project, pos.latitude, pos.longitude);
    var late = 0, early = 0, overtime = 0;
    if (kind == AttendanceKind.masuk && e.worksOn(Fmt.parseDateKey(date))) late = lateMinutesFor(now, e.scheduleStart);
    if (kind == AttendanceKind.pulang) (early, overtime) = earlyAndOvertime(now, date, e);
    final ev = AttendanceEvent(
      id: const Uuid().v4().replaceAll('-', ''),
      companyId: cid,
      employeeId: e.id,
      uid: person!.uid,
      date: date,
      kind: kind,
      projectId: project?.id,
      projectName: project?.name ?? '',
      time: now,
      lat: pos.latitude,
      lng: pos.longitude,
      accuracy: pos.accuracy,
      distance: dist,
      inRadius: project != null && dist != null && dist <= project.radius,
      deviceId: '',
      lateMinutes: late,
      earlyMinutes: early,
      overtimeMinutes: overtime,
    );
    final threshold = company?.overtimeThreshold ?? 30;
    final offer = overtime > threshold ? overtime : 0;
    if (isDemo || online) {
      try {
        await repo!.saveEvent(ev).timeout(const Duration(seconds: 12));
        if (!isDemo) {
          final hint = VaultShiftHint(
            date: date,
            open: kind != AttendanceKind.pulang,
            projectId: kind == AttendanceKind.pulang ? null : project?.id,
            projectName: kind == AttendanceKind.pulang ? '' : (project?.name ?? ''),
            firstCheckIn: kind == AttendanceKind.masuk ? now : (shift?.masuk?.time ?? now),
          );
          unawaited(repo!.updateVaultShiftHint(cid, e.id, hint));
        }
        return AttendanceResult(ev, false, overtimeToOffer: offer);
      } catch (_) {
        if (isDemo) rethrow;
      }
    }
    final rec = ev.withSource('offline');
    pending = [...pending, rec];
    await _savePending(person!.uid);
    notifyListeners();
    return AttendanceResult(rec, true, overtimeToOffer: offer);
  }

  /// Mengirim catatan presensi offline ke server. Mengembalikan jumlah yang berhasil.
  Future<int> syncOffline() async {
    final p = person;
    if (p == null || syncing || pending.isEmpty || isDemo) return 0;
    syncing = true;
    notifyListeners();
    var done = 0;
    for (final ev in List<AttendanceEvent>.from(pending)) {
      try {
        await repo!.saveEvent(ev).timeout(const Duration(seconds: 15));
        pending = pending.where((x) => x.id != ev.id).toList();
        await _savePending(p.uid);
        done++;
      } catch (_) {
        break;
      }
    }
    syncing = false;
    notifyListeners();
    return done;
  }

  // ---------- pengajuan

  /// Draf pengajuan dengan data karyawan dan atasan saat ini.
  LeaveRequest draft({
    required RequestType type,
    String? category,
    Project? project,
    DateTime? startDate,
    DateTime? endDate,
    required String reason,
    String? photoName,
  }) {
    final e = employee!;
    final p = project ?? focusProject;
    return LeaveRequest(
      id: '',
      type: type,
      category: category,
      employeeId: e.id,
      uid: person!.uid,
      employeeName: e.name,
      employeeNo: e.employeeNo,
      position: e.position,
      approverId: e.supervisorId,
      approverName: e.supervisorName,
      projectId: p?.id,
      projectName: p?.name ?? '',
      startDate: startDate,
      endDate: endDate,
      reason: reason,
      photoName: photoName,
      status: RequestStatus.menunggu,
      createdAt: DateTime.now(),
    );
  }

  Future<LeaveRequest> submitRequest(LeaveRequest draft, {Uint8List? photo}) async {
    if (!isDemo && photo != null && !online) throw AuthFailure('Butuh koneksi internet untuk mengirim foto pendukung.');
    return repo!.submitRequest(cid, draft, photo: photo);
  }

  /// Absen darurat: di luar radius, ditinjau atasan. Jam pengajuan dipakai sebagai jam presensi bila disetujui.
  Future<LeaveRequest> submitEmergency(AttendanceKind kind, String reason, Position pos) async {
    final e = employee!;
    final now = DateTime.now();
    final shift = currentShift;
    final date = kind == AttendanceKind.masuk || shift == null ? shiftDateFor(now, e) : shift.date;
    final p = kind == AttendanceKind.masuk ? nearestProject(pos.latitude, pos.longitude) : (projectById(shift?.currentVisit?.projectId) ?? nearestProject(pos.latitude, pos.longitude));
    var late = 0, early = 0, overtime = 0;
    if (kind == AttendanceKind.masuk && e.worksOn(Fmt.parseDateKey(date))) late = lateMinutesFor(now, e.scheduleStart);
    if (kind == AttendanceKind.pulang) (early, overtime) = earlyAndOvertime(now, date, e);
    final base = draft(type: RequestType.darurat, project: p, reason: reason);
    final m = {
      ...base.toMap(),
      'attendanceKind': kind.name,
      'eventTime': now,
      'eventDate': date,
      'lat': pos.latitude,
      'lng': pos.longitude,
      'accuracy': pos.accuracy,
      'distance': p == null ? null : distanceTo(p, pos.latitude, pos.longitude),
      'radius': p?.radius,
      'projectLat': p?.lat,
      'projectLng': p?.lng,
      'lateMinutes': late,
      'earlyMinutes': early,
      'overtimeMinutes': overtime,
    };
    return submitRequest(LeaveRequest.fromMap('', m));
  }

  /// Pengajuan lembur setelah absen pulang.
  Future<LeaveRequest> submitOvertime(AttendanceEvent pulang, String reason) {
    final e = employee!;
    final base = draft(type: RequestType.lembur, project: projectById(pulang.projectId), reason: reason);
    return submitRequest(LeaveRequest.fromMap('', {
      ...base.toMap(),
      'date': pulang.date,
      'overtimeMinutes': pulang.overtimeMinutes,
      'scheduleEnd': e.scheduleEnd,
      'checkoutTime': pulang.time,
    }));
  }

  Future<void> cancelRequest(LeaveRequest r) => repo!.cancelRequest(cid, r);

  Future<void> reviewRequest(LeaveRequest r, bool approve, {String? note}) =>
      repo!.reviewRequest(cid, r, approve, person!, note: note);

  // ---------- cache lokal

  static const _pendingPrefix = 'offline_events_';

  Future<List<AttendanceEvent>> _loadPending(String uid) async {
    final raw = (await SharedPreferences.getInstance()).getString('$_pendingPrefix$uid');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => AttendanceEvent.fromJson(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePending(String uid) async {
    await (await SharedPreferences.getInstance()).setString('$_pendingPrefix$uid', jsonEncode(pending.map((e) => e.toJson()).toList()));
  }

  Future<void> _cachePerson(Person p) async =>
      (await SharedPreferences.getInstance()).setString('cache_person_${p.uid}', jsonEncode(p.toMap()));

  Future<Person?> _cachedPerson(String uid) async {
    final raw = (await SharedPreferences.getInstance()).getString('cache_person_$uid');
    return raw == null ? null : Person.fromMap(uid, Map<String, dynamic>.from(jsonDecode(raw) as Map));
  }

  Future<void> _cacheEmployee(Employee e) async => (await SharedPreferences.getInstance())
      .setString('cache_employee_${person?.uid}', jsonEncode({...e.toMap(), 'id': e.id, 'companyId': e.companyId}));

  Future<Employee?> _cachedEmployee(String uid) async {
    final raw = (await SharedPreferences.getInstance()).getString('cache_employee_$uid');
    if (raw == null) return null;
    final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    return Employee.fromMap(m['id'] as String, m['companyId'] as String, m);
  }

  Future<void> _cacheCompany(Company c) async => (await SharedPreferences.getInstance())
      .setString('cache_company_${c.id}', jsonEncode({'name': c.name, 'address': c.address, 'overtimeThreshold': c.overtimeThreshold}));

  Future<Company?> _cachedCompany(String id) async {
    final raw = (await SharedPreferences.getInstance()).getString('cache_company_$id');
    return raw == null ? null : Company.fromMap(id, Map<String, dynamic>.from(jsonDecode(raw) as Map));
  }

  Future<void> _cacheProjects(String cid, List<Project> list) async => (await SharedPreferences.getInstance())
      .setString('cache_projects_$cid', jsonEncode(list.map((p) => {...p.toMap(), 'id': p.id}).toList()));

  Future<List<Project>> _cachedProjects(String cid) async {
    final raw = (await SharedPreferences.getInstance()).getString('cache_projects_$cid');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((m) => Project.fromMap((m as Map)['id'] as String, Map<String, dynamic>.from(m))).toList();
    } catch (_) {
      return [];
    }
  }
}
