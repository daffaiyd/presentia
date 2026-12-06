import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../services/face_vault.dart';
import '../widgets/common.dart';
import '../widgets/update_sheet.dart';
import 'approvals_screen.dart';
import 'crew_screen.dart';
import 'employment_history_screen.dart';
import 'face_enroll_screen.dart';
import 'security_questions_screen.dart';
import 'team_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Data wajah tetap tersimpan di perangkat ini. Anda dapat masuk kembali dengan akun yang sama.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Keluar', style: TextStyle(color: AppColors.red))),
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
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Tetap keluar', style: TextStyle(color: AppColors.red))),
          ],
        ),
      );
      if (go != true || !context.mounted) return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    await s.logout();
  }

  Future<void> _updateFace(BuildContext context) async {
    final s = context.read<Session>();
    final vault = await s.loadMyVault();
    if (!context.mounted) return;
    if (vault == null || vault.slots.length != 3) {
      showSnack(context, 'Data keamanan belum tersedia. Minta admin mereset wajah untuk mengatur ulang.');
      return;
    }
    final unlocked = await Navigator.of(context).push<UnlockedVault>(
      MaterialPageRoute(
        builder: (_) => SecurityChallengeScreen(
          vault: vault,
          title: 'Verifikasi keamanan',
          subtitle: 'Perbarui data wajah',
          description: 'Pilih 1 dari 10 pertanyaan yang pernah Anda atur, lalu masukkan jawabannya untuk merekam ulang wajah Anda.',
        ),
      ),
    );
    if (unlocked == null || !context.mounted) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FaceEnrollScreen(
          isUpdate: true,
          onComplete: (tpl) => s.updateFaceWithUnlocked(unlocked, tpl),
        ),
      ),
    );
    if (ok == true && context.mounted) {
      showSnack(context, 'Data wajah berhasil diperbarui.');
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final s = context.watch<Session>();
    final theme = context.watch<ThemeController>();
    final e = s.employee;
    final projects = s.myProjects.map((p) => p.name).join(', ');
    final days = (e?.workDays ?? const []).map((d) => Fmt.daysShort[d - 1]).join(', ');
    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 20), children: [
        Text('Profil', style: T.h1),
        const SizedBox(height: 16),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AvatarInitials(e?.name ?? s.person?.name ?? '', size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e?.name ?? s.person?.name ?? '', style: T.h3),
                  const SizedBox(height: 2),
                  Text([e?.employeeNo, e?.position].where((x) => x != null && x.isNotEmpty).join(' · '), style: T.small),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(e?.isActive == true ? 'Karyawan aktif' : 'Nonaktif', tone: Tone.success, icon: Icons.verified_rounded),
              if (s.isSupervisor) const Pill('Atasan', tone: Tone.info, icon: Icons.supervisor_account_outlined),
              if (s.isMandor) const Pill('Mandor', tone: Tone.info, icon: Icons.engineering_outlined),
              if (s.isDemo) const Pill('Akun demo · data lokal', tone: Tone.neutral),
            ]),
            const SizedBox(height: 10),
            Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: 6),
            KV('Perusahaan', s.company?.name ?? s.person?.employment?.companyName ?? '-'),
            KV('Lokasi kerja', projects.isEmpty ? '-' : projects),
            KV('Atasan', e?.supervisorName ?? 'Admin perusahaan'),
            KV('Presensi', e == null ? '-' : e.policy.label),
            if (e != null && e.policy != AttendancePolicy.none) ...[
              KV('Jadwal kerja', '${Fmt.hhmm(e.scheduleStart)}–${Fmt.hhmm(e.scheduleEnd)} WIB'),
              KV('Hari kerja', days.isEmpty ? '-' : days),
            ],
            KV('Akun', s.person?.email ?? '-'),
          ]),
        ),
        if (s.isSupervisor) ...[
          const SizedBox(height: 18),
          Text('SEBAGAI ATASAN', style: T.tiny.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          _LinkCard(
            icon: Icons.fact_check_outlined,
            title: 'Persetujuan',
            subtitle: s.pendingApprovals > 0 ? '${s.pendingApprovals} pengajuan menunggu keputusan Anda' : 'Izin, sakit, absen darurat dan lembur tim',
            badge: s.pendingApprovals,
            highlighted: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ApprovalsScreen())),
          ),
          const SizedBox(height: 8),
          _LinkCard(
            icon: Icons.groups_2_outlined,
            title: 'Tim saya',
            subtitle: '${s.team.length} anggota · kehadiran hari ini',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TeamScreen())),
          ),
        ],
        if (s.isMandor) ...[
          const SizedBox(height: 18),
          Text('SEBAGAI MANDOR', style: T.tiny.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          _LinkCard(
            icon: Icons.groups_outlined,
            title: 'Kru Saya',
            subtitle: 'Absensi harian tukang, kenek dan laden',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CrewScreen())),
          ),
        ],
        const SizedBox(height: 18),
        Text('TAMPILAN', style: T.tiny.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.textMuted)),
        const SizedBox(height: 8),
        _ThemeCard(mode: theme.mode, onChanged: theme.setMode),
        const SizedBox(height: 12),
        if (!s.isDemo && e?.faceRegistered == true) ...[
          _LinkCard(
            icon: Icons.face_retouching_natural_rounded,
            title: 'Perbarui data wajah',
            subtitle: 'Rekam ulang wajah dengan verifikasi pertanyaan keamanan',
            onTap: () => _updateFace(context),
          ),
          const SizedBox(height: 8),
        ],
        _LinkCard(
          icon: Icons.history_rounded,
          title: 'Riwayat pekerjaan',
          subtitle: 'Perusahaan sebelumnya dan riwayat presensinya',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EmploymentHistoryScreen())),
        ),
        const SizedBox(height: 8),
        _LinkCard(
          icon: Icons.system_update_rounded,
          title: s.availableUpdate != null ? 'Pembaruan tersedia (v${s.availableUpdate!.latestVersion})' : 'Periksa pembaruan',
          subtitle: s.checkingUpdate
              ? 'Memeriksa versi terbaru…'
              : (s.availableUpdate != null
                  ? 'Ketuk untuk melihat perubahan dan mengunduh'
                  : (s.appVersion.isEmpty ? 'Periksa versi terbaru aplikasi' : 'Versi terpasang ${s.appVersion}')),
          highlighted: s.availableUpdate != null,
          onTap: () async {
            if (s.availableUpdate != null) {
              await showUpdateSheet(context, s.availableUpdate!, onDismissed: () => s.dismissUpdatePopup());
              return;
            }
            if (s.checkingUpdate) return;
            final res = await s.checkForUpdate(manual: true);
            if (!context.mounted) return;
            if (res.failed) {
              showSnack(context, 'Gagal memeriksa pembaruan. Periksa koneksi internet.');
            } else if (res.update != null) {
              await showUpdateSheet(context, res.update!, onDismissed: () => s.dismissUpdatePopup());
            } else {
              showSnack(context, s.appVersion.isEmpty ? 'Aplikasi sudah versi terbaru.' : 'Aplikasi sudah versi terbaru (${s.appVersion}).');
            }
          },
        ),
        const SizedBox(height: 14),
        Text('Perubahan data karyawan dapat diajukan melalui admin perusahaan.', style: T.small),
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
        Center(child: Text(s.appVersion.isEmpty ? 'Presentia' : 'Presentia · Versi ${s.appVersion}', style: T.tiny)),
      ]),
    );
  }
}

