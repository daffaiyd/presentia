import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/repository.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/project_map.dart';
import 'face_scan_screen.dart';
import 'request_status_screen.dart';

class EmergencyScreen extends StatefulWidget {
  final AttendanceKind kind;
  const EmergencyScreen({super.key, required this.kind});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  final _reason = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _reason.text.trim();
    if (text.length < 10) {
      setState(() => _error = 'Jelaskan alasan minimal 10 karakter.');
      return;
    }
    setState(() => _error = null);
    final s = context.read<Session>();

    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => FaceScanScreen(kind: widget.kind, verifyOnly: true)),
    );
    if (verified != true || !mounted) return;

    setState(() => _sending = true);
    try {
      final pos = await s.freshPosition();
      if (pos == null) throw AuthFailure('Lokasi belum ditemukan. Pastikan GPS aktif.');
      if (pos.isMocked) throw AuthFailure('Lokasi palsu terdeteksi. Matikan aplikasi pengubah lokasi.');
      final u = s.user!;
      final p = s.project!;
      final draft = LeaveRequest(
        id: '',
        type: RequestType.darurat,
        uid: u.uid,
        workerName: u.name,
        workerId: u.workerId,
        workerPosition: u.position,
        projectId: p.id,
        projectName: p.name,
        mandorName: u.mandorName,
        reason: text,
        status: RequestStatus.menunggu,
        createdAt: DateTime.now(),
        attendanceKind: widget.kind,
        lat: pos.latitude,
        lng: pos.longitude,
        accuracy: pos.accuracy,
        distance: s.distanceTo(pos.latitude, pos.longitude),
        radius: p.radius,
        projectLat: p.lat,
        projectLng: p.lng,
        scheduleStart: u.scheduleStart,
      );
      final r = await s.submitRequest(draft);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => RequestStatusScreen(request: r)));
    } on AuthFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Gagal mengirim pengajuan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user!;
    final p = s.project;
    final pos = s.position;
    final d = s.distance;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(title: 'Absen Darurat', subtitle: '${widget.kind.label} · ${Fmt.date(DateTime.now())}'),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
              const InfoBanner('Di luar radius proyek. Ajukan kehadiran untuk ditinjau Mandor.', icon: Icons.warning_amber_rounded, tone: Tone.warning),
              const SizedBox(height: 12),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Expanded(child: Text('Lokasi saat ini', style: T.title)),
                    if (pos != null && p != null)
                      s.inRadius ? const Pill('Dalam radius', tone: Tone.success) : const Pill('Di luar radius', tone: Tone.warning),
                  ]),
                  const SizedBox(height: 10),
                  ProjectMap(
                    center: p == null ? null : LatLng(p.lat, p.lng),
                    radius: p?.radius ?? 100,
                    user: pos == null ? null : LatLng(pos.latitude, pos.longitude),
                    userAccuracy: pos?.accuracy,
                    height: 160,
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    const Text('Jarak / Radius', style: T.small),
                    const Spacer(),
                    Text(
                      d == null || p == null ? '-' : '${Fmt.meters(d)} / ${p.radius} m',
                      style: T.label.copyWith(color: s.inRadius ? AppColors.text : AppColors.amber),
                    ),
                  ]),
                  if (pos != null) ...[
                    const SizedBox(height: 4),
                    Text('${Fmt.coord(pos.latitude)}, ${Fmt.coord(pos.longitude)} · GPS ±${pos.accuracy.round()} m', style: T.tiny),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
              const Text('Alasan Absen Darurat', style: T.label),
              const SizedBox(height: 6),
              TextField(
                controller: _reason,
                minLines: 4,
                maxLines: 6,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                style: T.body,
                decoration: fieldDecoration(error: _error),
              ),
              const SizedBox(height: 6),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const IconBox(Icons.person_outline_rounded, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${u.mandorName} · Mandor', style: T.label),
                      const SizedBox(height: 2),
                      const Text('Kehadiran ditinjau setelah dikirim', style: T.small),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              const Text('Sebelum dikirim, wajah Anda akan diverifikasi terlebih dahulu.', style: T.tiny),
            ]),
          ),
          BottomActions(children: [
            PrimaryButton(
              label: 'Kirim Pengajuan',
              icon: Icons.send_rounded,
              loading: _sending,
              onPressed: pos == null || p == null ? null : _submit,
            ),
          ]),
        ]),
      ),
    );
  }
}
