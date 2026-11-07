// Membuat ikon aplikasi Android dari tanda merek Presentia (sudut bingkai pemindai + titik tengah,
// putih di atas teal #0E6B63), sama dengan PresentiaMark di lib/widgets/common.dart.
//
// Jalankan dari akar proyek:  dart run tool/make_app_icon.dart
//
// Hasil:
// - mipmap-*/ic_launcher.png            ikon biasa (ubin teal bersudut bulat), 48dp
// - mipmap-*/ic_launcher_foreground.png lapisan depan ikon adaptif (tanda putih, latar transparan), 108dp
// - mipmap-anydpi-v26/ic_launcher.xml   ikon adaptif + lapisan monokrom (ikon bertema Android 13+)
// - values/ic_launcher_background.xml   warna latar ikon adaptif
// - assets/branding/icon-1024.png, icon-512.png  berkas induk (mis. untuk Play Store)
import 'dart:io';

import 'package:image/image.dart' as img;

const teal = (0x0E, 0x6B, 0x63);
const res = 'android/app/src/main/res';
const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
const master = 1024; // digambar besar lalu diperkecil agar tepinya halus

img.Color rgba(int r, int g, int b, [int a = 255]) => img.ColorRgba8(r, g, b, a);

/// Garis lurus tebal dengan ujung bulat (sumbu x atau y saja, seperti pada tanda).
void stroke(img.Image c, double x1, double y1, double x2, double y2, double w, img.Color color) {
  final h = w / 2;
  final horizontal = y1 == y2;
  final left = x1 < x2 ? x1 : x2, right = x1 > x2 ? x1 : x2;
  final top = y1 < y2 ? y1 : y2, bottom = y1 > y2 ? y1 : y2;
  // Badan garis selebar w; ujungnya ditutup lingkaran (ujung bulat seperti StrokeCap.round).
  img.fillRect(c,
      x1: (horizontal ? left : left - h).round(),
      y1: (horizontal ? top - h : top).round(),
      x2: (horizontal ? right : right + h).round(),
      y2: (horizontal ? bottom + h : bottom).round(),
      color: color);
  img.fillCircle(c, x: x1.round(), y: y1.round(), radius: h.round(), color: color, antialias: true);
  img.fillCircle(c, x: x2.round(), y: y2.round(), radius: h.round(), color: color, antialias: true);
}

/// Tanda di dalam kotak (ox, oy, s): rumus yang sama dengan _MarkPainter.
void mark(img.Image c, double ox, double oy, double s, img.Color color) {
  final w = s * 0.075, m = s * 0.24, l = s * 0.16;
  double x(double v) => ox + v;
  double y(double v) => oy + v;
  // sudut kiri atas, kanan atas, kiri bawah, kanan bawah
  stroke(c, x(m), y(m + l), x(m), y(m), w, color);
  stroke(c, x(m), y(m), x(m + l), y(m), w, color);
  stroke(c, x(s - m - l), y(m), x(s - m), y(m), w, color);
  stroke(c, x(s - m), y(m), x(s - m), y(m + l), w, color);
  stroke(c, x(m), y(s - m - l), x(m), y(s - m), w, color);
  stroke(c, x(m), y(s - m), x(m + l), y(s - m), w, color);
  stroke(c, x(s - m - l), y(s - m), x(s - m), y(s - m), w, color);
  stroke(c, x(s - m), y(s - m), x(s - m), y(s - m - l), w, color);
  img.fillCircle(c, x: (ox + s / 2).round(), y: (oy + s / 2).round(), radius: (s * 0.08).round(), color: color, antialias: true);
}

/// Ikon biasa: ubin teal bersudut bulat (radius 28%, seperti PresentiaMark) penuh kanvas.
img.Image legacy() {
  final c = img.Image(width: master, height: master, numChannels: 4);
  img.fill(c, color: rgba(0, 0, 0, 0));
  img.fillRect(c, x1: 0, y1: 0, x2: master - 1, y2: master - 1, color: rgba(teal.$1, teal.$2, teal.$3), radius: master * 0.28);
  mark(c, 0, 0, master.toDouble(), rgba(255, 255, 255));
  return c;
}

/// Lapisan depan ikon adaptif: tanda putih pada kanvas 108dp, ubinnya = 72dp tengah (zona aman).
img.Image foreground() {
  final c = img.Image(width: master, height: master, numChannels: 4);
  img.fill(c, color: rgba(0, 0, 0, 0));
  final s = master * 72 / 108, o = (master - s) / 2;
  mark(c, o, o, s, rgba(255, 255, 255));
  return c;
}

void save(img.Image src, String path, int size) {
  final out = img.copyResize(src, width: size, height: size, interpolation: img.Interpolation.average);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(out));
  stdout.writeln('  $path  ${size}px');
}

void main() {
  final icon = legacy(), fg = foreground();
  densities.forEach((d, k) {
    save(icon, '$res/mipmap-$d/ic_launcher.png', (48 * k).round());
    save(fg, '$res/mipmap-$d/ic_launcher_foreground.png', (108 * k).round());
  });
  File('$res/mipmap-anydpi-v26/ic_launcher.xml')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<!-- Ikon adaptif Presentia; dibuat oleh tool/make_app_icon.dart -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''');
  File('$res/values/ic_launcher_background.xml').writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#0E6B63</color>
</resources>
''');
  save(icon, 'assets/branding/icon-1024.png', 1024);
  save(icon, 'assets/branding/icon-512.png', 512);
  stdout.writeln('Selesai.');
}
