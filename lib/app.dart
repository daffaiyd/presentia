import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'data/session.dart';
import 'screens/face_enroll_screen.dart';
import 'screens/invite_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'screens/verify_email_screen.dart';
import 'widgets/common.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

class PresentiaApp extends StatelessWidget {
  const PresentiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Presentia',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      theme: AppTheme.light(),
      home: const _RootGate(),
    );
  }
}

/// Memilih layar utama sesuai tahap sesi.
///
/// Pergantian tahap sengaja tanpa animasi: layar lama harus langsung dilepas. Dengan transisi,
/// layar lama ikut dibangun ulang setelah data sesi dikosongkan (mis. sesudah keluar) dan gagal.
class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  AppStage? _last;

  @override
  Widget build(BuildContext context) {
    final stage = context.select<Session, AppStage>((s) => s.stage);
    if (_last == AppStage.ready && stage != AppStage.ready) {
      // Tutup layar yang dibuka di atas beranda (scan, detail, dll.) milik sesi sebelumnya.
      WidgetsBinding.instance.addPostFrameCallback((_) => rootNavigatorKey.currentState?.popUntil((r) => r.isFirst));
    }
    _last = stage;
    final Widget child = switch (stage) {
      AppStage.loading => const _Splash(),
      AppStage.signedOut => const LoginScreen(),
      AppStage.needsEmailVerification => const VerifyEmailScreen(),
      AppStage.needsInvite => const InviteScreen(),
      AppStage.blocked => const _BlockedScreen(),
      AppStage.needsFace => const FaceEnrollScreen(),
      AppStage.ready => const MainShell(),
    };
    return KeyedSubtree(key: ValueKey(stage), child: child);
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: AppColors.bg,
        body: Center(child: PresentiaLogo()),
      );
}

/// Akun tidak bisa dipakai di perangkat ini untuk sementara (dinonaktifkan, perangkat lain, data wajah hilang).
class _BlockedScreen extends StatefulWidget {
  const _BlockedScreen();
  @override
  State<_BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<_BlockedScreen> {
  bool _busy = false;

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
            const IconBox(Icons.lock_person_outlined, size: 56, bg: AppColors.amberSoft, fg: AppColors.amber),
            const SizedBox(height: 16),
            const Text('Akun belum bisa dipakai', style: T.h1),
            const SizedBox(height: 8),
            Text(s.blockedReason ?? '', style: T.bodyMuted),
            const SizedBox(height: 6),
            Text('Masuk sebagai ${s.person?.email ?? ''}', style: T.small),
            const Spacer(),
            PrimaryButton(
              label: 'Coba lagi',
              icon: Icons.refresh_rounded,
              loading: _busy,
              onPressed: () async {
                setState(() => _busy = true);
                await context.read<Session>().retry();
                if (mounted) setState(() => _busy = false);
              },
            ),
            const SizedBox(height: 10),
            SecondaryButton(label: 'Keluar', icon: Icons.logout_rounded, onPressed: () => context.read<Session>().logout()),
          ]),
        ),
      ),
    );
  }
}
