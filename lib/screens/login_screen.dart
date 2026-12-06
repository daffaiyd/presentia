import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/repository.dart';
import '../data/session.dart';
import '../widgets/common.dart';

enum _Mode { login, register }

/// Masuk / daftar karyawan dengan Google atau email. Akun baru masih kosong;
/// setelah masuk karyawan memasukkan kode undangan dari admin perusahaan.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pw = TextEditingController();
  _Mode _mode = _Mode.login;
  bool _obscure = true;
  bool _loading = false;
  bool _googleLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = context.read<Session>();
    if (s.notice != null) {
      _error = s.notice;
      s.notice = null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pw.dispose();
    super.dispose();
  }

  bool get _register => _mode == _Mode.register;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final name = _name.text.trim();
    final email = _email.text.trim();
    final pw = _pw.text;
    if ((_register && name.isEmpty) || email.isEmpty || pw.isEmpty) {
      setState(() => _error = _register ? 'Isi nama, email dan password.' : 'Isi email dan password.');
      return;
    }
    if (_register && pw.length < 8) {
      setState(() => _error = 'Password minimal 8 karakter.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = context.read<Session>();
      _register ? await s.register(name, email, pw) : await s.signInEmail(email, pw);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _googleLoading = true;
      _error = null;
    });
    try {
      await context.read<Session>().signInGoogle();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal masuk dengan Google. Coba lagi.');
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  void _forgot() {
    final email = TextEditingController(text: _email.text.trim());
    String? err;
    var sending = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.of(c).viewInsets.bottom),
          child: SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const IconBox(Icons.lock_reset_rounded, size: 40),
              const SizedBox(height: 12),
              Text('Lupa password?', style: T.h3),
              const SizedBox(height: 6),
              Text('Kami kirimkan tautan untuk membuat password baru ke email Anda.', style: T.bodyMuted),
              const SizedBox(height: 14),
              Text('Email', style: T.label),
              const SizedBox(height: 6),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, autocorrect: false, style: T.body, decoration: fieldDecoration(error: err)),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Kirim tautan',
                loading: sending,
                onPressed: () async {
                  setSheet(() {
                    sending = true;
                    err = null;
                  });
                  try {
                    await context.read<Session>().sendPasswordReset(email.text);
                    if (c.mounted) Navigator.pop(c);
                    if (mounted) showSnack(context, 'Tautan dikirim. Periksa email Anda.');
                  } on AuthFailure catch (e) {
                    setSheet(() => err = e.message);
                  } finally {
                    if (c.mounted) setSheet(() => sending = false);
                  }
                },
              ),
            ]),
          ),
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
            Text(_register ? 'Buat akun' : 'Siap mulai bekerja?', style: T.h1),
            const SizedBox(height: 6),
            Text(
              _register ? 'Setelah mendaftar, masukkan kode undangan dari perusahaan Anda.' : 'Masuk untuk mencatat kehadiran di proyek.',
              style: T.bodyMuted,
            ),
            const SizedBox(height: 18),
            SecondaryButton(
              label: _googleLoading ? 'Menghubungkan…' : 'Lanjutkan dengan Google',
              icon: Icons.account_circle_outlined,
              fg: AppColors.text,
              onPressed: _googleLoading || _loading ? null : _google,
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Divider(color: AppColors.border)),
              Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('atau dengan email', style: T.small)),
              Expanded(child: Divider(color: AppColors.border)),
            ]),
            const SizedBox(height: 14),
            if (_register) ...[
              Text('Nama lengkap', style: T.label),
              const SizedBox(height: 6),
              TextField(controller: _name, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next, style: T.body, decoration: fieldDecoration()),
              const SizedBox(height: 14),
            ],
            Text('Email', style: T.label),
            const SizedBox(height: 6),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              style: T.body,
              decoration: fieldDecoration(suffix: Icon(Icons.mail_outline_rounded, size: 20, color: AppColors.textFaint)),
            ),
            const SizedBox(height: 14),
            Text('Password', style: T.label),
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
            if (!_register)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _forgot,
                  style: TextButton.styleFrom(foregroundColor: AppColors.primary, padding: EdgeInsets.symmetric(horizontal: 4)),
                  child: const Text('Lupa password?', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              )
            else
              const SizedBox(height: 14),
            if (_error != null) ...[
              InfoBanner(_error!, tone: Tone.danger, icon: Icons.error_outline_rounded),
              const SizedBox(height: 12),
            ] else
              const SizedBox(height: 4),
            PrimaryButton(label: _register ? 'Daftar' : 'Masuk', icon: Icons.arrow_forward_rounded, loading: _loading, onPressed: _googleLoading ? null : _submit),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _mode = _register ? _Mode.login : _Mode.register;
                  _error = null;
                }),
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                child: Text(_register ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar', style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(height: 8),
            const InfoBanner(
              'Setelah masuk, masukkan kode undangan dari admin perusahaan. Perekaman wajah dimulai otomatis setelahnya.',
              icon: Icons.qr_code_2_rounded,
            ),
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? const [Color(0xFF132D2A), Color(0xFF0E2320)] : const [Color(0xFFE6F3F1), Color(0xFFCFE6E2)],
        ),
        border: Border.all(color: AppColors.primaryLine),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _HeroPainter(dark: dark))),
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
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: dark ? const Color(0x44000000) : const Color(0x220E6B63), blurRadius: 16, offset: const Offset(0, 6))],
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
          color: AppColors.surface.withAlpha(235),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.primaryLine),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.text)),
          const SizedBox(width: 4),
          Icon(Icons.check_circle_rounded, size: 12, color: AppColors.primary),
        ]),
      );
}

class _HeroPainter extends CustomPainter {
  final bool dark;
  _HeroPainter({required this.dark});

  @override
  void paint(Canvas canvas, Size s) {
    final base = dark ? const Color(0xFF2AA89B) : const Color(0xFF0E6B63);
    final line = Paint()
      ..color = base.withAlpha(dark ? 65 : 51)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final fill = Paint()..color = base.withAlpha(dark ? 28 : 20);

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
      ..color = base.withAlpha(dark ? 95 : 77)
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
        ..color = base.withAlpha((dark ? 105 : 90) - i * 25)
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
  bool shouldRepaint(covariant _HeroPainter oldDelegate) => oldDelegate.dark != dark;
}
