import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';

class AttendanceSuccessScreen extends StatelessWidget {
  final AttendanceKind kind;
  final AttendanceMark mark;
  final bool offline;
  const AttendanceSuccessScreen({super.key, required this.kind, required this.mark, required this.offline});

  @override
  Widget build(BuildContext context) {
    final s = context.read<Session>();
    final u = s.user!;
    final p = s.project;
    final masuk = kind == AttendanceKind.masuk;
    void home() => Navigator.of(context).popUntil((r) => r.isFirst);

    final Pill badge;
    if (masuk) {
      badge = mark.lateMinutes > 0 ? Pill('Telat ${mark.lateMinutes} menit', tone: Tone.warning) : const Pill('Tepat waktu', tone: Tone.success);
    } else {
      badge = mark.earlyMinutes > 0 ? Pill('Lebih awal ${mark.earlyMinutes} menit', tone: Tone.warning) : const Pill('Sesuai jadwal', tone: Tone.success);
    }

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(title: 'Kehadiran', onLeading: home),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
                  child: Center(
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.done_all_rounded, color: AppColors.primary, size: 26),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Text(masuk ? 'Selamat bekerja, ${Fmt.firstName(u.name)}!' : 'Terima kasih, ${Fmt.firstName(u.name)}!',
                    style: T.h2, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 6),
              Center(child: Text('${kind.label} Anda sudah tercatat.', style: T.bodyMuted)),
              const SizedBox(height: 18),
              AppCard(
                child: Column(children: [
                  Row(children: [Expanded(child: Text(kind.label, style: T.title)), badge]),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: AppColors.divider),
                  const SizedBox(height: 6),
                  KV('Pekerja', u.name),
                  KV('Tanggal', Fmt.date(mark.time)),
                  KV(masuk ? 'Waktu masuk' : 'Waktu pulang', Fmt.timeWib(mark.time)),
                  KV('Proyek', p?.name ?? '-'),
                  KV('Jarak dari titik', '${Fmt.meters(mark.distance)} · Dalam radius'),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: AppColors.divider),
                  const SizedBox(height: 10),
                  Row(children: const [
                    Icon(Icons.verified_user_outlined, size: 16, color: AppColors.primary),
                    SizedBox(width: 8),
                    Text('Wajah dan lokasi terverifikasi', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primary)),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              if (offline) ...[
                const InfoBanner(
                  'Koneksi terputus. Catatan disimpan di perangkat dan dikirim otomatis saat koneksi tersedia. Pantau di Riwayat > Presensi Offline.',
                  icon: Icons.cloud_off_rounded,
                  tone: Tone.warning,
                ),
                const SizedBox(height: 10),
              ],
              InfoBanner(
                masuk
                    ? 'Jadwal pulang ${Fmt.hhmm(u.scheduleEnd)} WIB. Gunakan Absen Pulang saat pekerjaan selesai.'
                    : 'Presensi hari ini lengkap. Hati-hati di jalan.',
                icon: Icons.schedule_rounded,
              ),
            ]),
          ),
          BottomActions(children: [PrimaryButton(label: 'Kembali ke Beranda', onPressed: home)]),
        ]),
      ),
    );
  }
}
