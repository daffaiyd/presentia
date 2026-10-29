import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'history_detail_screens.dart';

Future<DateTime?> pickMonth(BuildContext context, DateTime current) {
  final now = DateTime.now();
  final months = [for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i)];
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 18, 20, 8), child: Align(alignment: Alignment.centerLeft, child: Text('Pilih bulan', style: T.h3))),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final m in months)
                ListTile(
                  title: Text(Fmt.monthYear(m), style: T.title),
                  trailing: (m.year == current.year && m.month == current.month)
                      ? const Icon(Icons.check_rounded, color: AppColors.primary)
                      : null,
                  onTap: () => Navigator.pop(c, m),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class MonthButton extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  const MonthButton({super.key, required this.month, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          final m = await pickMonth(context, month);
          if (m != null) onChanged(m);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(Fmt.monthYear(month), style: T.label),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textMuted),
          ]),
        ),
      );
}

bool inMonth(DateTime d, DateTime month) => d.year == month.year && d.month == month.month;

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Stream<List<AttendanceDay>>? _stream;
  String? _streamKey;

  Stream<List<AttendanceDay>> _monthStream(Session s) {
    final key = '${s.user!.uid}_${Fmt.monthKey(_month)}';
    if (_stream == null || _streamKey != key) {
      _streamKey = key;
      _stream = s.repo!.watchMonth(s.user!.uid, Fmt.monthKey(_month));
    }
    return _stream!;
  }

  void _open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final reqs = s.myRequests.where((r) => inMonth(r.refDate, _month)).toList();
    final izin = reqs.where((r) => r.type == RequestType.izin).toList();
    final sakit = reqs.where((r) => r.type == RequestType.sakit).toList();
    final darurat = reqs.where((r) => r.type == RequestType.darurat).toList();
    int waiting(List<LeaveRequest> l) => l.where((r) => r.status == RequestStatus.menunggu).length;
    int approved(List<LeaveRequest> l) => l.where((r) => r.status == RequestStatus.disetujui).length;

    return SafeArea(
      bottom: false,
      child: StreamBuilder<List<AttendanceDay>>(
        stream: _monthStream(s),
        builder: (context, snap) {
          final days = [...(snap.data ?? const <AttendanceDay>[])];
          // gabungkan catatan offline yang belum terkirim
          for (final r in s.pending.where((r) => r.date.startsWith(Fmt.monthKey(_month)))) {
            final i = days.indexWhere((d) => d.date == r.date);
            if (i >= 0) {
              days[i] = days[i].merge(r.kind, r.mark);
            } else {
              days.add(AttendanceDay(uid: r.uid, projectId: r.projectId, date: r.date).merge(r.kind, r.mark));
            }
          }
          final late = days.where((d) => (d.checkIn?.lateMinutes ?? 0) > 0).toList();
          final lateTotal = late.fold<int>(0, (a, d) => a + d.checkIn!.lateMinutes);

          return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 20), children: [
            Row(children: [
              const Expanded(child: Text('Riwayat', style: T.h1)),
              MonthButton(month: _month, onChanged: (m) => setState(() => _month = m)),
            ]),
            const SizedBox(height: 14),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('Grafik Kehadiran', style: T.title)),
                  const Icon(Icons.bar_chart_rounded, size: 18, color: AppColors.primary),
                ]),
                const SizedBox(height: 2),
                Text(_rangeLabel(), style: T.small),
                const SizedBox(height: 12),
                AttendanceChart(month: _month, days: days),
              ]),
            ),
            const SizedBox(height: 16),
            const Text('Ringkasan bulan ini', style: T.title),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: _SummaryTile(
                  icon: Icons.event_note_outlined,
                  label: 'Izin',
                  value: izin.length,
                  sub: '${waiting(izin)} menunggu',
                  onTap: () => _open(RequestListScreen(type: RequestType.izin, month: _month)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryTile(
                  icon: Icons.medical_services_outlined,
                  label: 'Sakit',
                  value: sakit.length,
                  sub: '${approved(sakit)} disetujui',
                  onTap: () => _open(RequestListScreen(type: RequestType.sakit, month: _month)),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: _SummaryTile(
                  icon: Icons.timer_outlined,
                  label: 'Telat',
                  value: late.length,
                  sub: 'Total $lateTotal menit',
                  onTap: () => _open(LateListScreen(month: _month)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryTile(
                  icon: Icons.error_outline_rounded,
                  label: 'Absen Darurat',
                  value: darurat.length,
                  sub: '${waiting(darurat)} menunggu',
                  onTap: () => _open(RequestListScreen(type: RequestType.darurat, month: _month)),
                ),
              ),
            ]),
            if (!s.isDemo) ...[
              const SizedBox(height: 10),
              AppCard(
                color: AppColors.primaryTint,
                borderColor: AppColors.primaryLine,
                onTap: () => _open(const OfflineListScreen()),
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const IconBox(Icons.cloud_off_rounded, size: 34, bg: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Presensi Offline', style: T.label),
                      const SizedBox(height: 2),
                      Text(
                        s.pending.isEmpty ? 'Semua catatan sudah tersinkron' : '${s.pending.length} catatan belum tersinkron',
                        style: T.small,
                      ),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                ]),
              ),
            ],
          ]);
        },
      ),
    );
  }

  String _rangeLabel() {
    final now = DateTime.now();
    final last = inMonth(now, _month) ? now.day : DateTime(_month.year, _month.month + 1, 0).day;
    return '1–$last ${Fmt.months[_month.month - 1]} · Hari kerja';
  }
}

