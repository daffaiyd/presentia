# Aturan R8 untuk build release.
#
# Cabang collab-face-recognition belum berisi mesin pengenalan wajah. Bila implementasinya memakai ML Kit atau
# TensorFlow Lite, tambahkan aturan keep-nya di sini: tanpa itu R8 membuang kelas yang dibuat lewat
# refleksi dan pengenalan wajah gagal di build release (lihat cabang main, commit af8e2ee).
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
