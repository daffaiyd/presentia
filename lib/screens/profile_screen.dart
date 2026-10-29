import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../widgets/common.dart';
import 'manager_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Data wajah tetap tersimpan di perangkat ini. Anda dapat masuk kembali dengan ID dan password yang sama.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar', style: TextStyle(color: AppColors.red))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final s = context.read<Session>();
    if (s.pending.isNotEmpty && !s.isDemo) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Ada presensi belum terkirim'),
          content: Text('${s.pending.length} catatan presensi offline belum tersinkron. Catatan tetap tersimpan dan dikirim saat Anda masuk kembali.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tetap keluar', style: TextStyle(color: AppColors.red))),
          ],
        ),
      );
      if (go != true || !context.mounted) return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    await s.logout();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user!;
    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 20), children: [
        const Text('Profil', style: T.h1),
        const SizedBox(height: 16),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AvatarInitials(u.name, size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u.name, style: T.h3),
                  const SizedBox(height: 2),
                  Text('${u.workerId} · ${u.position}', style: T.small),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Pill(u.status == 'aktif' ? '${u.roleLabel} aktif' : u.roleLabel, tone: Tone.success, icon: Icons.verified_rounded),
              if (s.isDemo) ...[const SizedBox(width: 6), const Pill('Akun demo · data lokal', tone: Tone.neutral)],
            ]),
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: 6),
            KV('Nomor HP', u.phone),
            KV('Perusahaan', u.company),
            KV('Proyek', s.project?.name ?? '-'),
            KV('Mandor', u.mandorName),
            KV('Jadwal kerja', '${Fmt.hhmm(u.scheduleStart)}–${Fmt.hhmm(u.scheduleEnd)} WIB'),
          ]),
        ),
        if (u.isManager) ...[
          const SizedBox(height: 18),
          Text('PENGELOLAAN PROYEK', style: T.tiny.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          AppCard(
            color: AppColors.primaryTint,
            borderColor: AppColors.primaryLine,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ManagerScreen())),
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const IconBox(Icons.admin_panel_settings_outlined, size: 36, bg: Colors.white),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Mode Mandor & Admin', style: T.label),
                  SizedBox(height: 2),
                  Text('Lokasi proyek dan persetujuan', style: T.small),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ]),
          ),
          const SizedBox(height: 6),
          const Text('Hanya untuk akun dengan akses pengelola proyek.', style: T.tiny),
        ],
        const SizedBox(height: 18),
        const Text('Perubahan data pekerja dapat diajukan melalui admin proyek.', style: T.small),
        const SizedBox(height: 14),
        SecondaryButton(
          label: 'Keluar',
          icon: Icons.logout_rounded,
          fg: AppColors.red,
          bg: AppColors.redSoft,
          border: AppColors.redLine,
          onPressed: () => _logout(context),
        ),
        const SizedBox(height: 16),
        const Center(child: Text('Presentia · Versi 1.0.0', style: T.tiny)),
      ]),
    );
  }
}