class _LinkCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int badge;
  final bool highlighted;
  const _LinkCard({required this.icon, required this.title, required this.subtitle, required this.onTap, this.badge = 0, this.highlighted = false});

  @override
  Widget build(BuildContext context) => AppCard(
        color: highlighted ? AppColors.primaryTint : AppColors.surface,
        borderColor: highlighted ? AppColors.primaryLine : AppColors.border,
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          IconBox(icon, size: 36, bg: highlighted ? AppColors.surface : AppColors.primarySoft),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: T.label),
              const SizedBox(height: 2),
              Text(subtitle, style: T.small),
            ]),
          ),
          if (badge > 0) ...[Pill('$badge', tone: Tone.warning), const SizedBox(width: 4)],
          Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ]),
      );
}

class _ThemeCard extends StatelessWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;
  const _ThemeCard({required this.mode, required this.onChanged});

  static const _options = [
    (ThemeMode.system, Icons.brightness_auto_rounded, 'Sistem'),
    (ThemeMode.light, Icons.light_mode_outlined, 'Terang'),
    (ThemeMode.dark, Icons.dark_mode_outlined, 'Gelap'),
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBox(Icons.contrast_rounded, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tema aplikasi', style: T.label),
              const SizedBox(height: 2),
              Text('Default mengikuti pengaturan perangkat', style: T.small),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < _options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _ThemeOption(
                icon: _options[i].$2,
                label: _options[i].$3,
                selected: mode == _options[i].$1,
                onTap: () => onChanged(_options[i].$1),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeOption({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primarySoft : AppColors.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 15, color: selected ? AppColors.primary : AppColors.textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.textMuted,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
