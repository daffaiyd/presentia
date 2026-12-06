import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'data/session.dart';
import 'screens/face_enroll_screen.dart';
import 'screens/invite_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'screens/security_questions_screen.dart';
import 'screens/verify_email_screen.dart';
import 'services/update_service.dart';
import 'widgets/common.dart';
import 'widgets/update_sheet.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

class PresentiaApp extends StatelessWidget {
  const PresentiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<ThemeController, ThemeMode>((t) => t.mode);
    return MaterialApp(
      title: 'Presentia',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        AppColors.setDark(dark);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.overlayStyle(dark),
          child: child ?? const SizedBox.shrink(),
        );
      },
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
    final requiredUpdate = context.select<Session, AppUpdate?>((s) => s.requiresUpdate ? s.availableUpdate : null);
    if (requiredUpdate != null) {
      if (_last == AppStage.ready) {
        WidgetsBinding.instance.addPostFrameCallback((_) => rootNavigatorKey.currentState?.popUntil((r) => r.isFirst));
      }
      _last = null;
      return KeyedSubtree(
        key: const ValueKey('update_required'),
        child: UpdateRequiredScreen(
          update: requiredUpdate,
          onRetry: () async {
            await context.read<Session>().checkForUpdate(manual: true);
          },
        ),
      );
    }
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
      AppStage.needsSecuritySetup => const SecurityQuestionsSetupScreen(),
      AppStage.needsSecurityChallenge => const SecurityChallengeScreen(),
      AppStage.needsFace => const FaceEnrollScreen(),
      AppStage.ready => const MainShell(),
    };
    return KeyedSubtree(key: ValueKey(stage), child: child);
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: const Center(child: PresentiaLogo()),
    );
  }
}

/// Akun tidak bisa dipakai untuk sementara (dinonaktifkan atau data wajah belum ditemukan di perangkat ini).
class _BlockedScreen extends StatefulWidget {
  const _BlockedScreen();
  @override
  State<_BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<_BlockedScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final s = context.watch<Session>();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PresentiaLogo(),
            const Spacer(),
            IconBox(Icons.lock_person_outlined, size: 56, bg: AppColors.amberSoft, fg: AppColors.amber),
            const SizedBox(height: 16),
            Text('Akun belum bisa dipakai', style: T.h1),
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
