import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Satu pertanyaan keamanan bawaan (10 pilihan tetap).
class SecretQuestion {
  final String id;
  final String text;
  const SecretQuestion(this.id, this.text);
}

/// 10 pertanyaan keamanan bawaan dalam bahasa Indonesia.
/// Saat penyiapan, pengguna memilih 3 pertanyaan dan mengisinya.
/// Saat verifikasi, kesepuluh pertanyaan ditampilkan tanpa memberi tahu mana 3 yang dipilih.
const kSecretQuestions = <SecretQuestion>[
  SecretQuestion('q1', 'Apa nama sekolah dasar pertama Anda?'),
  SecretQuestion('q2', 'Di kota mana Anda dilahirkan?'),
  SecretQuestion('q3', 'Siapa nama panggilan masa kecil Anda?'),
  SecretQuestion('q4', 'Apa nama jalan rumah masa kecil Anda?'),
  SecretQuestion('q5', 'Apa makanan favorit Anda sejak kecil?'),
  SecretQuestion('q6', 'Siapa nama guru yang paling Anda ingat?'),
  SecretQuestion('q7', 'Apa nama hewan peliharaan pertama Anda?'),
  SecretQuestion('q8', 'Siapa nama sahabat terdekat Anda di sekolah?'),
  SecretQuestion('q9', 'Apa hobi favorit Anda di waktu luang?'),
  SecretQuestion('q10', 'Di kota mana orang tua Anda pertama kali bertemu?'),
];

const int kVaultVersion = 1;
const int kVaultIterations = 20000;

/// Pasangan pertanyaan dan jawaban yang diisi pengguna saat penyiapan awal.
class SecurityAnswer {
  final String questionId;
  final String answer;
  const SecurityAnswer({required this.questionId, required this.answer});
}

/// Menormalkan jawaban agar huruf besar/kecil dan spasi berlebih tidak membuat gagal.
String normalizeSecurityAnswer(String raw) => raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Satu slot kunci terenkripsi (tanpa menyimpan ID pertanyaan secara terbuka).
class VaultKeySlot {
  final String salt; // base64 16 byte
  final String iv; // base64 12 byte
  final String key; // base64 32 byte (DEK terenkripsi)
  final String mac; // base64 16 byte (tag autentikasi GCM)

  const VaultKeySlot({required this.salt, required this.iv, required this.key, required this.mac});

  factory VaultKeySlot.fromMap(Map<String, dynamic> m) => VaultKeySlot(
        salt: (m['salt'] ?? '').toString(),
        iv: (m['iv'] ?? '').toString(),
        key: (m['key'] ?? '').toString(),
        mac: (m['mac'] ?? '').toString(),
      );

  Map<String, dynamic> toMap() => {'salt': salt, 'iv': iv, 'key': key, 'mac': mac};
}

/// Ringkasan shift terakhir pada brankas wajah agar HP rekan tahu aksi berikutnya (Masuk/Pindah/Pulang)
/// tanpa perlu membaca riwayat presensi lengkap karyawan tersebut.
class VaultShiftHint {
  final String date; // 'yyyy-MM-dd'
  final bool open;
  final String? projectId;
  final String projectName;
  final DateTime? firstCheckIn;

  const VaultShiftHint({
    required this.date,
    required this.open,
    this.projectId,
    this.projectName = '',
    this.firstCheckIn,
  });

  factory VaultShiftHint.fromMap(Map<String, dynamic> m) => VaultShiftHint(
        date: (m['date'] ?? '').toString(),
        open: m['open'] == true,
        projectId: m['projectId']?.toString(),
        projectName: (m['projectName'] ?? '').toString(),
        firstCheckIn: m['firstCheckIn'] is String ? DateTime.tryParse(m['firstCheckIn'] as String) : null,
      );

  Map<String, dynamic> toMap() => {
        'date': date,
        'open': open,
        'projectId': projectId,
        'projectName': projectName,
        'firstCheckIn': firstCheckIn?.toIso8601String(),
      };
}

