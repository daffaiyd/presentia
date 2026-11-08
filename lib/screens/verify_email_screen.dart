import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/repository.dart';
import '../data/session.dart';
import '../widgets/common.dart';

/// Akun email yang belum diverifikasi. Aplikasi lanjut sendiri begitu tautan di email dibuka:
/// layar ini memeriksa berkala dan saat aplikasi kembali dibuka.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> with WidgetsBindingObserver {
  static const _cooldown = 60;

  Timer? _poll;
  Timer? _tick;
  int _wait = _cooldown; // email baru saja dikirim saat masuk atau mendaftar
  bool _checking = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCooldown();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check(silent: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali dari aplikasi email: langsung periksa.
    if (state == AppLifecycleState.resumed) _check(silent: true);
  }

  void _startCooldown() {
    _tick?.cancel();
    setState(() => _wait = _cooldown);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    _checking = true;
    if (!silent) setState(() {});
    try {
      final ok = await context.read<Session>().checkEmailVerified();
      if (!ok && !silent && mounted) showSnack(context, 'Email belum terverifikasi. Buka tautan di email Anda terlebih dahulu.');
    } on AuthFailure catch (e) {
      if (!silent && mounted) showSnack(context, e.message);
    } catch (_) {
      if (!silent && mounted) showSnack(context, 'Tidak dapat memeriksa. Periksa koneksi internet Anda.');
    } finally {
      _checking = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      await context.read<Session>().resendEmailVerification();
      if (mounted) {
        showSnack(context, 'Email verifikasi dikirim ulang.');
        _startCooldown();
      }
    } on AuthFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PresentiaLogo(),
            const Spacer(),
            const IconBox(Icons.mark_email_unread_outlined, size: 56),
            const SizedBox(height: 16),
            const Text('Verifikasi email Anda', style: T.h1),
            const SizedBox(height: 8),
            Text('Kami mengirim tautan verifikasi ke ${s.verifyEmail ?? ''}. Buka tautan itu, lalu kembali ke aplikasi.', style: T.bodyMuted),
            const SizedBox(height: 10),
            const Text('Tidak menerima email? Periksa folder spam atau promosi. Aplikasi lanjut sendiri begitu email terverifikasi.', style: T.small),
            const Spacer(),
            PrimaryButton(
              label: 'Saya sudah verifikasi',
              icon: Icons.check_rounded,
              loading: _checking,
              onPressed: () => _check(),
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: _wait > 0 ? 'Kirim ulang dalam $_wait detik' : 'Kirim ulang email',
              icon: Icons.forward_to_inbox_outlined,
              onPressed: _wait > 0 || _sending ? null : _resend,
            ),
            const SizedBox(height: 10),
            SecondaryButton(label: 'Keluar', icon: Icons.logout_rounded, onPressed: () => context.read<Session>().logout()),
          ]),
        ),
      ),
    );
  }
}
