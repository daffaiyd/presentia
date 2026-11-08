# Progres Proyek Presentia

*Per 8 November 2026*

Presentia adalah sistem presensi untuk kontraktor konstruksi. Karyawan absen dari ponsel dengan
**pemindaian wajah** dan **pemeriksaan lokasi** (radius proyek). Admin perusahaan mengelola semuanya dari
**panel web**. Satu sistem bisa dipakai banyak perusahaan sekaligus.

## 1. Ringkasan status

| Bagian | Status |
|---|---|
| Aplikasi Android (karyawan) | Selesai, versi **1.0.1** (perbaikan pengenalan wajah di build release) |
| Panel admin (web) | Selesai, aktif di `admin.presentia.my.id` |
| Halaman depan (landing page) | Selesai, aktif di `presentia.my.id` |
| Basis data & keamanan (Firebase) | Selesai, dengan 31 uji aturan keamanan |
| Domain | `presentia.my.id` dan `admin.presentia.my.id` sudah terhubung dengan HTTPS |

## 2. Komponen sistem

- **Aplikasi Android (Flutter)** untuk karyawan kontraktor.
- **Panel admin (web)** untuk pemilik dan admin perusahaan, berupa halaman web statis yang langsung
  terhubung ke Firebase.
- **Halaman depan** yang menjelaskan produk, berisi tombol "Buka panel admin" dan "Unduh aplikasi".
- **Firebase** (Authentication, Firestore, Hosting) pada paket gratis **Spark**, tanpa Cloud Functions
  dan tanpa Storage. Seluruh keamanan diatur oleh aturan Firestore (`firestore.rules`).

## 3. Fitur yang sudah selesai

### Aplikasi karyawan
- **Masuk** dengan akun Google atau email, termasuk daftar akun dan lupa password. Akun email wajib
  membuka tautan **verifikasi email** sebelum bisa memakai aplikasi atau panel.
- **Kode undangan** dari admin untuk menautkan akun ke data karyawan di perusahaan.
- **Rekam wajah otomatis** ("Kenali wajah Anda") tanpa tombol: lihat lurus, berkedip, lalu menoleh.
  Data wajah **hanya disimpan di ponsel** dan tidak pernah diunggah.
- **Satu akun terikat ke satu ponsel** untuk mencegah titip absen. Reset hanya bisa dilakukan admin di panel.
- **Absen masuk, pindah lokasi, dan pulang** dengan pemindaian wajah (kedip dan satu gerakan acak) dan
  pemeriksaan radius proyek. Satu shift bisa melewati beberapa proyek, dan jam kerja dihitung per lokasi.
- **Absen tanpa sinyal**: presensi disimpan di ponsel (hingga 14 hari) lalu terkirim otomatis tanpa
  catatan ganda.
- **Absen Darurat** saat berada di luar radius, lengkap dengan lokasi dan alasan, lalu diputuskan atasan
  atau admin.
- **Pengajuan izin, sakit, dan lembur** (dengan foto bukti). Aplikasi menawarkan pengajuan lembur saat
  karyawan pulang melewati batas waktu.
- **Atasan** menyetujui atau menolak pengajuan timnya langsung dari aplikasi ("Persetujuan" dan "Tim saya").
- **Kru Saya** untuk mandor: catatan absensi pribadi bagi tukang, kenek, dan laden yang tidak punya akun,
  lengkap dengan rekap mingguan. Data ini **tidak terlihat** oleh admin.
- **Beranda** menampilkan lokasi kerja di peta, penanda bila karyawan ditugaskan di beberapa proyek, dan
  tombol navigasi ke lokasi lewat Google Maps.
- **Riwayat** presensi dan pengajuan, termasuk riwayat dari perusahaan sebelumnya.
- **Akun demo** (`DEMO`, `DEMO-ATASAN`, `DEMO-MANDOR`) untuk mencoba aplikasi tanpa basis data.

### Panel admin
- Membuat perusahaan atau bergabung dengan **kode admin**. Peran **pemilik** dan **admin**, dan satu akun
  bisa mengelola beberapa perusahaan.
- **Ringkasan** kehadiran hari ini per lokasi dan daftar hal yang perlu ditindak.
- **Karyawan**: tambah dan ubah data, kirim kode undangan, tandai mandor, reset perangkat, reset wajah,
  lepas akun, dan nonaktifkan.
- **Proyek & lokasi** dengan peta, pencarian alamat, dan pengaturan radius.
- **Pengajuan** dari semua karyawan beserta keputusan admin.
- **Rekap** bulanan dengan grafik, peta kehadiran, dan unduhan Excel.
- **Perusahaan**: profil, batas lembur, dan daftar admin.

Penjelasan tiap halaman ada di bagian 5.

### Halaman depan
- Judul "Presensi Pekerja Masa Kini" dengan contoh layar aplikasi yang bergerak sendiri: Scan Wajah, lalu
  Masuk, Pindah, dan Pulang.
- Tombol **Buka panel admin** dan **Unduh aplikasi**, serta langkah "Cara mulai pakai Presentia".
- Bagian fitur, cuplikan panel admin, privasi data wajah, dan Kru Saya. Semua contoh diberi label
  "Contoh data".
- APK diunduh dari rilis GitHub `daffaiyd/presentia-app`, karena Firebase Hosting paket Spark tidak
  mengizinkan file APK.

## 4. Pengujian