/// Dokumen terenkripsi di `companies/{cid}/faceVaults/{eid}`.
///
/// Data wajah dienkripsi dengan AES-256-GCM memakai kunci acak (DEK). DEK dibungkus tiga kali
/// memakai PBKDF2-HMAC-SHA256 + AES-256-GCM dari masing-masing pasangan `(questionId, answer)`
/// lalu diacak urutannya. Tidak ada ID pertanyaan maupun jawaban terbuka di database.
class FaceVault {
  final String employeeId;
  final String uid;
  final int v;
  final int iter;
  final String iv;
  final String ciphertext;
  final String mac;
  final List<VaultKeySlot> slots;
  final String secretHash; // base64 SHA-256 dari colleagueSecret (diverifikasi oleh firestore.rules)

  // Cuplikan kepegawaian non-sensitif untuk presensi lewat HP rekan (tanpa membuka koleksi employees).
  final String name;
  final String employeeNo;
  final String position;
  final String policy; // 'onsite' | 'flexible' | 'none'
  final List<String> projectIds;
  final String scheduleStart;
  final String scheduleEnd;
  final List<int> workDays;
  final VaultShiftHint? lastShift;

  const FaceVault({
    required this.employeeId,
    required this.uid,
    this.v = kVaultVersion,
    this.iter = kVaultIterations,
    required this.iv,
    required this.ciphertext,
    required this.mac,
    required this.slots,
    required this.secretHash,
    this.name = '',
    this.employeeNo = '',
    this.position = '',
    this.policy = 'onsite',
    this.projectIds = const [],
    this.scheduleStart = '07:30',
    this.scheduleEnd = '17:00',
    this.workDays = const [1, 2, 3, 4, 5, 6],
    this.lastShift,
  });

  factory FaceVault.fromMap(String eid, Map<String, dynamic> m) => FaceVault(
        employeeId: eid,
        uid: (m['uid'] ?? '').toString(),
        v: (m['v'] as num?)?.toInt() ?? kVaultVersion,
        iter: (m['iter'] as num?)?.toInt() ?? kVaultIterations,
        iv: (m['iv'] ?? '').toString(),
        ciphertext: (m['ciphertext'] ?? '').toString(),
        mac: (m['mac'] ?? '').toString(),
        slots: (m['slots'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => VaultKeySlot.fromMap(Map<String, dynamic>.from(e)))
            .toList(),
        secretHash: (m['secretHash'] ?? '').toString(),
        name: (m['name'] ?? '').toString(),
        employeeNo: (m['employeeNo'] ?? '').toString(),
        position: (m['position'] ?? '').toString(),
        policy: (m['policy'] ?? 'onsite').toString(),
        projectIds: (m['projectIds'] as List? ?? const []).map((e) => e.toString()).toList(),
        scheduleStart: (m['scheduleStart'] ?? '07:30').toString(),
        scheduleEnd: (m['scheduleEnd'] ?? '17:00').toString(),
        workDays: (m['workDays'] as List? ?? const [1, 2, 3, 4, 5, 6]).map((e) => (e as num).toInt()).toList(),
        lastShift: m['lastShift'] is Map ? VaultShiftHint.fromMap(Map<String, dynamic>.from(m['lastShift'] as Map)) : null,
      );

  Map<String, dynamic> toMap() => {
        'employeeId': employeeId,
        'uid': uid,
        'v': v,
        'iter': iter,
        'iv': iv,
        'ciphertext': ciphertext,
        'mac': mac,
        'slots': slots.map((s) => s.toMap()).toList(),
        'secretHash': secretHash,
        'name': name,
        'employeeNo': employeeNo,
        'position': position,
        'policy': policy,
        'projectIds': projectIds,
        'scheduleStart': scheduleStart,
        'scheduleEnd': scheduleEnd,
        'workDays': workDays,
        'lastShift': lastShift?.toMap(),
      };

  FaceVault copyWithEncrypted({
    required String iv,
    required String ciphertext,
    required String mac,
    List<VaultKeySlot>? slots,
    String? secretHash,
  }) =>
      FaceVault(
        employeeId: employeeId,
        uid: uid,
        v: v,
        iter: iter,
        iv: iv,
        ciphertext: ciphertext,
        mac: mac,
        slots: slots ?? this.slots,
        secretHash: secretHash ?? this.secretHash,
        name: name,
        employeeNo: employeeNo,
        position: position,
        policy: policy,
        projectIds: projectIds,
        scheduleStart: scheduleStart,
        scheduleEnd: scheduleEnd,
        workDays: workDays,
        lastShift: lastShift,
      );
}

/// Hasil pembukaan brankas yang hanya disimpan sementara di memori.
class UnlockedVault {
  final String template;
  final String colleagueSecret;
  final List<int> dek;
  const UnlockedVault({required this.template, required this.colleagueSecret, required this.dek});
}

/// Kriptografi brankas wajah: AES-256-GCM + PBKDF2-HMAC-SHA256 key wrapping.
/// Semua operasi PBKDF2 dijalankan di isolate terpisah ([compute]) agar UI tetap mulus.
class FaceVaultCrypto {
  static final _aes = AesGcm.with256bits();
  static final _sha256 = Sha256();
  static final _rng = Random.secure();

