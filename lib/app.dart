import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'data/session.dart';
import 'screens/face_enroll_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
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

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final stage = context.select<Session, AppStage>((s) => s.stage);
    final Widget child = switch (stage) {
      AppStage.loading => const _Splash(),
      AppStage.loggedOut => const LoginScreen(),
      AppStage.needsFace => const FaceEnrollScreen(),
      AppStage.ready => const MainShell(),
    };
    return AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: KeyedSubtree(key: ValueKey(stage), child: child));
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