- **17 uji aplikasi** lulus (`flutter test`): logika presensi, rekap Kru Saya, dan navigasi ke lokasi.
- **31 uji aturan keamanan** Firestore di emulator (`tests/rules`).
- Panel admin diuji dari awal sampai akhir dengan emulator dan data contoh.
- Build release 1.0.1 diuji di tablet: pengenalan wajah berjalan, dan log bersih tanpa galat ML Kit.

## 5. Penjelasan 15 tangkapan layar panel admin

Semua tangkapan layar ada di `docs/screenshots/` dan memakai **data contoh** (perusahaan "PT Presentia",
nama karyawan satu kata, tanpa nomor karyawan).

| No | File | Penjelasan |
|---|---|---|
| 1 | `01-masuk.png` | **Halaman masuk.** Admin masuk atau mendaftar dengan akun Google atau email dan password. Ada juga tautan lupa password. |
| 2 | `02-buat-perusahaan.png` | **Halaman mulai** untuk akun yang belum punya perusahaan. Isi nama, alamat, dan telepon untuk membuat perusahaan baru (Anda menjadi pemilik), atau masukkan kode admin bila diundang perusahaan lain. |
| 3 | `03-ringkasan.png` | **Ringkasan.** Kehadiran hari ini (misalnya 9 dari 11 karyawan sudah hadir), jumlah yang hadir per lokasi, siapa yang belum hadir, serta daftar "Perlu tindakan" seperti pengajuan yang menunggu dan karyawan yang belum memakai aplikasi. |
| 4 | `04-karyawan.png` | **Daftar karyawan** dengan jabatan, kebijakan presensi dan jadwal, serta status akun (tertaut atau kode terkirim). Bisa dicari dan disaring per proyek. |
| 5 | `05-karyawan-detail.png` | **Detail karyawan.** Data lengkap (jabatan, proyek, atasan, bawahan, jadwal, hari kerja, mandor, akun, perangkat, wajah) dan tombol aksi: ubah data, reset perangkat, reset wajah, lepas akun, dan nonaktifkan. |
| 6 | `06-karyawan-kode-undangan.png` | **Kode undangan** untuk karyawan yang belum menautkan aplikasi. Kode 8 karakter ini bisa disalin atau dikirim lewat WhatsApp, dan berlaku terbatas. |
| 7 | `07-proyek.png` | **Proyek & lokasi.** Daftar proyek dan kantor beserta pemilik proyek, alamat, radius, jumlah karyawan, periode, dan status. |
| 8 | `08-proyek-ubah.png` | **Ubah proyek.** Cari alamat di peta, geser penanda titik pusat, atur radius presensi dengan penggeser, serta tentukan status dan periode proyek. |
| 9 | `09-pengajuan-menunggu.png` | **Pengajuan yang menunggu keputusan**, beserta peninjaunya (atasan, atau admin bila karyawan tidak punya atasan). |
| 10 | `10-pengajuan-semua.png` | **Semua pengajuan** dengan berbagai status: menunggu, disetujui, ditolak, dan dibatalkan. Bisa disaring menurut status dan jenis. |
| 11 | `11-pengajuan-detail.png` | **Detail pengajuan lembur**: tanggal, durasi, alasan, dan tombol untuk menyetujui atau menolak. Admin bisa menambahkan catatan untuk karyawan. |
| 12 | `12-pengajuan-absen-darurat.png` | **Detail Absen Darurat.** Karyawan absen dari luar radius (sekitar 1,1 km dari titik). Panel menampilkan jarak, akurasi GPS, alasan, dan posisi karyawan di peta. |
| 13 | `13-rekap.png` | **Rekap bulanan**: tingkat kehadiran, ketepatan waktu, rata-rata jam masuk dan jam kerja, lembur, peta kehadiran per karyawan per hari, grafik harian, sebaran jam masuk, jam kerja per lokasi, karyawan yang paling sering telat, dan tabel rincian per karyawan. Bisa diunduh ke Excel. |
| 14 | `14-rekap-rincian-harian.png` | **Rincian harian** satu karyawan dalam sebulan (dibuka dengan mengeklik nama di tabel rekap): status tiap hari (hadir, libur, dan lainnya), jam masuk, lokasi, jam pulang, telat, lembur, dan catatan seperti "Tanpa absen pulang". |
| 15 | `15-perusahaan.png` | **Perusahaan.** Profil (nama, alamat, telepon, email), batas lembur dalam menit setelah jam pulang, serta daftar admin panel dengan tombol undang admin dan keluarkan admin. |

## 6. Yang belum selesai atau perlu tindakan

- **Perubahan halaman depan terbaru** belum di-commit. Judul baru sudah tampil di situs, tetapi deskripsi
  baru, tombol unduh tanpa ukuran file, nama "Proyek Kalasan", dan animasi Scan Wajah belum di-deploy.
- **Push ke GitHub**: lima commit terakhir di cabang `main` belum dikirim ke GitHub.
- **Kunci tanda tangan aplikasi**: build release masih memakai kunci debug dari PC ini. Untuk rilis
  sungguhan perlu kunci sendiri, juga bila ingin masuk Play Store.
- **Login Google di Android**: pastikan penyedia Google aktif di Firebase dan SHA-1 kunci tanda tangan
  sudah didaftarkan (perintahnya ada di README).
- **Domain lama** `panel.presentia.my.id` sudah tidak dipakai dan bisa dihapus dari Firebase dan DNS.
- **Belum diputuskan**: harga layanan dan apakah status sebagai proyek kelas perlu disebutkan di halaman depan.
