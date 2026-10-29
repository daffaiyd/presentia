import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'history_detail_screens.dart';

class RequestStatusScreen extends StatelessWidget {
  final LeaveRequest request;
  const RequestStatusScreen({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final s = context.read<Session>();
    return StreamBuilder<LeaveRequest?>(
      stream: s.repo!.watchRequest(request.id),
      initialData: request,
      builder: (context, snap) {
        final r = snap.data ?? request;
        return _content(context, r);
      },
    );
  }

  Widget _content(BuildContext context, LeaveRequest r) {
    final darurat = r.type == RequestType.darurat;
    void home() => Navigator.of(context).popUntil((x) => x.isFirst);

    final (IconData icon, String title, String subtitle) = switch (r.status) {
      RequestStatus.menunggu => darurat
          ? (Icons.schedule_rounded, 'Menunggu persetujuan', 'Mandor akan meninjau lokasi dan alasan Anda')
          : (Icons.description_outlined, 'Pengajuan terkirim', 'Pengajuan ${r.type == RequestType.sakit ? 'Sakit' : 'Izin'} Anda akan ditinjau Mandor.'),
      RequestStatus.disetujui => (Icons.task_alt_rounded, 'Pengajuan disetujui', darurat ? '${r.attendanceKind?.label ?? 'Kehadiran'} Anda sudah dicatat.' : 'Pengajuan Anda telah disetujui Mandor.'),
      RequestStatus.ditolak => (Icons.highlight_off_rounded, 'Pengajuan ditolak', 'Hubungi Mandor untuk informasi lebih lanjut.'),
    };

    final String note;
    if (r.status == RequestStatus.menunggu) {
      note = darurat
          ? 'Kehadiran belum tercatat. Pantau keputusan di Riwayat > Absen Darurat.'
          : 'Pantau keputusan pengajuan di Riwayat > ${r.type == RequestType.sakit ? 'Sakit' : 'Izin'}.';
    } else {
      note = 'Diputuskan oleh ${r.reviewedByName ?? r.mandorName}${r.reviewedAt != null ? ' pada ${Fmt.dateShort(r.reviewedAt!)}, ${Fmt.timeWib(r.reviewedAt!)}' : ''}.';
    }

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(title: 'Status pengajuan', onLeading: home),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: r.status == RequestStatus.ditolak ? AppColors.redSoft : AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                      child: Icon(icon, color: r.status == RequestStatus.ditolak ? AppColors.red : AppColors.primary, size: 26),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Center(child: Text(title, style: T.h2, textAlign: TextAlign.center)),
              const SizedBox(height: 6),
              Center(child: Text(subtitle, style: T.bodyMuted, textAlign: TextAlign.center)),
              const SizedBox(height: 18),
              AppCard(
                child: Column(children: [
                  Row(children: [Expanded(child: Text(r.title, style: T.title)), Pill.status(r.status.label)]),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: AppColors.divider),
                  const SizedBox(height: 6),
                  KV('Pekerja', r.workerName),
                  if (darurat) ...[
                    KV('Tanggal', Fmt.date(r.createdAt)),
                    KV('Diajukan', Fmt.timeWib(r.createdAt)),
                    KV('Proyek', r.projectName),
                    KV('Jarak', '${Fmt.meters(r.distance ?? 0)} · Di luar radius'),
                  ] else ...[
                    KV(r.type == RequestType.sakit ? 'Tanggal sakit' : 'Tanggal izin', _range(r)),
                    KV('Diajukan', Fmt.date(r.createdAt)),
                    KV('Proyek', r.projectName),
                    KV('Durasi', '${r.days} hari'),
                  ],
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: AppColors.divider),
                  const SizedBox(height: 10),
                  Row(children: [
                    const Icon(Icons.person_outline_rounded, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Ditinjau oleh ${r.mandorName} · Mandor', style: T.small.copyWith(color: AppColors.text))),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              InfoBanner(
                note,
                icon: r.status == RequestStatus.menunggu && darurat ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
                tone: r.status == RequestStatus.menunggu && darurat ? Tone.warning : (r.status == RequestStatus.ditolak ? Tone.danger : Tone.info),
              ),
            ]),
          ),
          BottomActions(children: [
            PrimaryButton(label: 'Kembali ke Beranda', onPressed: home),
            SecondaryButton(
              label: 'Lihat Pengajuan',
              onPressed: () {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => RequestListScreen(type: r.type, month: DateTime(r.refDate.year, r.refDate.month))),
                  (x) => x.isFirst,
                );
              },
            ),
          ]),
        ]),
      ),
    );
  }

  static String _range(LeaveRequest r) {
    if (r.startDate == null) return '-';
    if (r.endDate == null || Fmt.sameDay(r.startDate!, r.endDate!)) return Fmt.date(r.startDate!);
    return '${Fmt.dayMonthShort(r.startDate!)} – ${Fmt.dateShort(r.endDate!)}';
  }
}