  static List<int> _randomBytes(int length) => List<int>.generate(length, (_) => _rng.nextInt(256));

  /// Membuat kunci lookup aman (hash hex SHA-256) untuk pencarian rekan lewat email atau nomor karyawan.
  static Future<String> lookupDocId(String prefix, String raw) async {
    final norm = raw.trim().toLowerCase();
    final digest = await _sha256.hash(utf8.encode(norm));
    final hex = digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${prefix}_$hex';
  }

  /// Menghitung base64 SHA-256 dari string UTF-8 (format identik dengan `hashing.sha256(s.toUtf8()).toBase64()` di Firestore rules).
  static Future<String> sha256Base64(String value) async {
    final digest = await _sha256.hash(utf8.encode(value));
    return base64Encode(digest.bytes);
  }

  /// Membuat brankas terenkripsi baru dari [template] dan tepat 3 [answers] unik.
  static Future<FaceVault> create({
    required String employeeId,
    required String uid,
    required String template,
    required List<SecurityAnswer> answers,
    String name = '',
    String employeeNo = '',
    String position = '',
    String policy = 'onsite',
    List<String> projectIds = const [],
    String scheduleStart = '07:30',
    String scheduleEnd = '17:00',
    List<int> workDays = const [1, 2, 3, 4, 5, 6],
    VaultShiftHint? lastShift,
    int iterations = kVaultIterations,
  }) async {
    if (answers.length != 3) {
      throw ArgumentError('Harus memilih tepat 3 pertanyaan keamanan.');
    }
    final uniqueIds = answers.map((a) => a.questionId).toSet();
    if (uniqueIds.length != 3) {
      throw ArgumentError('Ketiga pertanyaan keamanan harus berbeda.');
    }
    final encrypted = await compute(
      _createIsolate,
      _CreateArgs(
        template: template,
        pairs: [for (final a in answers) (a.questionId, normalizeSecurityAnswer(a.answer))],
        iterations: iterations,
      ),
    );
    return FaceVault(
      employeeId: employeeId,
      uid: uid,
      v: kVaultVersion,
      iter: iterations,
      iv: encrypted.iv,
      ciphertext: encrypted.ciphertext,
      mac: encrypted.mac,
      slots: encrypted.slots,
      secretHash: encrypted.secretHash,
      name: name,
      employeeNo: employeeNo,
      position: position,
      policy: policy,
      projectIds: projectIds,
      scheduleStart: scheduleStart,
      scheduleEnd: scheduleEnd,
      workDays: workDays,
      lastShift: lastShift,
    );
  }

  /// Membuka brankas dengan satu pilihan pertanyaan + jawaban. Mengembalikan null bila tidak cocok.
  static Future<UnlockedVault?> unlock(FaceVault vault, String questionId, String answer) async {
    final norm = normalizeSecurityAnswer(answer);
    if (questionId.isEmpty || norm.isEmpty || vault.slots.isEmpty) return null;
    return compute(
      _unlockIsolate,
      _UnlockArgs(
        iter: vault.iter,
        iv: vault.iv,
        ciphertext: vault.ciphertext,
        mac: vault.mac,
        slots: vault.slots.map((s) => s.toMap()).toList(),
        questionId: questionId,
        normalizedAnswer: norm,
      ),
    );
  }

  /// Mengenkripsi ulang [newTemplate] memakai DEK & colleagueSecret yang sudah dibuka
  /// (mempertahankan 3 slot pertanyaan keamanan yang sama).
  static Future<FaceVault> reencryptTemplate(FaceVault existing, UnlockedVault unlocked, String newTemplate) async {
    final iv = _randomBytes(12);
    final payload = jsonEncode({'t': newTemplate, 's': unlocked.colleagueSecret});
    final box = await _aes.encrypt(
      utf8.encode(payload),
      secretKey: SecretKey(unlocked.dek),
      nonce: iv,
    );
    return existing.copyWithEncrypted(
      iv: base64Encode(iv),
      ciphertext: base64Encode(box.cipherText),
      mac: base64Encode(box.mac.bytes),
    );
  }

