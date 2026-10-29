import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/project_map.dart';
import 'leave_request_screen.dart';
import 'main_shell.dart';
import 'request_status_screen.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onOpenProfile;
  const HomeScreen({super.key, required this.onOpenProfile});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user!;
    final now = DateTime.now();
    final p = s.project;
    final pos = s.position;
    final outside = pos != null && p != null && !s.inRadius;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(Fmt.dateLong(now), style: T.small),
                const SizedBox(height: 3),
                Text('${Fmt.greeting(now)}, ${Fmt.firstName(u.name)}.', style: T.h1),
              ]),
            ),
            GestureDetector(onTap: onOpenProfile, child: AvatarInitials(u.name, size: 38)),
          ]),
          const SizedBox(height: 14),
          if (!s.isDemo && !s.online) ...[
            const InfoBanner('Tidak ada koneksi. Presensi tetap bisa dilakukan dan disimpan di perangkat.', icon: Icons.cloud_off_rounded, tone: Tone.warning),
            const SizedBox(height: 10),
          ],
          if (s.locState != LocState.ok && s.locState != LocState.checking) ...[
            InfoBanner(
              s.locState == LocState.serviceOff ? 'Layanan lokasi (GPS) mati. Aktifkan untuk melakukan presensi.' : 'Izin lokasi dibutuhkan untuk memastikan Anda berada di area proyek.',
              icon: Icons.location_off_outlined,
              tone: Tone.danger,
              action: GestureDetector(
                onTap: () async {
                  if (s.locState == LocState.denied) {
                    await s.retryLocation();
                  } else {
                    await s.openLocationSettings();
                  }
                },
                child: Text(
                  s.locState == LocState.denied ? 'Izinkan lokasi' : 'Buka pengaturan',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.red, decoration: TextDecoration.underline),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _ProjectCard(session: s),
          const SizedBox(height: 12),
          _TodayCard(session: s),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _ActionTile(
                icon: Icons.event_note_outlined,
                title: 'Ajukan Izin',
                subtitle: 'Sakit atau keperluan lain',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaveRequestScreen())),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ActionTile(
                icon: Icons.error_outline_rounded,
                title: 'Absen Darurat',
                subtitle: 'Kendala di lapangan',
                highlighted: outside && s.nextKind != null && s.leaveToday == null,
                onTap: () => startEmergency(context),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  final Session session;
  const _ProjectCard({required this.session});

  @override
  Widget build(BuildContext context) {
    final s = session;
    final p = s.project;
    final pos = s.position;
    final d = s.distance;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p?.name ?? 'Memuat proyek…', style: T.title),
              const SizedBox(height: 2),
              Text(p?.address ?? '', style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const Icon(Icons.near_me_outlined, size: 18, color: AppColors.primary),
        ]),
        const SizedBox(height: 10),
        ProjectMap(
          center: p == null ? null : LatLng(p.lat, p.lng),
          radius: p?.radius ?? 100,
          user: pos == null ? null : LatLng(pos.latitude, pos.longitude),
          userAccuracy: pos?.accuracy,
          height: 150,
        ),
        const SizedBox(height: 10),
        Row(children: [
          if (pos == null || p == null)
            const Pill('Mencari lokasi…', tone: Tone.neutral, icon: Icons.gps_not_fixed_rounded)
          else if (s.inRadius)
            const Pill('Dalam radius', tone: Tone.success, icon: Icons.check_circle_outline_rounded)
          else
            const Pill('Di luar radius', tone: Tone.warning, icon: Icons.warning_amber_rounded),
          const Spacer(),
          if (d != null) Text('${Fmt.meters(d)} dari titik', style: T.small),
        ]),
      ]),
    );
  }
}

class _TodayCard extends StatelessWidget {
  final Session session;
  const _TodayCard({required this.session});

  @override
  Widget build(BuildContext context) {
    final s = session;
    final u = s.user!;
    final t = s.today;
    final leave = s.leaveToday;
    final pendingEm = s.pendingEmergencyToday;
    final next = s.nextKind;

    Pill badge;
    if (leave != null) {
      badge = Pill(leave.type == RequestType.sakit ? 'Sakit' : 'Izin', tone: Tone.neutral);
    } else if (t?.checkOut != null) {
      badge = const Pill('Selesai', tone: Tone.success);
    } else if (t?.checkIn != null) {
      badge = const Pill('Sudah masuk', tone: Tone.success);
    } else if (pendingEm != null) {
      badge = const Pill('Ditinjau Mandor', tone: Tone.warning);
    } else {
      badge = const Pill('Belum absen', tone: Tone.info);
    }

    final reason = attendanceBlockReason(s);
    String label = next?.label ?? 'Presensi selesai';
    IconData icon = next == AttendanceKind.pulang ? Icons.logout_rounded : Icons.center_focus_weak_rounded;
    if (leave != null) {
      label = 'Anda ${leave.type == RequestType.sakit ? 'sakit' : 'izin'} hari ini';
    } else if (pendingEm != null) {
      label = 'Menunggu tinjauan Mandor';
    }

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: Text('Kehadiran hari ini', style: T.title)), badge]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _timeCol('Masuk', t?.checkIn, offline: s.isPendingOffline(s.todayKey, AttendanceKind.masuk))),
          Expanded(child: _timeCol('Pulang', t?.checkOut, offline: s.isPendingOffline(s.todayKey, AttendanceKind.pulang))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Jadwal', style: T.small),
              const SizedBox(height: 4),
              Text('${Fmt.hhmm(u.scheduleStart)}–${Fmt.hhmm(u.scheduleEnd)}', style: T.label.copyWith(fontSize: 13)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        PrimaryButton(
          label: label,
          icon: reason == null ? icon : null,
          onPressed: reason == null ? () => startAttendance(context) : null,
        ),
        if (pendingEm != null) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RequestStatusScreen(request: pendingEm))),
              child: const Text('Lihat status pengajuan', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 12.5)),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _timeCol(String label, AttendanceMark? m, {bool offline = false}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: T.small),
        const SizedBox(height: 2),
        Row(children: [
          Text(m == null ? '— —' : Fmt.time(m.time), style: T.h2.copyWith(fontSize: m == null ? 16 : 22, color: m == null ? AppColors.textFaint : AppColors.text)),
          if (offline) ...[const SizedBox(width: 4), const Icon(Icons.cloud_off_rounded, size: 13, color: AppColors.amber)],
        ]),
      ]);
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      color: highlighted ? AppColors.amberSoft : Colors.white,
      borderColor: highlighted ? AppColors.amberLine : AppColors.border,
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBox(icon,
            size: 32,
            bg: highlighted ? const Color(0xFFFBE3BA) : AppColors.primarySoft,
            fg: highlighted ? AppColors.amber : AppColors.primary),
        const SizedBox(height: 10),
        Text(title, style: T.label),
        const SizedBox(height: 2),
        Text(subtitle, style: T.tiny.copyWith(color: AppColors.textMuted)),
      ]),
    );
  }
}
