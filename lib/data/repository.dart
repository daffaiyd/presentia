import 'dart:io';

import '../models/models.dart';

class AuthFailure implements Exception {
  final String message;
  AuthFailure(this.message);
  @override
  String toString() => message;
}

/// Kontrak akses data. Akun biasa memakai Firebase, akun demo memakai penyimpanan lokal saja.
abstract class Repository {
  bool get isDemo;

  /// Login + pengikatan perangkat. Melempar [AuthFailure] bila gagal.
  Future<UserProfile> signIn(String identifier, String password, String deviceId);

  /// Memulihkan sesi saat aplikasi dibuka kembali. Null bila tidak ada sesi.
  Future<UserProfile?> restore(String deviceId);

  Future<void> signOut();

  Future<void> markFaceRegistered(String uid);

  Stream<Project?> watchProject(String projectId);

  Future<void> updateProjectLocation(String projectId, double lat, double lng, int radius, String byName);

  Stream<AttendanceDay?> watchDay(String uid, String date);

  Stream<List<AttendanceDay>> watchMonth(String uid, String month);

  Future<void> saveMark({
    required UserProfile user,
    required String projectId,
    required String date,
    required AttendanceKind kind,
    required AttendanceMark mark,
    required String deviceId,
  });

  /// Membuat pengajuan baru (izin, sakit, absen darurat). Foto diunggah bila ada.
  Future<LeaveRequest> submitRequest(LeaveRequest draft, {File? photo});

  Stream<List<LeaveRequest>> watchMyRequests(String uid);

  Stream<LeaveRequest?> watchRequest(String id);

  /// Untuk mandor/admin: semua pengajuan di proyek.
  Stream<List<LeaveRequest>> watchProjectRequests(String projectId);

  Future<void> reviewRequest(LeaveRequest r, bool approve, UserProfile reviewer);
}
