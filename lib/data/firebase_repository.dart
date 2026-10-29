import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/models.dart';
import 'repository.dart';

/// Normalisasi ID Pekerja / nomor HP menjadi kunci di koleksi `loginIndex`.
String normalizeIdentifier(String raw) {
  final s = raw.trim().toUpperCase().replaceAll(' ', '');
  final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (RegExp(r'^\+?[0-9\-]+$').hasMatch(s) && digits.length >= 8) {
    var d = digits;
    if (d.startsWith('62')) d = '0${d.substring(2)}';
    return d;
  }
  return s;
}

int lateMinutesFor(DateTime t, String scheduleStart) {
  final start = _minutes(scheduleStart);
  final now = t.hour * 60 + t.minute;
  return now > start ? now - start : 0;
}

int earlyMinutesFor(DateTime t, String scheduleEnd) {
  final end = _minutes(scheduleEnd);
  final now = t.hour * 60 + t.minute;
  return now < end ? end - now : 0;
}

int _minutes(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

class FirebaseRepository implements Repository {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  @override
  bool get isDemo => false;

  dynamic _fs(dynamic v) => encodeDates(v, (d) => Timestamp.fromDate(d));

  @override
  Future<UserProfile> signIn(String identifier, String password, String deviceId) async {
    final key = normalizeIdentifier(identifier);
    DocumentSnapshot<Map<String, dynamic>> idx;
    try {
      idx = await _db.collection('loginIndex').doc(key).get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw AuthFailure('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.');
    }
    final email = idx.data()?['email'] as String?;
    if (!idx.exists || email == null) throw AuthFailure('ID Pekerja atau nomor HP tidak terdaftar.');

    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(switch (e.code) {
        'wrong-password' || 'invalid-credential' || 'invalid-login-credentials' || 'user-not-found' => 'Password salah. Periksa kembali password Anda.',
        'user-disabled' => 'Akun dinonaktifkan. Hubungi admin proyek.',
        'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.',
        'network-request-failed' => 'Tidak ada koneksi internet.',
        _ => 'Gagal masuk. Coba lagi.',
      });
    }
    try {
      return await _loadAndBind(_auth.currentUser!.uid, deviceId);
    } catch (e) {
      await _auth.signOut();
      if (e is AuthFailure) rethrow;
      throw AuthFailure('Gagal memuat data pekerja. Coba lagi.');
    }
  }

  Future<UserProfile> _loadAndBind(String uid, String deviceId) async {
    final ref = _db.collection('users').doc(uid);
    final snap = await ref.get(const GetOptions(source: Source.server));
    final data = snap.data();
    if (!snap.exists || data == null) throw AuthFailure('Data pekerja belum terdaftar. Hubungi admin proyek.');
    if ((data['status'] ?? 'aktif') != 'aktif') throw AuthFailure('Akun tidak aktif. Hubungi admin proyek.');

    final bound = data['deviceId'] as String?;
    if (bound == null || bound.isEmpty) {
      final ok = await _db.runTransaction<bool>((tx) async {
        final s = await tx.get(ref);
        final b = s.data()?['deviceId'] as String?;
        if (b == null || b.isEmpty) {
          tx.update(ref, {'deviceId': deviceId, 'deviceBoundAt': FieldValue.serverTimestamp()});
          return true;
        }
        return b == deviceId;
      });
      if (!ok) throw AuthFailure('Akun ini sudah terikat dengan perangkat lain. Hubungi admin proyek.');
      data['deviceId'] = deviceId;
    } else if (bound != deviceId) {
      throw AuthFailure('Akun ini sudah terikat dengan perangkat lain. Hubungi admin proyek.');
    }
    return UserProfile.fromMap(uid, data);
  }

  @override
  Future<UserProfile?> restore(String deviceId) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final snap = await _db.collection('users').doc(user.uid).get();
    final data = snap.data();
    if (data == null) {
      await _auth.signOut();
      return null;
    }
    final profile = UserProfile.fromMap(user.uid, data);
    if (profile.deviceId != deviceId || profile.status != 'aktif') {
      await _auth.signOut();
      return null;
    }
    return profile;
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> markFaceRegistered(String uid) async {
    await _db.collection('users').doc(uid).update({
      'faceRegistered': true,
      'faceRegisteredAt': FieldValue.serverTimestamp(),
    }).timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  @override
  Stream<Project?> watchProject(String projectId) => _db
      .collection('projects')
      .doc(projectId)
      .snapshots()
      .map((s) => s.exists ? Project.fromMap(s.id, s.data()!) : null);

  @override
  Future<void> updateProjectLocation(String projectId, double lat, double lng, int radius, String byName) async {
    await _db.collection('projects').doc(projectId).update({
      'lat': lat,
      'lng': lng,
      'radius': radius,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': byName,
    }).timeout(const Duration(seconds: 12));
  }

  String _dayId(String uid, String date) => '${uid}_${date.replaceAll('-', '')}';

  @override
  Stream<AttendanceDay?> watchDay(String uid, String date) => _db
      .collection('attendance')
      .doc(_dayId(uid, date))
      .snapshots()
      .map((s) => s.exists ? AttendanceDay.fromMap(s.data()!) : null);

  @override
  Stream<List<AttendanceDay>> watchMonth(String uid, String month) => _db
      .collection('attendance')
      .where('uid', isEqualTo: uid)
      .where('month', isEqualTo: month)
      .snapshots()
      .map((q) => q.docs.map((d) => AttendanceDay.fromMap(d.data())).toList()..sort((a, b) => b.date.compareTo(a.date)));

  @override
  Future<void> saveMark({
    required UserProfile user,
    required String projectId,
    required String date,
    required AttendanceKind kind,
    required AttendanceMark mark,
    required String deviceId,
  }) async {
    final data = {
      'uid': user.uid,
      'projectId': projectId,
      'date': date,
      'month': date.substring(0, 7),
      'workerName': user.name,
      'deviceId': deviceId,
      'updatedAt': FieldValue.serverTimestamp(),
      kind == AttendanceKind.masuk ? 'checkIn' : 'checkOut': _fs(mark.toMap()),
    };
    await _db.collection('attendance').doc(_dayId(user.uid, date)).set(data, SetOptions(merge: true));
  }

  @override
  Future<LeaveRequest> submitRequest(LeaveRequest draft, {File? photo}) async {
    final ref = _db.collection('requests').doc();
    var r = LeaveRequest.fromMap(ref.id, draft.toMap());
    if (photo != null) {
      final sref = FirebaseStorage.instance.ref('requests/${draft.uid}/${ref.id}.jpg');
      await sref.putFile(photo, SettableMetadata(contentType: 'image/jpeg')).timeout(const Duration(seconds: 60));
      final url = await sref.getDownloadURL();
      r = r.copyWith(photoUrl: url);
    }
    final data = Map<String, dynamic>.from(_fs(r.toMap()) as Map);
    data['serverCreatedAt'] = FieldValue.serverTimestamp();
    // Bila koneksi lambat, Firestore tetap menyimpan di antrean lokal dan menyinkronkan otomatis.
    await ref.set(data).timeout(const Duration(seconds: 8), onTimeout: () {});
    return r;
  }

  List<LeaveRequest> _mapReqs(QuerySnapshot<Map<String, dynamic>> q) =>
      q.docs.map((d) => LeaveRequest.fromMap(d.id, d.data())).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<List<LeaveRequest>> watchMyRequests(String uid) =>
      _db.collection('requests').where('uid', isEqualTo: uid).snapshots().map(_mapReqs);

  @override
  Stream<LeaveRequest?> watchRequest(String id) =>
      _db.collection('requests').doc(id).snapshots().map((s) => s.exists ? LeaveRequest.fromMap(s.id, s.data()!) : null);

  @override
  Stream<List<LeaveRequest>> watchProjectRequests(String projectId) =>
      _db.collection('requests').where('projectId', isEqualTo: projectId).snapshots().map(_mapReqs);

  @override
  Future<void> reviewRequest(LeaveRequest r, bool approve, UserProfile reviewer) async {
    final batch = _db.batch();
    batch.update(_db.collection('requests').doc(r.id), {
      'status': approve ? 'disetujui' : 'ditolak',
      'reviewedBy': reviewer.uid,
      'reviewedByName': reviewer.name,
      'reviewedAt': Timestamp.now(),
    });
    if (approve && r.type == RequestType.darurat) {
      final kind = r.attendanceKind ?? AttendanceKind.masuk;
      final date = '${r.createdAt.year}-${r.createdAt.month.toString().padLeft(2, '0')}-${r.createdAt.day.toString().padLeft(2, '0')}';
      final mark = AttendanceMark(
        time: r.createdAt,
        lat: r.lat ?? 0,
        lng: r.lng ?? 0,
        accuracy: r.accuracy ?? 0,
        distance: r.distance ?? 0,
        inRadius: false,
        lateMinutes: kind == AttendanceKind.masuk ? lateMinutesFor(r.createdAt, r.scheduleStart) : 0,
        source: 'darurat',
      );
      batch.set(
        _db.collection('attendance').doc(_dayId(r.uid, date)),
        {
          'uid': r.uid,
          'projectId': r.projectId,
          'date': date,
          'month': date.substring(0, 7),
          'workerName': r.workerName,
          'updatedAt': FieldValue.serverTimestamp(),
          kind == AttendanceKind.masuk ? 'checkIn' : 'checkOut': _fs(mark.toMap()),
        },
        SetOptions(merge: true),
      );
    }
    await batch.commit().timeout(const Duration(seconds: 12));
  }
}
