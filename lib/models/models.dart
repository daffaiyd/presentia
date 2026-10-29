import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/formatters.dart';

DateTime? toDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is Timestamp) return v.toDate();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String) return DateTime.tryParse(v);
  return null;
}

double toDouble(dynamic v, [double fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? fallback;
}

int toInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? fallback;
}

/// Mengubah DateTime di dalam map menjadi bentuk yang sesuai tujuan penyimpanan.
dynamic encodeDates(dynamic v, dynamic Function(DateTime) enc) {
  if (v is DateTime) return enc(v);
  if (v is Map) return v.map<String, dynamic>((k, val) => MapEntry(k.toString(), encodeDates(val, enc)));
  if (v is List) return v.map((e) => encodeDates(e, enc)).toList();
  return v;
}

enum UserRole { pekerja, mandor, admin }

class UserProfile {
  final String uid;
  final String name;
  final String workerId;
  final String phone;
  final UserRole role;
  final String position;
  final String company;
  final String projectId;
  final String mandorName;
  final String status;
  final String scheduleStart;
  final String scheduleEnd;
  final String? deviceId;
  final bool faceRegistered;
  final bool isDemo;

  const UserProfile({
    required this.uid,
    required this.name,
    required this.workerId,
    required this.phone,
    required this.role,
    required this.position,
    required this.company,
    required this.projectId,
    required this.mandorName,
    required this.status,
    required this.scheduleStart,
    required this.scheduleEnd,
    this.deviceId,
    this.faceRegistered = false,
    this.isDemo = false,
  });

  bool get isManager => role == UserRole.mandor || role == UserRole.admin;
  String get roleLabel => switch (role) { UserRole.mandor => 'Mandor', UserRole.admin => 'Admin proyek', UserRole.pekerja => 'Pekerja' };

  factory UserProfile.fromMap(String uid, Map<String, dynamic> m, {bool isDemo = false}) {
    final r = (m['role'] ?? 'pekerja').toString().toLowerCase();
    return UserProfile(
      uid: uid,
      name: (m['name'] ?? '').toString(),
      workerId: (m['workerId'] ?? '').toString(),
      phone: (m['phone'] ?? '').toString(),
      role: r == 'admin' ? UserRole.admin : (r == 'mandor' ? UserRole.mandor : UserRole.pekerja),
      position: (m['position'] ?? '').toString(),
      company: (m['company'] ?? '').toString(),
      projectId: (m['projectId'] ?? '').toString(),
      mandorName: (m['mandorName'] ?? '').toString(),
      status: (m['status'] ?? 'aktif').toString(),
      scheduleStart: (m['scheduleStart'] ?? '07:30').toString(),
      scheduleEnd: (m['scheduleEnd'] ?? '17:00').toString(),
      deviceId: m['deviceId'] as String?,
      faceRegistered: m['faceRegistered'] == true,
      isDemo: isDemo,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'workerId': workerId,
        'phone': phone,
        'role': role.name,
        'position': position,
        'company': company,
        'projectId': projectId,
        'mandorName': mandorName,
        'status': status,
        'scheduleStart': scheduleStart,
        'scheduleEnd': scheduleEnd,
        'deviceId': deviceId,
        'faceRegistered': faceRegistered,
      };
}

class Project {
  final String id;
  final String name;
  final String address;
  final double lat;
  final double lng;
  final int radius;

  const Project({required this.id, required this.name, required this.address, required this.lat, required this.lng, required this.radius});

  factory Project.fromMap(String id, Map<String, dynamic> m) => Project(
        id: id,
        name: (m['name'] ?? '').toString(),
        address: (m['address'] ?? '').toString(),
        lat: toDouble(m['lat']),
        lng: toDouble(m['lng']),
        radius: toInt(m['radius'], 100),
      );

  Map<String, dynamic> toMap() => {'name': name, 'address': address, 'lat': lat, 'lng': lng, 'radius': radius};

  Project copyWith({double? lat, double? lng, int? radius}) =>
      Project(id: id, name: name, address: address, lat: lat ?? this.lat, lng: lng ?? this.lng, radius: radius ?? this.radius);
}

enum AttendanceKind { masuk, pulang }

extension AttendanceKindX on AttendanceKind {
  String get label => this == AttendanceKind.masuk ? 'Absen Masuk' : 'Absen Pulang';
}

class AttendanceMark {
  final DateTime time;
  final double lat;
  final double lng;
  final double accuracy;
  final double distance;
  final bool inRadius;
  final int lateMinutes;
  final int earlyMinutes;

  /// normal | darurat | offline
  final String source;

  const AttendanceMark({
    required this.time,
    required this.lat,
    required this.lng,
    required this.accuracy,
    required this.distance,
    required this.inRadius,
    this.lateMinutes = 0,
    this.earlyMinutes = 0,
    this.source = 'normal',
  });

