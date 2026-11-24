# Antarmuka pengenalan wajah (cabang `collab-face-recognition`)

Cabang ini berisi seluruh aplikasi Presentia **tanpa mesin pengenalan wajah**. Layar "Kenali wajah Anda"
(perekaman) dan "Scan Wajah" (presensi) tetap ada, tetapi deteksi wajah, liveness dan pencocokan
dikerjakan oleh satu kelas yang belum diimplementasikan: `FaceRecognition` di
`lib/services/face_recognition.dart`.

Sampai implementasi itu ada, aplikasi memakai `PlaceholderFaceRecognition`: kamera depan tetap tampil,
setiap langkah liveness dianggap selesai setelah ±1,6 detik, dan **setiap wajah dianggap cocok**. Ini hanya
agar alur aplikasi bisa dicoba. **Jangan rilis aplikasi ke pengguna dengan placeholder ini.**

Implementasi lengkap sebelumnya (ML Kit + MobileFaceNet) masih ada di cabang `main`
(`lib/services/face_engine.dart`, `lib/services/face_camera.dart`) sebagai rujukan.

## Yang perlu dibuat

1. Buat kelas yang `implements FaceRecognition`, misalnya `lib/services/my_face_recognition.dart`.
2. Pasang di `lib/main.dart` sebelum `runApp`:
   ```dart
   FaceRecognition.instance = MyFaceRecognition();
   ```
3. Tambahkan paket dan aset model yang dibutuhkan di `pubspec.yaml`. Bila memakai ML Kit atau TensorFlow
   Lite, tambahkan juga aturan keep di `android/app/proguard-rules.pro` (lihat komentar di file itu).

## Kontrak

| Anggota | Dipanggil oleh | Yang diharapkan |
|---|---|---|
| `controller` | jendela bidik | `CameraController` kamera depan untuk pratinjau. Null sebelum `open()` berhasil. |
| `open()` | saat layar dibuka | Membuka kamera dan menyiapkan model. Kembalikan pesan galat berbahasa Indonesia untuk pengguna, atau `null`. |
| `waitForStep(step, onHint, onFace)` | per langkah liveness | Selesai (`StepResult.done`) saat pengguna menuntaskan `step`. Selama menunggu: `onHint('Dekatkan wajah ke kamera')` / `onHint(null)` untuk petunjuk posisi, `onFace(true/false)` saat wajah terlihat/hilang. Kembalikan `StepResult.cancelled` bila `cancel()` dipanggil. |
| `cancel()` | aplikasi ke latar belakang | Hentikan `waitForStep` yang berjalan. Layar memanggil `waitForStep` lagi saat aplikasi kembali. |
| `capture()` | setelah langkah selesai | Ambil satu sampel wajah: `FaceSample.ok(data)` (isi `data` bebas, mis. vektor) atau `FaceSample.fail('Wajah tidak terlihat jelas...')`. |
| `sameFace(a, b)` | perekaman | `false` bila sampel berikutnya bukan orang yang sama; layar mengulang perekaman ("Wajah berubah"). |
| `buildTemplate(samples)` | akhir perekaman | Gabungkan 3 sampel menjadi data wajah terdaftar berbentuk `String` (mis. JSON). |
| `score(probe, template)` | scan presensi | Skor kecocokan; dianggap cocok bila `>= threshold`. |
| `threshold` | scan presensi | Ambang skor. |
| `close()` | saat layar ditutup | Tutup kamera, lepas sumber daya. |

### Alur di layar

- **Kenali wajah Anda:** `open()` → untuk tiap langkah `straight`, `blink`, `turn`: `waitForStep` lalu
  `capture()` (sampel ke-2 dan ke-3 dicek dengan `sameFace`) → `buildTemplate` → disimpan lewat
  `Session.completeFaceEnrollment`.
- **Scan Wajah:** `open()` → `waitForStep(blink)` → `waitForStep(turn atau smile, acak)` → `capture()` →
  `score(...) >= threshold`. Gagal 3 kali = "Wajah tidak cocok".

## Aturan yang tetap berlaku (dari pemilik proyek)

- **Perekaman wajah sepenuhnya otomatis.** Jangan tambahkan tombol "rekam", "ambil" atau "mulai".
- **Data wajah hanya disimpan di perangkat** (`lib/services/face_store.dart`, terenkripsi). Jangan
  pernah mengunggahnya ke server.
- **Jendela bidik hanya menampilkan pratinjau kamera langsung.** Jangan tambahkan foto, ilustrasi atau
  gambar orang di dalamnya.
- Akun demo (`DEMO`, `DEMO-ATASAN`, `DEMO-MANDOR`) melewati perekaman wajah; scan untuk akun demo hanya
  memeriksa liveness tanpa pencocokan.