class _SummaryTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  final String sub;
  final VoidCallback onTap;
  const _SummaryTile({required this.icon, required this.label, required this.value, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBox(icon, size: 30),
            const Spacer(),
            Text('$value', style: T.h2),
          ]),
          const SizedBox(height: 10),
          Text(label, style: T.label),
          const SizedBox(height: 1),
          Text(sub, style: T.tiny.copyWith(color: AppColors.textMuted)),
        ]),
      );
}

/// Grafik batang bertumpuk per minggu: tepat waktu vs terlambat.
class AttendanceChart extends StatelessWidget {
  final DateTime month;
  final List<AttendanceDay> days;
  const AttendanceChart({super.key, required this.month, required this.days});

  @override
  Widget build(BuildContext context) {
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final buckets = <(String, int, int)>[];
    for (var start = 1; start <= lastDay; start += 7) {
      final end = math.min(start + 6, lastDay);
      var onTime = 0, late = 0;
      for (final d in days) {
        final ci = d.checkIn;
        if (ci == null) continue;
        final day = d.day.day;
        if (day >= start && day <= end) {
          if (ci.lateMinutes > 0) {
            late++;
          } else {
            onTime++;
          }
        }
      }
      buckets.add(('$start–$end', onTime, late));
    }
    final maxTotal = buckets.fold<int>(0, (m, b) => math.max(m, b.$2 + b.$3));
    final top = math.max(5, maxTotal);
    const chartH = 120.0;

    return Column(children: [
      SizedBox(
        height: chartH + 40,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          SizedBox(
            width: 18,
            height: chartH + 40,
            child: Stack(children: [
              for (final v in [0, top ~/ 2, top])
                Positioned(
                  left: 0,
                  bottom: 20 + chartH * v / top - 6,
                  child: Text('$v', style: T.tiny.copyWith(fontSize: 10)),
                ),
            ]),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Stack(children: [
              for (final v in [0, top ~/ 2, top])
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 20 + chartH * v / top,
                  child: Container(height: 1, color: AppColors.divider),
                ),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final b in buckets)
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      if (b.$2 + b.$3 > 0) Text('${b.$2 + b.$3}', style: T.tiny.copyWith(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.text)),
                      const SizedBox(height: 3),
                      Container(
                        width: 24,
                        height: chartH * (b.$2 + b.$3) / top,
                        clipBehavior: Clip.antiAlias,
                        decoration: const BoxDecoration(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
                        child: Column(children: [
                          Container(height: chartH * b.$3 / top, color: AppColors.amberBar),
                          Container(height: chartH * b.$2 / top, color: AppColors.primary),
                        ]),
                      ),
                      SizedBox(height: 20, child: Center(child: Text(b.$1, style: T.tiny.copyWith(fontSize: 10)))),
                    ]),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Row(children: [
        _legend(AppColors.primary, 'Tepat waktu'),
        const SizedBox(width: 14),
        _legend(AppColors.amberBar, 'Terlambat'),
      ]),
    ]);
  }

  Widget _legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 5),
        Text(t, style: T.tiny.copyWith(color: AppColors.textMuted)),
      ]);
}