  factory AttendanceMark.fromMap(Map m) => AttendanceMark(
        time: toDate(m['time']) ?? DateTime.now(),
        lat: toDouble(m['lat']),
        lng: toDouble(m['lng']),
        accuracy: toDouble(m['accuracy']),
        distance: toDouble(m['distance']),
        inRadius: m['inRadius'] != false,
        lateMinutes: toInt(m['lateMinutes']),
        earlyMinutes: toInt(m['earlyMinutes']),
        source: (m['source'] ?? 'normal').toString(),
      );

  Map<String, dynamic> toMap() => {
        'time': time,
        'lat': lat,
        'lng': lng,
        'accuracy': accuracy,
        'distance': distance,
        'inRadius': inRadius,
        'lateMinutes': lateMinutes,
        'earlyMinutes': earlyMinutes,
        'source': source,
      };

  AttendanceMark withSource(String s) => AttendanceMark(
      time: time, lat: lat, lng: lng, accuracy: accuracy, distance: distance, inRadius: inRadius, lateMinutes: lateMinutes, earlyMinutes: earlyMinutes, source: s);
}

class AttendanceDay {
  final String uid;
  final String projectId;
  final String date; // yyyy-MM-dd
  final AttendanceMark? checkIn;
  final AttendanceMark? checkOut;

  const AttendanceDay({required this.uid, required this.projectId, required this.date, this.checkIn, this.checkOut});

  String get id => '${uid}_${date.replaceAll('-', '')}';
  DateTime get day => Fmt.parseDateKey(date);

  factory AttendanceDay.fromMap(Map m) => AttendanceDay(
        uid: (m['uid'] ?? '').toString(),
        projectId: (m['projectId'] ?? '').toString(),
        date: (m['date'] ?? '').toString(),
        checkIn: m['checkIn'] is Map ? AttendanceMark.fromMap(m['checkIn'] as Map) : null,
        checkOut: m['checkOut'] is Map ? AttendanceMark.fromMap(m['checkOut'] as Map) : null,
      );

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'projectId': projectId,
        'date': date,
        'month': date.substring(0, 7),
        if (checkIn != null) 'checkIn': checkIn!.toMap(),
        if (checkOut != null) 'checkOut': checkOut!.toMap(),
      };

  AttendanceDay merge(AttendanceKind kind, AttendanceMark mark) => AttendanceDay(
        uid: uid,
        projectId: projectId,
        date: date,
        checkIn: kind == AttendanceKind.masuk ? mark : checkIn,
        checkOut: kind == AttendanceKind.pulang ? mark : checkOut,
      );
}

/// Catatan presensi yang tersimpan di perangkat karena koneksi terputus.
class OfflineRecord {
  final String id;
  final String uid;
  final String projectId;
  final String date;
  final AttendanceKind kind;
  final AttendanceMark mark;

  const OfflineRecord({required this.id, required this.uid, required this.projectId, required this.date, required this.kind, required this.mark});

  factory OfflineRecord.fromJson(Map m) => OfflineRecord(
        id: m['id'].toString(),
        uid: m['uid'].toString(),
        projectId: m['projectId'].toString(),
        date: m['date'].toString(),
        kind: m['kind'] == 'pulang' ? AttendanceKind.pulang : AttendanceKind.masuk,
        mark: AttendanceMark.fromMap(m['mark'] as Map),
      );

  Map<String, dynamic> toJson() => encodeDates({
        'id': id,
        'uid': uid,
        'projectId': projectId,
        'date': date,
        'kind': kind.name,
        'mark': mark.toMap(),
      }, (d) => d.millisecondsSinceEpoch) as Map<String, dynamic>;
}

enum RequestType { izin, sakit, darurat }

enum RequestStatus { menunggu, disetujui, ditolak }

extension RequestStatusX on RequestStatus {
  String get label => switch (this) { RequestStatus.menunggu => 'Menunggu', RequestStatus.disetujui => 'Disetujui', RequestStatus.ditolak => 'Ditolak' };
}

class LeaveRequest {
  final String id;
  final RequestType type;

  /// Untuk izin: keluarga | tugas_luar
  final String? category;
  final String uid;
  final String workerName;
  final String workerId;
  final String workerPosition;
  final String projectId;
  final String projectName;
  final String mandorName;
  final DateTime? startDate;
  final DateTime? endDate;
  final String reason;
  final String? photoUrl;
  final String? photoName;
  final RequestStatus status;
  final DateTime createdAt;
  final String? reviewedByName;
  final DateTime? reviewedAt;

  // Khusus absen darurat
  final AttendanceKind? attendanceKind;
  final double? lat;
  final double? lng;
  final double? accuracy;
  final double? distance;
  final int? radius;
  final double? projectLat;
  final double? projectLng;
  final String scheduleStart;

