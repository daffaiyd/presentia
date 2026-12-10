import 'dart:typed_data';

import '../models/crew.dart';
import '../models/models.dart';
import '../services/face_vault.dart';

class AuthFailure implements Exception {
  final String message;
  AuthFailure(this.message);
  @override
  String toString() => message;
}

/// Akun email/password yang emailnya belum diverifikasi. Akun ini belum boleh membaca atau
/// menulis data apa pun (aturan Firestore menolaknya) sampai tautan verifikasi dibuka.
class EmailNotVerified implements Exception {
  final String email;
  EmailNotVerified(this.email);
  @override
  String toString() => 'Email $email belum diverifikasi.';
}

/// Hasil memeriksa kode undangan sebelum ditukar.
class InvitePreview {
  final String code;
  final String companyId;
  final String companyName;
  final String employeeId;
  final String employeeName;
  final String position;
  const InvitePreview({
    required this.code,
    required this.companyId,
    required this.companyName,
    required this.employeeId,
    required this.employeeName,
    required this.position,
  });
}

/// Kontrak akses data. Akun biasa memakai Firebase, akun demo memakai penyimpanan lokal saja.
abstract class Repository {
  bool get isDemo;

  // ---------- akun
  /// Akun yang sedang masuk (dan dokumennya dibuat bila belum ada). Null bila belum masuk.
  Future<Person?> currentPerson();
  Future<Person> signInEmail(String email, String password);
  Future<Person> registerEmail(String name, String email, String password);
  Future<Person> signInGoogle();
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();

  /// Mengirim (ulang) email verifikasi ke akun yang sedang masuk.
  Future<void> sendEmailVerification();

  /// Memuat ulang akun dari server; true bila emailnya sudah terverifikasi (token ikut diperbarui).
  Future<bool> checkEmailVerified();

  // ---------- kepegawaian
  Future<InvitePreview> checkInvite(String code);

  /// Menautkan akun ke data karyawan lewat kode undangan.
  Future<Person> redeemInvite(Person me, InvitePreview invite);

  /// Mengosongkan penunjuk kepegawaian (mis. setelah admin melepas tautan).
  Future<Person> clearEmployment(Person me);

  Stream<Employee?> watchEmployee(EmploymentRef ref);
  Future<Employee?> getEmployee(EmploymentRef ref);
  Future<Company?> getCompany(String companyId);
  Stream<List<Project>> watchProjects(String companyId);
  Future<void> markFaceRegistered(EmploymentRef ref);
  Future<void> recordLivenessExploit(EmploymentRef ref, {required int nextCount, required bool flagged, required String reason});
  Future<FaceVault?> getFaceVault(String companyId, String employeeId);
  Future<void> saveFaceVault(String companyId, FaceVault vault, {String? emailLookupId, String? employeeNoLookupId});
  Future<void> updateVaultShiftHint(String companyId, String employeeId, VaultShiftHint? hint);
  Future<FaceVault?> lookupColleagueVault(String companyId, String identifier);
  Future<void> saveColleagueEvent(AttendanceEvent event, {VaultShiftHint? nextShift});
  Stream<List<EmploymentHistory>> watchEmploymentHistory(String uid);

  // ---------- presensi
  /// Kejadian milik akun ini pada bulan 'yyyy-MM' di perusahaan tertentu.
  Stream<List<AttendanceEvent>> watchMyMonth(String companyId, String uid, String month);

  /// Kejadian milik akun ini pada tanggal-tanggal tertentu (untuk shift berjalan).
  Stream<List<AttendanceEvent>> watchMyDates(String companyId, String uid, List<String> dates);

  /// Menyimpan kejadian dengan ID-nya. Aman dikirim ulang.
  Future<void> saveEvent(AttendanceEvent e);

  // ---------- pengajuan
  Stream<List<LeaveRequest>> watchMyRequests(String companyId, String uid);
  Stream<LeaveRequest?> watchRequest(String companyId, String id);
  Future<LeaveRequest> submitRequest(String companyId, LeaveRequest draft, {Uint8List? photo});
  Future<void> cancelRequest(String companyId, LeaveRequest r);
  Future<Uint8List?> loadPhoto(String companyId, String requestId);

  // ---------- atasan
  Stream<List<LeaveRequest>> watchApprovals(String companyId, String supervisorEid);
  Stream<List<Employee>> watchTeam(String companyId, String supervisorEid);
  Stream<List<AttendanceEvent>> watchEmployeeDates(String companyId, String employeeId, List<String> dates);
  Future<void> reviewRequest(String companyId, LeaveRequest r, bool approve, Person reviewer, {String? note});

  // ---------- kru mandor (catatan pribadi di akun mandor, tidak terlihat admin)
  Stream<List<CrewWorker>> watchCrew(String uid);

  /// Menyimpan anggota kru. Tidak menunggu server agar tetap bisa dipakai tanpa sinyal.
  Future<void> saveCrewWorker(String uid, CrewWorker w);
  Stream<CrewDay?> watchCrewDay(String uid, String date);
  Stream<List<CrewDay>> watchCrewDays(String uid, String from, String to);
  Future<void> saveCrewDay(String uid, CrewDay d);
}