  static Future<SecretKey> _deriveKek(String questionId, String normalizedAnswer, List<int> salt, int iterations) {
    final pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode('$questionId:$normalizedAnswer')),
      nonce: salt,
    );
  }
}

class _CreateArgs {
  final String template;
  final List<(String, String)> pairs;
  final int iterations;
  const _CreateArgs({required this.template, required this.pairs, required this.iterations});
}

class _CreateOut {
  final String iv;
  final String ciphertext;
  final String mac;
  final List<VaultKeySlot> slots;
  final String secretHash;
  const _CreateOut({required this.iv, required this.ciphertext, required this.mac, required this.slots, required this.secretHash});
}

Future<_CreateOut> _createIsolate(_CreateArgs args) async {
  final aes = AesGcm.with256bits();
  final dek = FaceVaultCrypto._randomBytes(32);
  final colleagueSecret = base64UrlEncode(FaceVaultCrypto._randomBytes(32));
  final secretHash = await FaceVaultCrypto.sha256Base64(colleagueSecret);

  final payload = jsonEncode({'t': args.template, 's': colleagueSecret});
  final dataIv = FaceVaultCrypto._randomBytes(12);
  final dataBox = await aes.encrypt(utf8.encode(payload), secretKey: SecretKey(dek), nonce: dataIv);

  final slots = <VaultKeySlot>[];
  for (final (qId, normAnswer) in args.pairs) {
    final salt = FaceVaultCrypto._randomBytes(16);
    final kek = await FaceVaultCrypto._deriveKek(qId, normAnswer, salt, args.iterations);
    final wrapIv = FaceVaultCrypto._randomBytes(12);
    final wrapBox = await aes.encrypt(dek, secretKey: kek, nonce: wrapIv);
    slots.add(VaultKeySlot(
      salt: base64Encode(salt),
      iv: base64Encode(wrapIv),
      key: base64Encode(wrapBox.cipherText),
      mac: base64Encode(wrapBox.mac.bytes),
    ));
  }
  // Acak urutan slot agar posisi tidak membocorkan urutan pertanyaan.
  slots.shuffle(FaceVaultCrypto._rng);

  return _CreateOut(
    iv: base64Encode(dataIv),
    ciphertext: base64Encode(dataBox.cipherText),
    mac: base64Encode(dataBox.mac.bytes),
    slots: slots,
    secretHash: secretHash,
  );
}

class _UnlockArgs {
  final int iter;
  final String iv;
  final String ciphertext;
  final String mac;
  final List<Map<String, dynamic>> slots;
  final String questionId;
  final String normalizedAnswer;
  const _UnlockArgs({
    required this.iter,
    required this.iv,
    required this.ciphertext,
    required this.mac,
    required this.slots,
    required this.questionId,
    required this.normalizedAnswer,
  });
}

Future<UnlockedVault?> _unlockIsolate(_UnlockArgs args) async {
  final aes = AesGcm.with256bits();
  List<int>? dek;
  for (final raw in args.slots) {
    try {
      final slot = VaultKeySlot.fromMap(raw);
      final kek = await FaceVaultCrypto._deriveKek(
        args.questionId,
        args.normalizedAnswer,
        base64Decode(slot.salt),
        args.iter,
      );
      final box = SecretBox(
        base64Decode(slot.key),
        nonce: base64Decode(slot.iv),
        mac: Mac(base64Decode(slot.mac)),
      );
      dek = await aes.decrypt(box, secretKey: kek);
      break;
    } on SecretBoxAuthenticationError {
      continue;
    } catch (_) {
      continue;
    }
  }
  if (dek == null) return null;

  try {
    final dataBox = SecretBox(
      base64Decode(args.ciphertext),
      nonce: base64Decode(args.iv),
      mac: Mac(base64Decode(args.mac)),
    );
    final clear = await aes.decrypt(dataBox, secretKey: SecretKey(dek));
    final map = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    final template = map['t'] as String?;
    final secret = map['s'] as String?;
    if (template == null || secret == null) return null;
    return UnlockedVault(template: template, colleagueSecret: secret, dek: dek);
  } catch (_) {
    return null;
  }
}