  const LeaveRequest({
    required this.id,
    required this.type,
    this.category,
    required this.uid,
    required this.workerName,
    required this.workerId,
    required this.workerPosition,
    required this.projectId,
    required this.projectName,
    required this.mandorName,
    this.startDate,
    this.endDate,
    required this.reason,
    this.photoUrl,
    this.photoName,
    required this.status,
    required this.createdAt,
    this.reviewedByName,
    this.reviewedAt,
    this.attendanceKind,
    this.lat,
    this.lng,
    this.accuracy,
    this.distance,
    this.radius,
    this.projectLat,
    this.projectLng,
    this.scheduleStart = '07:30',
  });

  int get days {
    if (startDate == null || endDate == null) return 1;
    return Fmt.dayOnly(endDate!).difference(Fmt.dayOnly(startDate!)).inDays + 1;
  }

  String get categoryLabel => switch (category) { 'keluarga' => 'Keluarga', 'tugas_luar' => 'Tugas Luar', _ => '' };

  /// "Izin keluarga", "Sakit", "Absen Darurat"
  String get title => switch (type) {
        RequestType.izin => category == 'tugas_luar' ? 'Tugas luar' : 'Izin keluarga',
        RequestType.sakit => 'Sakit',
        RequestType.darurat => 'Absen Darurat',
      };

  /// Tanggal acuan untuk pengelompokan riwayat.
  DateTime get refDate => type == RequestType.darurat ? createdAt : (startDate ?? createdAt);

  bool coversDay(DateTime d) {
    if (startDate == null || endDate == null) return false;
    final x = Fmt.dayOnly(d);
    return !x.isBefore(Fmt.dayOnly(startDate!)) && !x.isAfter(Fmt.dayOnly(endDate!));
  }

  factory LeaveRequest.fromMap(String id, Map m) {
    final t = (m['type'] ?? 'izin').toString();
    final s = (m['status'] ?? 'menunggu').toString();
    final k = m['attendanceKind']?.toString();
    return LeaveRequest(
      id: id,
      type: t == 'sakit' ? RequestType.sakit : (t == 'darurat' ? RequestType.darurat : RequestType.izin),
      category: m['category']?.toString(),
      uid: (m['uid'] ?? '').toString(),
      workerName: (m['workerName'] ?? '').toString(),
      workerId: (m['workerId'] ?? '').toString(),
      workerPosition: (m['workerPosition'] ?? '').toString(),
      projectId: (m['projectId'] ?? '').toString(),
      projectName: (m['projectName'] ?? '').toString(),
      mandorName: (m['mandorName'] ?? '').toString(),
      startDate: toDate(m['startDate']),
      endDate: toDate(m['endDate']),
      reason: (m['reason'] ?? '').toString(),
      photoUrl: m['photoUrl']?.toString(),
      photoName: m['photoName']?.toString(),
      status: s == 'disetujui' ? RequestStatus.disetujui : (s == 'ditolak' ? RequestStatus.ditolak : RequestStatus.menunggu),
      createdAt: toDate(m['createdAt']) ?? DateTime.now(),
      reviewedByName: m['reviewedByName']?.toString(),
      reviewedAt: toDate(m['reviewedAt']),
      attendanceKind: k == null ? null : (k == 'pulang' ? AttendanceKind.pulang : AttendanceKind.masuk),
      lat: m['lat'] == null ? null : toDouble(m['lat']),
      lng: m['lng'] == null ? null : toDouble(m['lng']),
      accuracy: m['accuracy'] == null ? null : toDouble(m['accuracy']),
      distance: m['distance'] == null ? null : toDouble(m['distance']),
      radius: m['radius'] == null ? null : toInt(m['radius']),
      projectLat: m['projectLat'] == null ? null : toDouble(m['projectLat']),
      projectLng: m['projectLng'] == null ? null : toDouble(m['projectLng']),
      scheduleStart: (m['scheduleStart'] ?? '07:30').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'type': type.name,
        'category': category,
        'uid': uid,
        'workerName': workerName,
        'workerId': workerId,
        'workerPosition': workerPosition,
        'projectId': projectId,
        'projectName': projectName,
        'mandorName': mandorName,
        'startDate': startDate,
        'endDate': endDate,
        'reason': reason,
        'photoUrl': photoUrl,
        'photoName': photoName,
        'status': status.name,
        'createdAt': createdAt,
        'reviewedByName': reviewedByName,
        'reviewedAt': reviewedAt,
        'attendanceKind': attendanceKind?.name,
        'lat': lat,
        'lng': lng,
        'accuracy': accuracy,
        'distance': distance,
        'radius': radius,
        'projectLat': projectLat,
        'projectLng': projectLng,
        'scheduleStart': scheduleStart,
      };

  LeaveRequest copyWith({RequestStatus? status, String? reviewedByName, DateTime? reviewedAt, String? photoUrl}) =>
      LeaveRequest.fromMap(id, {
        ...toMap(),
        if (status != null) 'status': status.name,
        if (reviewedByName != null) 'reviewedByName': reviewedByName,
        if (reviewedAt != null) 'reviewedAt': reviewedAt,
        if (photoUrl != null) 'photoUrl': photoUrl,
      });
}
