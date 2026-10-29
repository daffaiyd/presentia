import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'emergency_screen.dart';
import 'face_scan_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'request_status_screen.dart';

/// Alasan tombol presensi tidak dapat dipakai saat ini (null = boleh).
String? attendanceBlockReason(Session s) {
  if (s.leaveToday != null) return 'Anda tercatat ${s.leaveToday!.title.toLowerCase()} hari ini.';
  if (s.nextKind == null) return 'Presensi hari ini sudah lengkap.';
  if (s.pendingEmergencyToday != null) return 'Absen Darurat Anda sedang ditinjau Mandor.';
  if (s.locState != LocState.ok) return 'Aktifkan izin lokasi untuk melakukan presensi.';
  if (s.position == null || s.project == null) return 'Sedang mencari lokasi Anda…';
  if (!s.inRadius) return 'Anda di luar radius proyek. Gunakan Absen Darurat bila ada kendala.';
  return null;
}

void startAttendance(BuildContext context) {
  final s = context.read<Session>();
  final reason = attendanceBlockReason(s);
  if (reason != null) {
    showSnack(context, reason);
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => FaceScanScreen(kind: s.nextKind!)));
}

void startEmergency(BuildContext context) {
  final s = context.read<Session>();
  final pending = s.pendingEmergencyToday;
  if (pending != null) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RequestStatusScreen(request: pending)));
    return;
  }
  if (s.leaveToday != null) {
    showSnack(context, 'Anda tercatat ${s.leaveToday!.title.toLowerCase()} hari ini.');
    return;
  }
  final kind = s.nextKind;
  if (kind == null) {
    showSnack(context, 'Presensi hari ini sudah lengkap.');
    return;
  }
  if (s.locState != LocState.ok || s.position == null) {
    showSnack(context, 'Lokasi Anda dibutuhkan untuk Absen Darurat.');
    return;
  }
  if (s.inRadius) {
    showSnack(context, 'Anda berada dalam radius proyek. Gunakan ${kind.label} biasa.');
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => EmergencyScreen(kind: kind)));
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _tab = 0; // 0 beranda, 2 riwayat, 3 profil (1 = aksi scan)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<Session>().onResume();
  }

  void _select(int i) {
    if (i == 1) {
      startAttendance(context);
      return;
    }
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final index = switch (_tab) { 2 => 1, 3 => 2, _ => 0 };
    return Scaffold(
      body: IndexedStack(index: index, children: [
        HomeScreen(onOpenProfile: () => setState(() => _tab = 3)),
        const HistoryScreen(),
        const ProfileScreen(),
      ]),
      bottomNavigationBar: _BottomBar(current: _tab, onTap: _select),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int current;
  final ValueChanged<int> onTap;
  const _BottomBar({required this.current, required this.onTap});

  static const _icons = [
    (Icons.home_outlined, Icons.home_rounded, 'Beranda'),
    (Icons.center_focus_weak_rounded, Icons.center_focus_strong_rounded, 'Scan'),
    (Icons.insert_chart_outlined_rounded, Icons.insert_chart_rounded, 'Riwayat'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: AppColors.border))),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      height: 62 + MediaQuery.of(context).padding.bottom,
      child: Row(children: [
        for (var i = 0; i < _icons.length; i++)
          Expanded(
            child: Semantics(
              label: _icons[i].$3,
              button: true,
              child: InkWell(
                onTap: () => onTap(i),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 48,
                    height: 34,
                    decoration: BoxDecoration(
                      color: current == i ? AppColors.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      current == i ? _icons[i].$2 : _icons[i].$1,
                      size: 22,
                      color: current == i ? AppColors.primary : AppColors.textFaint,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

extension AttendanceKindLabel on AttendanceKind {
  String get short => this == AttendanceKind.masuk ? 'Masuk' : 'Pulang';
}
