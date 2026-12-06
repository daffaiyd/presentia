# Antarmuka pengenalan wajah (cabang `collab-face-recognition`)

Cabang ini berisi seluruh aplikasi Presentia beserta **deteksi liveness nyata (ML Kit)**, tetapi **tanpa
mesin pencocokan wajah** (embedding & matching). Layar "Kenali wajah Anda" (perekaman) dan "Scan Wajah"
(presensi) memanggil antarmuka `FaceRecognition` di `lib/services/face_recognition.dart`.

Sampai mesin pencocokan wajah dipasang, aplikasi memakai `PlaceholderFaceRecognition` (turunan
`LivenessFaceRecognition` di `lib/services/face_liveness.dart`): kamera depan dan deteksi liveness
(posisi wajah, lihat lurus, kedip, toleh kepala, senyum) berjalan nyata memakai ML Kit, tetapi
**pencocokan wajah masih placeholder dan menerima wajah siapa pun**. **Jangan rilis aplikasi ke pengguna
dengan placeholder ini.**

Implementasi lengkap sebelumnya (ML Kit + MobileFaceNet) masih ada di cabang `main`
(`lib/services/face_engine.dart`, `lib/services/face_camera.dart`) sebagai rujukan.

## Yang perlu dibuat

1. Buat kelas yang `extends LivenessFaceRecognition` (untuk tetap memakai kamera dan deteksi liveness
   bawaan, lalu cukup mengimplementasikan `capture`, `sameFace`, `buildTemplate`, `score`, dan `threshold`),
   misalnya `lib/services/my_face_recognition.dart`. Bila ingin mengganti liveness juga, buat kelas yang
   `implements FaceRecognition`.
   - Di dalam `capture()`, panggil `await stopStream();` sebelum `controller!.takePicture()`.
2. Pasang di `lib/main.dart` sebelum `runApp`:
   ```dart
   FaceRecognition.instance = MyFaceRecognition();
   ```
3. Tambahkan paket dan aset model yang dibutuhkan di `pubspec.yaml`. Aturan keep R8 untuk ML Kit sudah
   terpasang di `android/app/proguard-rules.pro`; bila menambahkan TensorFlow Lite atau pustaka ML lain,
   tambahkan juga aturan keep-nya di file itu.

## Kontrak

| Anggota | Dipanggil oleh | Yang diharapkan |
|---|---|---|
| `controller` | jendela bidik | `CameraController` kamera depan untuk pratinjau. Null sebelum `open()` berhasil. *(Sudah diisi `LivenessFaceRecognition`.)* |
| `open()` | saat layar dibuka | Membuka kamera dan menyiapkan model. Kembalikan pesan galat berbahasa Indonesia untuk pengguna, atau `null`. *(Sudah diisi `LivenessFaceRecognition`; override + panggil `super.open()` bila perlu memuat model.)* |
| `waitForStep(step, onHint, onFace)` | per langkah liveness | Selesai (`StepResult.done`) saat pengguna menuntaskan `step`. Selama menunggu: `onHint('Dekatkan wajah ke kamera')` / `onHint(null)` untuk petunjuk posisi, `onFace(true/false)` saat wajah terlihat/hilang. Kembalikan `StepResult.cancelled` bila `cancel()` dipanggil. *(Sudah diisi `LivenessFaceRecognition`.)* |
| `cancel()` | aplikasi ke latar belakang | Hentikan `waitForStep` yang berjalan. Layar memanggil `waitForStep` lagi saat aplikasi kembali. *(Sudah diisi `LivenessFaceRecognition`.)* |
| `capture()` | setelah langkah selesai | Ambil satu sampel wajah: `FaceSample.ok(data)` (isi `data` bebas, mis. vektor) atau `FaceSample.fail('Wajah tidak terlihat jelas...')`. |
| `sameFace(a, b)` | perekaman | `false` bila sampel berikutnya bukan orang yang sama; layar mengulang perekaman ("Wajah berubah"). |
| `buildTemplate(samples)` | akhir perekaman | Gabungkan 3 sampel menjadi data wajah terdaftar berbentuk `String` (mis. JSON). |
| `score(probe, template)` | scan presensi | Skor kecocokan; dianggap cocok bila `>= threshold`. |
| `threshold` | scan presensi | Ambang skor. |
| `close()` | saat layar ditutup | Tutup kamera, lepas sumber daya. *(Sudah diisi `LivenessFaceRecognition`.)* |

### Alur di layar

- **Kenali wajah Anda:** `open()` → untuk tiap langkah `straight`, `blink`, `turn`: `waitForStep` lalu
  `capture()` (sampel ke-2 dan ke-3 dicek dengan `sameFace`) → `buildTemplate` → disimpan lewat
  `Session.completeFaceEnrollment`.
- **Scan Wajah:** `open()` → `waitForStep(blink)` → `waitForStep(turn atau smile, acak)` → `capture()` →
  `score(...) >= threshold`. Gagal 3 kali = "Wajah tidak cocok".

## Aturan yang tetap berlaku (dari pemilik proyek)

- **Perekaman wajah sepenuhnya otomatis.** Jangan tambahkan tombol "rekam", "ambil" atau "mulai".
- **Data wajah disimpan terenkripsi kuat** (AES-256-GCM + PBKDF2-HMAC-SHA256 di `lib/services/face_vault.dart`,
  dilindungi 3 pertanyaan keamanan) di `companies/{cid}/faceVaults/{eid}` dan dicache lokal di perangkat
  (`lib/services/face_store.dart`). Jangan pernah mengunggah vektor wajah dalam bentuk teks biasa.
- **Jendela bidik hanya menampilkan pratinjau kamera langsung.** Jangan tambahkan foto, ilustrasi atau
  gambar orang di dalamnya.
- Akun demo (`DEMO`, `DEMO-ATASAN`, `DEMO-MANDOR`) melewati perekaman wajah; scan untuk akun demo hanya
  memeriksa liveness tanpa pencocokan.
