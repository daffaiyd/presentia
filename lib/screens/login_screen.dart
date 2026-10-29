import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/repository.dart';
import '../data/session.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final msg = context.read<Session>().startupMessage;
    if (msg != null) {
      _error = msg;
      context.read<Session>().startupMessage = null;
    }
  }

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final id = _id.text.trim();
    final pw = _pw.text;
    if (id.isEmpty || pw.isEmpty) {
      setState(() => _error = 'Isi ID Pekerja / Nomor HP dan password.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<Session>().login(id, pw);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _forgot() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconBox(Icons.lock_reset_rounded, size: 40),
            const SizedBox(height: 12),
            const Text('Lupa password?', style: T.h3),
            const SizedBox(height: 6),
            const Text(
              'Password hanya dapat diatur ulang oleh admin proyek. Hubungi admin atau mandor Anda dengan menyebutkan ID Pekerja.',
              style: T.bodyMuted,
            ),
            const SizedBox(height: 18),
            PrimaryButton(label: 'Mengerti', onPressed: () => Navigator.pop(c)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PresentiaLogo(),
            const SizedBox(height: 18),
            const _HeroBanner(),
            const SizedBox(height: 22),
            const Text('Siap mulai bekerja?', style: T.h1),
            const SizedBox(height: 6),
            const Text('Masuk untuk mencatat kehadiran di proyek.', style: T.bodyMuted),
            const SizedBox(height: 20),
            const Text('ID Pekerja / Nomor HP', style: T.label),
            const SizedBox(height: 6),
            TextField(
              controller: _id,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              style: T.body,
              decoration: fieldDecoration(suffix: const Icon(Icons.person_outline_rounded, size: 20, color: AppColors.textFaint)),
            ),
            const SizedBox(height: 14),
            const Text('Password', style: T.label),
            const SizedBox(height: 6),
            TextField(
              controller: _pw,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              style: T.body,
              decoration: fieldDecoration(
                suffix: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: AppColors.textFaint),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _forgot,
                style: TextButton.styleFrom(foregroundColor: AppColors.primary, padding: const EdgeInsets.symmetric(horizontal: 4)),
                child: const Text('Lupa password?', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ),
            if (_error != null) ...[
              InfoBanner(_error!, tone: Tone.danger, icon: Icons.error_outline_rounded),
              const SizedBox(height: 12),
            ] else
              const SizedBox(height: 4),
            PrimaryButton(label: 'Masuk', icon: Icons.arrow_forward_rounded, loading: _loading, onPressed: _submit),
            const SizedBox(height: 14),
            const InfoBanner(
              'Login pertama? Perekaman wajah dimulai otomatis setelah Anda masuk.',
              icon: Icons.face_retouching_natural_outlined,
            ),
            const SizedBox(height: 28),
            const Center(child: Text('Kendala masuk? Hubungi admin proyek.', style: T.small)),
          ]),
        ),
      ),
    );
  }
}

/// Banner pembuka: siluet gedung proyek, cincin geofence dan lencana verifikasi wajah.
class _HeroBanner extends StatelessWidget {
  const _HeroBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE6F3F1), Color(0xFFCFE6E2)],
        ),
        border: Border.all(color: AppColors.primaryLine),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _HeroPainter())),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [BoxShadow(color: Color(0x220E6B63), blurRadius: 16, offset: Offset(0, 6))],
                ),
                child: const Center(child: PresentiaMark(size: 36)),
              ),
            ),
          ),
          Positioned(left: 14, top: 14, child: _floatChip(Icons.face_outlined, 'Wajah')),
          Positioned(right: 14, bottom: 14, child: _floatChip(Icons.place_outlined, 'Lokasi')),
        ]),
      ),
    );
  }

  Widget _floatChip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(235),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.primaryLine),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.text)),
          const SizedBox(width: 4),
          const Icon(Icons.check_circle_rounded, size: 12, color: AppColors.primary),
        ]),
      );
}

class _HeroPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final line = Paint()
      ..color = const Color(0x330E6B63)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final fill = Paint()..color = const Color(0x140E6B63);

    // Siluet gedung bertingkat dengan grid jendela (kiri & kanan)
    void building(double x, double w, double h, int cols) {
      final r = Rect.fromLTWH(x, s.height - h, w, h);
      canvas.drawRect(r, fill);
      canvas.drawRect(r, line);
      final rows = (h / 14).floor();
      for (var i = 1; i < rows; i++) {
        canvas.drawLine(Offset(r.left, r.top + i * 14), Offset(r.right, r.top + i * 14), line);
      }
      for (var j = 1; j < cols; j++) {
        final xx = r.left + j * w / cols;
        canvas.drawLine(Offset(xx, r.top), Offset(xx, r.bottom), line);
      }
    }

    building(s.width * 0.04, 46, s.height * 0.52, 3);
    building(s.width * 0.04 + 52, 34, s.height * 0.36, 2);
    building(s.width - 100, 40, s.height * 0.62, 3);
    building(s.width - 54, 42, s.height * 0.44, 3);

    // Crane sederhana
    final crane = Paint()
      ..color = const Color(0x4D0E6B63)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final cx = s.width - 112.0;
    canvas.drawLine(Offset(cx, s.height), Offset(cx, s.height * 0.16), crane);
    canvas.drawLine(Offset(cx - 34, s.height * 0.16), Offset(cx + 48, s.height * 0.16), crane);
    canvas.drawLine(Offset(cx + 40, s.height * 0.16), Offset(cx + 40, s.height * 0.32), crane);

    // Cincin geofence konsentris di tengah
    final c = Offset(s.width / 2, s.height / 2);
    for (var i = 0; i < 3; i++) {
      final ring = Paint()
        ..color = Color.fromARGB(90 - i * 25, 14, 107, 99)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      _dashedCircle(canvas, c, 44.0 + i * 24, ring);
    }
  }

  void _dashedCircle(Canvas canvas, Offset c, double r, Paint p) {
    const dash = 0.12;
    for (double a = 0; a < 2 * math.pi; a += dash * 2) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a, dash, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
