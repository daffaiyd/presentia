import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/crew.dart';
import '../models/models.dart';
import '../services/face_vault.dart';
import 'repository.dart';

/// Normalisasi kode undangan: huruf besar, tanpa spasi/tanda hubung.
String normalizeCode(String raw) => raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

String authMessage(FirebaseAuthException e) => switch (e.code) {
      'wrong-password' || 'invalid-credential' || 'invalid-login-credentials' || 'user-not-found' => 'Email atau password salah.',
      'email-already-in-use' => 'Email sudah terdaftar. Silakan masuk.',
      'invalid-email' => 'Format email tidak valid.',
      'weak-password' => 'Password minimal 8 karakter.',
      'user-disabled' => 'Akun dinonaktifkan.',
      'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.',
      'network-request-failed' => 'Tidak ada koneksi internet.',
      'operation-not-allowed' => 'Metode masuk ini belum diaktifkan. Hubungi admin aplikasi.',
      'web-context-canceled' || 'canceled' => 'Masuk dengan Google dibatalkan.',
      _ => 'Gagal masuk. Coba lagi.',
    };

/// Versi skema klien mobile yang dicek di `firestore.rules` untuk memblokir tulisan dari APK lama.
const int kClientAppVersion = 2;

class FirebaseRepository implements Repository {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Membaca dokumen publik `config/app` (bila ada) untuk pengecekan `minVersion`.
  static Future<Map<String, dynamic>?> readAppConfig() async {
    final s = await FirebaseFirestore.instance
        .doc('config/app')
        .get(const GetOptions(source: Source.serverAndCache))
        .timeout(const Duration(seconds: 8));
    return s.exists ? s.data() : null;
  }

  @override
  bool get isDemo => false;

  dynamic _fs(dynamic v) => encodeDates(v, (d) => Timestamp.fromDate(d));
  String _c(String cid) => 'companies/$cid';

  // ------------------------------------------------------------------ akun

  Future<Person> _ensurePerson(User u, {String? name}) async {
    final ref = _db.collection('users').doc(u.uid);
    final snap = await ref.get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
    if (snap.exists) return Person.fromMap(u.uid, snap.data()!);
    final data = {
      'name': name ?? u.displayName ?? (u.email ?? '').split('@').first,
      'email': u.email ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'employment': null,
    };
    await ref.set(data);
    return Person.fromMap(u.uid, data);
  }

  /// Akun email/password yang belum membuka tautan verifikasi. Akun Google selalu terverifikasi.
  static bool _needsVerification(User u) => !u.emailVerified && u.providerData.any((p) => p.providerId == 'password');

