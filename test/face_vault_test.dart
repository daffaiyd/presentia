import 'package:flutter_test/flutter_test.dart';
import 'package:presentia/services/face_vault.dart';

void main() {
  group('FaceVaultCrypto', () {
    const sampleTemplate = '{"vectors":[[0.1234,-0.5678,0.9012]]}';
    const answers = [
      SecurityAnswer(questionId: 'q2', answer: '  Bandung  '),
      SecurityAnswer(questionId: 'q5', answer: 'Nasi Goreng'),
      SecurityAnswer(questionId: 'q9', answer: 'Sepak   Bola'),
    ];

    test('defines 10 distinct premade questions', () {
      expect(kSecretQuestions.length, 10);
      expect(kSecretQuestions.map((q) => q.id).toSet().length, 10);
    });

    test('encrypts template without leaking plaintext, answers, or question IDs', () async {
      final vault = await FaceVaultCrypto.create(
        employeeId: 'emp-1',
        uid: 'uid-1',
        template: sampleTemplate,
        answers: answers,
        iterations: 1000, // lebih cepat di unit test; logika PBKDF2 identik
      );
      expect(vault.slots.length, 3);
      expect(vault.secretHash, isNotEmpty);

      final raw = vault.toMap().toString();
      expect(raw.contains('0.1234'), isFalse);
      expect(raw.toLowerCase().contains('bandung'), isFalse);
      expect(raw.toLowerCase().contains('nasi goreng'), isFalse);
      expect(raw.contains('q2'), isFalse);
      expect(raw.contains('q5'), isFalse);
      expect(raw.contains('q9'), isFalse);
    });

    test('unlocks with any of the 3 chosen question+answer pairs (normalized) and rejects all others', () async {
      final vault = await FaceVaultCrypto.create(
        employeeId: 'emp-1',
        uid: 'uid-1',
        template: sampleTemplate,
        answers: answers,
        iterations: 1000,
      );

      // Semua 3 pertanyaan yang dipilih berhasil membuka brankas (case & spasi dinormalkan).
      final u1 = await FaceVaultCrypto.unlock(vault, 'q2', 'BANDUNG');
      final u2 = await FaceVaultCrypto.unlock(vault, 'q5', '  nasi   goreng ');
      final u3 = await FaceVaultCrypto.unlock(vault, 'q9', 'sepak bola');
      expect(u1?.template, sampleTemplate);
      expect(u2?.template, sampleTemplate);
      expect(u3?.template, sampleTemplate);
      expect(u1!.colleagueSecret, u2!.colleagueSecret);
      expect(await FaceVaultCrypto.sha256Base64(u1.colleagueSecret), vault.secretHash);

      // Jawaban benar tapi dipasangkan dengan pertanyaan yang salah -> ditolak.
      expect(await FaceVaultCrypto.unlock(vault, 'q1', 'bandung'), isNull);
      // Pertanyaan benar tapi jawaban salah -> ditolak.
      expect(await FaceVaultCrypto.unlock(vault, 'q2', 'jakarta'), isNull);
      // Pertanyaan di luar 3 pilihan -> ditolak.
      expect(await FaceVaultCrypto.unlock(vault, 'q10', 'bandung'), isNull);
    });

    test('reencryptTemplate updates template while keeping existing 3 secret questions & secretHash', () async {
      final vault = await FaceVaultCrypto.create(
        employeeId: 'emp-1',
        uid: 'uid-1',
        template: sampleTemplate,
        answers: answers,
        iterations: 1000,
      );
      final unlocked = await FaceVaultCrypto.unlock(vault, 'q5', 'nasi goreng');
      expect(unlocked, isNotNull);

      const newTemplate = '{"vectors":[[0.9999,0.1111,-0.2222]]}';
      final updated = await FaceVaultCrypto.reencryptTemplate(vault, unlocked!, newTemplate);
      expect(updated.secretHash, vault.secretHash);
      expect(updated.iv, isNot(vault.iv));

      // Pertanyaan lain dari 3 pilihan tetap bisa membuka template baru.
      final reopened = await FaceVaultCrypto.unlock(updated, 'q9', 'sepak bola');
      expect(reopened?.template, newTemplate);
      expect(reopened?.colleagueSecret, unlocked.colleagueSecret);
    });

    test('rejects duplicate or incomplete security questions', () async {
      expect(
        () => FaceVaultCrypto.create(
          employeeId: 'e',
          uid: 'u',
          template: sampleTemplate,
          answers: const [
            SecurityAnswer(questionId: 'q1', answer: 'aa'),
            SecurityAnswer(questionId: 'q1', answer: 'bb'),
            SecurityAnswer(questionId: 'q2', answer: 'cc'),
          ],
          iterations: 1000,
        ),
        throwsArgumentError,
      );
    });
  });
}