  @override
  Future<Person?> currentPerson() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    if (_needsVerification(u)) throw EmailNotVerified(u.email ?? '');
    return _ensurePerson(u);
  }

  /// Masuk atau mendaftar. Akun email yang belum terverifikasi dikirimi email verifikasi lalu
  /// dihentikan dengan [EmailNotVerified]; dokumen akunnya baru dibuat setelah terverifikasi.
  Future<Person> _wrap(Future<UserCredential> Function() fn, {String? name}) async {
    try {
      final cred = await fn();
      final u = cred.user!;
      if (name != null) await u.updateDisplayName(name);
      if (_needsVerification(u)) {
        try {
          await _sendVerification(u);
        } catch (_) {
          // Mis. terlalu sering dikirim; layar verifikasi menyediakan tombol kirim ulang.
        }
        throw EmailNotVerified(u.email ?? '');
      }
      return await _ensurePerson(u, name: name);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(authMessage(e));
    } on TimeoutException {
      throw AuthFailure('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.');
    } on FirebaseException {
      throw AuthFailure('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.');
    }
  }

  @override
  Future<Person> signInEmail(String email, String password) =>
      _wrap(() => _auth.signInWithEmailAndPassword(email: email, password: password));

  @override
  Future<Person> registerEmail(String name, String email, String password) =>
      _wrap(() => _auth.createUserWithEmailAndPassword(email: email, password: password), name: name);

  @override
  Future<Person> signInGoogle() => _wrap(() => _auth.signInWithProvider(GoogleAuthProvider()));

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.setLanguageCode('id');
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(authMessage(e));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  Future<void> _sendVerification(User u) async {
    await _auth.setLanguageCode('id');
    await u.sendEmailVerification();
  }

  @override
  Future<void> sendEmailVerification() async {
    final u = _auth.currentUser;
    if (u == null) return;
    try {
      await _sendVerification(u);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(authMessage(e));
    }
  }

  @override
  Future<bool> checkEmailVerified() async {
    final u = _auth.currentUser;
    if (u == null) return false;
    try {
      await u.reload();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(authMessage(e));
    }
    final fresh = _auth.currentUser;
    if (fresh == null || !fresh.emailVerified) return false;
    // Token baru membawa email_verified = true, yang diperiksa aturan Firestore.
    await fresh.getIdToken(true);
    return true;
  }

  // ------------------------------------------------------------------ kepegawaian

  @override
  Future<InvitePreview> checkInvite(String raw) async {
    final code = normalizeCode(raw);
    if (code.length != 8) throw AuthFailure('Kode undangan terdiri dari 8 huruf/angka.');
    DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await _db.collection('invites').doc(code).get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw AuthFailure('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.');
    }
    final m = snap.data();
    if (m == null || m['type'] != 'employee') throw AuthFailure('Kode undangan tidak ditemukan. Periksa kembali kodenya.');
    if (m['usedBy'] != null) throw AuthFailure('Kode ini sudah dipakai. Minta kode baru ke admin perusahaan.');
    final exp = toDate(m['expiresAt']);
    if (exp == null || exp.isBefore(DateTime.now())) throw AuthFailure('Kode ini sudah kedaluwarsa. Minta kode baru ke admin perusahaan.');
    return InvitePreview(
      code: code,
      companyId: m['companyId'].toString(),
      companyName: (m['companyName'] ?? '').toString(),
      employeeId: m['employeeId'].toString(),
      employeeName: (m['employeeName'] ?? '').toString(),
      position: '',
    );
  }

  @override
  Future<Person> redeemInvite(Person me, InvitePreview inv) async {
    if (me.employment != null) throw AuthFailure('Akun Anda masih tertaut ke ${me.employment!.companyName}.');
    final empRef = _db.doc('${_c(inv.companyId)}/employees/${inv.employeeId}');
    final batch = _db.batch()
      ..update(_db.collection('invites').doc(inv.code), {'usedBy': me.uid, 'usedAt': FieldValue.serverTimestamp()})
      ..update(empRef, {
        'uid': me.uid,
        'linkedEmail': me.email,
        'linkedAt': FieldValue.serverTimestamp(),
        'linkedVia': inv.code,
        'appVersion': kClientAppVersion,
      });
    final ref = EmploymentRef(companyId: inv.companyId, employeeId: inv.employeeId, companyName: inv.companyName);
    batch.update(_db.collection('users').doc(me.uid), {'employment': ref.toMap()});
    try {
      await batch.commit().timeout(const Duration(seconds: 20));
    } on FirebaseException catch (e) {
      throw AuthFailure(e.code == 'permission-denied'
          ? 'Kode tidak bisa dipakai. Mungkin sudah dipakai, kedaluwarsa, atau data karyawan dinonaktifkan.'
          : 'Gagal menautkan akun. Periksa koneksi lalu coba lagi.');
    } on TimeoutException {
      throw AuthFailure('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.');
    }
    // Riwayat kepegawaian (tidak menghalangi bila gagal).
    try {
      final emp = (await empRef.get()).data() ?? {};
      await _db.doc('users/${me.uid}/employments/${inv.companyId}_${inv.employeeId}').set({
        'companyId': inv.companyId,
        'companyName': inv.companyName,
        'employeeId': inv.employeeId,
        'employeeNo': emp['employeeNo'] ?? '',
        'position': emp['position'] ?? '',
        'linkedAt': FieldValue.serverTimestamp(),
        'endedAt': null,
      });
    } catch (_) {}
    return me.copyWith(employment: ref);
  }

  @override
  Future<Person> clearEmployment(Person me) async {
    final ref = me.employment;
    await _db.collection('users').doc(me.uid).update({'employment': null});
    if (ref != null) {
      try {
        await _db.doc('users/${me.uid}/employments/${ref.companyId}_${ref.employeeId}').update({'endedAt': FieldValue.serverTimestamp()});
      } catch (_) {}
    }
    return me.copyWith(clearEmployment: true);
  }

  DocumentReference<Map<String, dynamic>> _emp(EmploymentRef r) => _db.doc('${_c(r.companyId)}/employees/${r.employeeId}');

  @override
  Stream<Employee?> watchEmployee(EmploymentRef r) =>
      _emp(r).snapshots().map((s) => s.exists ? Employee.fromMap(s.id, r.companyId, s.data()!) : null);

  @override
  Future<Employee?> getEmployee(EmploymentRef r) async {
    final s = await _emp(r).get().timeout(const Duration(seconds: 12));
    return s.exists ? Employee.fromMap(s.id, r.companyId, s.data()!) : null;
  }

  @override
  Future<Company?> getCompany(String cid) async {
    final s = await _db.doc(_c(cid)).get().timeout(const Duration(seconds: 12));
    return s.exists ? Company.fromMap(s.id, s.data()!) : null;
  }

  @override
  Stream<List<Project>> watchProjects(String cid) =>
      _db.collection('${_c(cid)}/projects').snapshots().map((q) => q.docs.map((d) => Project.fromMap(d.id, d.data())).toList());

  @override
  Future<void> markFaceRegistered(EmploymentRef r) => _emp(r).update({
        'faceRegistered': true,
        'faceRegisteredAt': FieldValue.serverTimestamp(),
        'appVersion': kClientAppVersion,
      }).timeout(const Duration(seconds: 10), onTimeout: () {});

  @override
  Future<void> recordLivenessExploit(EmploymentRef r, {required int nextCount, required bool flagged, required String reason}) {
    final now = FieldValue.serverTimestamp();
    final data = <String, dynamic>{
      'livenessExploitCount': nextCount,
      'livenessLastExploitAt': now,
      'livenessLastExploitReason': reason.length > 160 ? reason.substring(0, 160) : reason,
      'appVersion': kClientAppVersion,
    };
    if (flagged) {
      data['livenessFlagged'] = true;
      data['livenessFlaggedAt'] = now;
    }
    return _emp(r).update(data).timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  @override
  Future<FaceVault?> getFaceVault(String cid, String eid) async {
    final s = await _db.doc('${_c(cid)}/faceVaults/$eid').get().timeout(const Duration(seconds: 12));
    return s.exists ? FaceVault.fromMap(s.id, s.data()!) : null;
  }

  @override
  Future<void> saveFaceVault(String cid, FaceVault vault, {String? emailLookupId, String? employeeNoLookupId}) async {
    final now = FieldValue.serverTimestamp();
    final batch = _db.batch();
    batch.set(_db.doc('${_c(cid)}/faceVaults/${vault.employeeId}'), {...vault.toMap(), 'updatedAt': now});
    final lookupData = {
      'employeeId': vault.employeeId,
      'uid': vault.uid,
      'name': vault.name,
      'employeeNo': vault.employeeNo,
      'position': vault.position,
      'updatedAt': now,
    };
    if (emailLookupId != null && emailLookupId.isNotEmpty) {
      batch.set(_db.doc('${_c(cid)}/colleagueLookup/$emailLookupId'), lookupData);
    }
    if (employeeNoLookupId != null && employeeNoLookupId.isNotEmpty) {
      batch.set(_db.doc('${_c(cid)}/colleagueLookup/$employeeNoLookupId'), lookupData);
    }
    await batch.commit().timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> updateVaultShiftHint(String cid, String eid, VaultShiftHint? hint) async {
    final ref = _db.doc('${_c(cid)}/faceVaults/$eid');
    try {
      await ref.update({'lastShift': hint?.toMap(), 'updatedAt': FieldValue.serverTimestamp()}).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  @override
  Future<FaceVault?> lookupColleagueVault(String cid, String identifier) async {
    final clean = identifier.trim();
    if (clean.isEmpty) return null;
    final keys = [
      await FaceVaultCrypto.lookupDocId('email', clean),
      await FaceVaultCrypto.lookupDocId('no', clean),
    ];
    String? eid;
    for (final k in keys) {
      final s = await _db.doc('${_c(cid)}/colleagueLookup/$k').get().timeout(const Duration(seconds: 12));
      if (s.exists) {
        eid = (s.data()?['employeeId'] ?? '').toString();
        if (eid.isNotEmpty) break;
      }
    }
    if (eid == null || eid.isEmpty) return null;
    return getFaceVault(cid, eid);
  }

  @override
  Future<void> saveColleagueEvent(AttendanceEvent e, {VaultShiftHint? nextShift}) async {
    final now = FieldValue.serverTimestamp();
    final evRef = _db.doc('${_c(e.companyId)}/attendance/${e.id}');
    final evData = Map<String, dynamic>.from(_fs(e.toMap()) as Map)
      ..['serverTime'] = now
      ..['appVersion'] = kClientAppVersion;
    final batch = _db.batch()..set(evRef, evData);
    if (nextShift != null) {
      batch.update(_db.doc('${_c(e.companyId)}/faceVaults/${e.employeeId}'), {
        'lastShift': nextShift.toMap(),
        'updatedAt': now,
      });
    }
    await batch.commit().timeout(const Duration(seconds: 15));
  }

  @override
  Stream<List<EmploymentHistory>> watchEmploymentHistory(String uid) => _db
      .collection('users/$uid/employments')
      .snapshots()
      .map((q) => q.docs.map((d) => EmploymentHistory.fromMap(d.data())).toList()
        ..sort((a, b) => (b.linkedAt ?? DateTime(0)).compareTo(a.linkedAt ?? DateTime(0))));

  // ------------------------------------------------------------------ presensi

  List<AttendanceEvent> _events(String cid, QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => AttendanceEvent.fromMap(d.id, d.data(), companyId: cid)).toList()..sort((a, b) => a.time.compareTo(b.time));

  @override
  Stream<List<AttendanceEvent>> watchMyMonth(String cid, String uid, String month) => _db
      .collection('${_c(cid)}/attendance')
      .where('uid', isEqualTo: uid)
      .where('month', isEqualTo: month)
      .snapshots()
      .map((q) => _events(cid, q));

  @override
  Stream<List<AttendanceEvent>> watchMyDates(String cid, String uid, List<String> dates) => _db
      .collection('${_c(cid)}/attendance')
      .where('uid', isEqualTo: uid)
      .where('date', whereIn: dates)
      .snapshots()
      .map((q) => _events(cid, q));

  @override
  Future<void> saveEvent(AttendanceEvent e) async {
    final ref = _db.doc('${_c(e.companyId)}/attendance/${e.id}');
    final data = Map<String, dynamic>.from(_fs(e.toMap()) as Map)
      ..['serverTime'] = FieldValue.serverTimestamp()
      ..['appVersion'] = kClientAppVersion;
    try {
      await ref.set(data).timeout(const Duration(seconds: 12));
    } on FirebaseException catch (ex) {
      // Kirim ulang kejadian yang sebenarnya sudah tersimpan ditolak aturan (tidak boleh diubah) -> anggap berhasil.
      if (ex.code == 'permission-denied') {
        final s = await ref.get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 12));
        if (s.exists) return;
      }
      rethrow;
    }
  }

  // ------------------------------------------------------------------ pengajuan

  List<LeaveRequest> _reqs(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => LeaveRequest.fromMap(d.id, d.data())).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<List<LeaveRequest>> watchMyRequests(String cid, String uid) =>
      _db.collection('${_c(cid)}/requests').where('uid', isEqualTo: uid).snapshots().map(_reqs);

  @override
  Stream<LeaveRequest?> watchRequest(String cid, String id) =>
      _db.doc('${_c(cid)}/requests/$id').snapshots().map((s) => s.exists ? LeaveRequest.fromMap(s.id, s.data()!) : null);

  @override
  Future<LeaveRequest> submitRequest(String cid, LeaveRequest draft, {Uint8List? photo}) async {
    final ref = _db.collection('${_c(cid)}/requests').doc();
    final r = LeaveRequest.fromMap(ref.id, draft.toMap());
    final data = Map<String, dynamic>.from(_fs(r.toMap()) as Map)
      ..['createdAt'] = FieldValue.serverTimestamp()
      ..['hasPhoto'] = photo != null
      ..['appVersion'] = kClientAppVersion;
    final batch = _db.batch()..set(ref, data);
    if (photo != null) {
      batch.set(_db.doc('${_c(cid)}/requestPhotos/${ref.id}'), {'uid': r.uid, 'name': r.photoName ?? 'foto.jpg', 'data': base64Encode(photo)});
    }
    // Bila koneksi lambat, Firestore tetap menyimpan di antrean lokal dan menyinkronkan otomatis.
    await batch.commit().timeout(const Duration(seconds: 10), onTimeout: () {});
    return r;
  }

  @override
  Future<void> cancelRequest(String cid, LeaveRequest r) => _db
      .doc('${_c(cid)}/requests/${r.id}')
      .update({'status': 'dibatalkan', 'reviewedAt': FieldValue.serverTimestamp()}).timeout(const Duration(seconds: 12));

  @override
  Future<Uint8List?> loadPhoto(String cid, String id) async {
    final s = await _db.doc('${_c(cid)}/requestPhotos/$id').get().timeout(const Duration(seconds: 20));
    final data = s.data()?['data'];
    return data is String ? base64Decode(data) : null;
  }

  // ------------------------------------------------------------------ atasan

  @override
  Stream<List<LeaveRequest>> watchApprovals(String cid, String eid) =>
      _db.collection('${_c(cid)}/requests').where('approverId', isEqualTo: eid).snapshots().map(_reqs);

  @override
  Stream<List<Employee>> watchTeam(String cid, String eid) => _db
      .collection('${_c(cid)}/employees')
      .where('supervisorId', isEqualTo: eid)
      .snapshots()
      .map((q) => q.docs.map((d) => Employee.fromMap(d.id, cid, d.data())).where((e) => e.isActive).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  @override
  Stream<List<AttendanceEvent>> watchEmployeeDates(String cid, String employeeId, List<String> dates) => _db
      .collection('${_c(cid)}/attendance')
      .where('employeeId', isEqualTo: employeeId)
      .where('date', whereIn: dates)
      .snapshots()
      .map((q) => _events(cid, q));

  @override
  Future<void> reviewRequest(String cid, LeaveRequest r, bool approve, Person reviewer, {String? note}) async {
    final batch = _db.batch()
      ..update(_db.doc('${_c(cid)}/requests/${r.id}'), {
        'status': approve ? 'disetujui' : 'ditolak',
        'reviewedBy': reviewer.uid,
        'reviewedByName': reviewer.name,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewNote': (note == null || note.isEmpty) ? null : note,
      });
    if (approve && r.type == RequestType.darurat) {
      batch.set(_db.doc('${_c(cid)}/attendance/${r.id}'), _fs(emergencyEvent(cid, r).toMap())..['serverTime'] = FieldValue.serverTimestamp());
    }
    await batch.commit().timeout(const Duration(seconds: 12));
  }

  // ------------------------------------------------------------------ kru mandor

  /// Tulisan ke catatan kru langsung tampil dari cache lokal; tidak ditunggu sampai server
  /// menerimanya agar tetap bisa dipakai di lokasi tanpa sinyal (Firestore mengirim saat online).
  void _fireAndForget(Future<void> f) => f.catchError((Object e) => debugPrint('crew write: $e'));

  @override
  Stream<List<CrewWorker>> watchCrew(String uid) => _db
      .collection('users/$uid/crew')
      .snapshots()
      .map((q) => q.docs.map((d) => CrewWorker.fromMap(d.id, d.data())).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  @override
  Future<void> saveCrewWorker(String uid, CrewWorker w) async {
    _fireAndForget(_db.doc('users/$uid/crew/${w.id}').set({
      ...w.toMap(),
      if (w.createdAt == null) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)));
  }

  @override
  Stream<CrewDay?> watchCrewDay(String uid, String date) =>
      _db.doc('users/$uid/crewDays/$date').snapshots().map((s) => s.exists ? CrewDay.fromMap(s.id, s.data()!) : null);

  @override
  Stream<List<CrewDay>> watchCrewDays(String uid, String from, String to) => _db
      .collection('users/$uid/crewDays')
      .where('date', isGreaterThanOrEqualTo: from)
      .where('date', isLessThanOrEqualTo: to)
      .snapshots()
      .map((q) => q.docs.map((d) => CrewDay.fromMap(d.id, d.data())).toList());

  @override
  Future<void> saveCrewDay(String uid, CrewDay d) async {
    _fireAndForget(_db.doc('users/$uid/crewDays/${d.date}').set({...d.toMap(), 'updatedAt': FieldValue.serverTimestamp()}));
  }
}

/// Kejadian presensi dari absen darurat yang disetujui (ID = ID pengajuan).
AttendanceEvent emergencyEvent(String cid, LeaveRequest r) {
  final date = r.eventDate ?? '${r.createdAt.year}-${r.createdAt.month.toString().padLeft(2, '0')}-${r.createdAt.day.toString().padLeft(2, '0')}';
  return AttendanceEvent(
    id: r.id,
    companyId: cid,
    employeeId: r.employeeId,
    uid: r.uid,
    date: date,
    kind: r.attendanceKind ?? AttendanceKind.masuk,
    projectId: r.projectId,
    projectName: r.projectName,
    time: r.eventTime ?? r.createdAt,
    lat: r.lat ?? 0,
    lng: r.lng ?? 0,
    accuracy: r.accuracy ?? 0,
    distance: r.distance,
    inRadius: false,
    source: 'darurat',
    requestId: r.id,
    lateMinutes: r.lateMinutes,
    earlyMinutes: r.earlyMinutes,
    overtimeMinutes: r.overtimeMinutes,
  );
}
