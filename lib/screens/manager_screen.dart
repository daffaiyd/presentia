import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/project_map.dart';
import 'review_request_screen.dart';

/// Mode Mandor & Admin: kalibrasi titik & radius proyek serta peninjauan pengajuan.
class ManagerScreen extends StatefulWidget {
  const ManagerScreen({super.key});

  @override
  State<ManagerScreen> createState() => _ManagerScreenState();
}

class _ManagerScreenState extends State<ManagerScreen> {
  final _map = MapController();
  StreamSubscription? _mapSub;
  LatLng? _center;
  double? _radius;
  bool _saving = false;
  bool _dirty = false;
  Stream<List<LeaveRequest>>? _requests;

  @override
  void initState() {
    super.initState();
    final s = context.read<Session>();
    _requests = s.repo!.watchProjectRequests(s.user!.projectId);
  }

  @override
  void dispose() {
    _mapSub?.cancel();
    super.dispose();
  }

  void _onMapReady() {
    _mapSub = _map.mapEventStream.listen((e) {
      if (e is MapEventMove || e is MapEventMoveEnd || e is MapEventFlingAnimation || e is MapEventDoubleTapZoom) {
        setState(() {
          _center = e.camera.center;
          _dirty = true;
        });
      }
    });
  }

  Future<void> _save() async {
    final s = context.read<Session>();
    final c = _center ?? (s.project == null ? null : LatLng(s.project!.lat, s.project!.lng));
    if (c == null) return;
    setState(() => _saving = true);
    try {
      await s.updateProjectLocation(c.latitude, c.longitude, (_radius ?? s.project!.radius.toDouble()).round());
      if (!mounted) return;
      setState(() => _dirty = false);
      showSnack(context, 'Lokasi dan radius proyek disimpan.');
    } catch (_) {
      if (mounted) showSnack(context, 'Gagal menyimpan. Periksa koneksi lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final p = s.project;
    final u = s.user!;
    final radius = _radius ?? p?.radius.toDouble() ?? 100;
    final center = s.isDemo ? (p == null ? null : LatLng(p.lat, p.lng)) : (_center ?? (p == null ? null : LatLng(p.lat, p.lng)));

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(title: 'Mode Mandor & Admin', subtitle: p?.name ?? '', back: true),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: [
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Kalibrasi lokasi', style: T.title),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      height: 200,
                      child: center == null
                          ? Container(color: AppColors.divider, alignment: Alignment.center, child: const CircularProgressIndicator(strokeWidth: 2))
                          : Stack(children: [
                              FlutterMap(
                                mapController: _map,
                                options: MapOptions(
                                  initialCameraFit: CameraFit.bounds(
                                    bounds: LatLngBounds.fromPoints(circleBounds(center, radius)),
                                    padding: const EdgeInsets.all(24),
                                  ),
                                  minZoom: 3,
                                  maxZoom: 19,
                                  backgroundColor: const Color(0xFFF2F3F1),
                                  interactionOptions: InteractionOptions(
                                    flags: s.isDemo
                                        ? (InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom)
                                        : (InteractiveFlag.pinchZoom | InteractiveFlag.drag | InteractiveFlag.doubleTapZoom),
                                  ),
                                  onMapReady: _onMapReady,
                                  onTap: s.isDemo ? null : (_, latlng) => _map.move(latlng, _map.camera.zoom),
                                ),
                                children: [
                                  mapTiles(),
                                  CircleLayer(circles: [
                                    CircleMarker(
                                      point: center,
                                      radius: radius,
                                      useRadiusInMeter: true,
                                      color: const Color(0x260E6B63),
                                      borderColor: const Color(0xAA0E6B63),
                                      borderStrokeWidth: 1.6,
                                    ),
                                  ]),
                                  if (s.position != null)
                                    MarkerLayer(markers: [
                                      Marker(point: LatLng(s.position!.latitude, s.position!.longitude), width: 22, height: 22, child: const UserDot()),
                                    ]),
                                  mapAttribution(),
                                ],
                              ),
                              // pin tetap di tengah; geser peta untuk menempatkan titik pusat
                              IgnorePointer(
                                child: Center(
                                  child: Transform.translate(
                                    offset: const Offset(0, -14),
                                    child: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 3),
                                        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6)],
                                      ),
                                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 16),
                                    ),
                                  ),
                                ),
                              ),
                              IgnorePointer(
                                child: Center(
                                  child: Transform.translate(
                                    offset: const Offset(0, 16),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.primaryLine)),
                                      child: Text('Radius ${radius.round()} m', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.primary)),
                                    ),
                                  ),
                                ),
                              ),
                              if (!s.isDemo && s.position != null)
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: MapIconButton(
                                    icon: Icons.my_location_rounded,
                                    onTap: () => _map.move(LatLng(s.position!.latitude, s.position!.longitude), _map.camera.zoom),
                                  ),
                                ),
                            ]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    const Icon(Icons.open_with_rounded, size: 14, color: AppColors.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        s.isDemo ? 'Akun demo: titik pusat selalu mengikuti lokasi Anda.' : 'Geser peta untuk menempatkan pin di titik pusat area proyek.',
                        style: T.tiny.copyWith(color: AppColors.textMuted),
                      ),
                    ),
                  ]),
                  if (center != null) ...[
                    const SizedBox(height: 4),
                    Text('${Fmt.coord(center.latitude)}, ${Fmt.coord(center.longitude)}', style: T.tiny),
                  ],
                  const SizedBox(height: 14),
                  Row(children: [
                    const Expanded(child: Text('Radius kehadiran', style: T.label)),
                    Pill('${radius.round()} m', tone: Tone.success),
                  ]),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppColors.primary,
                      inactiveTrackColor: AppColors.primarySoft,
                      thumbColor: AppColors.primary,
                      overlayColor: const Color(0x220E6B63),
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: radius.clamp(50, 300).toDouble(),
                      min: 50,
                      max: 300,
                      divisions: 25,
                      onChanged: (v) => setState(() {
                        _radius = v;
                        _dirty = true;
                      }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(children: const [Text('50 m', style: T.tiny), Spacer(), Text('300 m', style: T.tiny)]),
                  ),
                  const SizedBox(height: 12),
                  PrimaryButton(
                    label: 'Simpan Lokasi & Radius',
                    icon: Icons.save_outlined,
                    loading: _saving,
                    onPressed: _dirty && p != null ? _save : null,
                  ),
                ]),
              ),
              const SizedBox(height: 18),
              StreamBuilder<List<LeaveRequest>>(
                stream: _requests,
                builder: (context, snap) {
                  final all = (snap.data ?? const <LeaveRequest>[]).where((r) => r.uid != u.uid).toList();
                  int order(LeaveRequest r) => r.status == RequestStatus.menunggu ? 0 : 1;
                  all.sort((a, b) {
                    final o = order(a).compareTo(order(b));
                    return o != 0 ? o : b.createdAt.compareTo(a.createdAt);
                  });
                  final cutoff = DateTime.now().subtract(const Duration(days: 30));
                  final recent = all.where((r) => r.status == RequestStatus.menunggu || r.createdAt.isAfter(cutoff)).toList();
                  final em = recent.where((r) => r.type == RequestType.darurat).toList();
                  final lv = recent.where((r) => r.type != RequestType.darurat).toList();
                  final loading = snap.connectionState == ConnectionState.waiting && snap.data == null;
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _section('Pengajuan Absen Darurat', em, loading, Icons.error_outline_rounded),
                    const SizedBox(height: 18),
                    _section('Pengajuan Izin & Sakit', lv, loading, Icons.event_note_outlined),
                    const FooterNote('Menampilkan pengajuan 30 hari terakhir dan semua yang menunggu.'),
                  ]);
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _section(String title, List<LeaveRequest> list, bool loading, IconData emptyIcon) {
    final fresh = list.where((r) => r.status == RequestStatus.menunggu).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionTitle(title, trailing: fresh > 0 ? Pill('$fresh baru', tone: Tone.warning) : null),
      if (loading)
        const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
      else if (list.isEmpty)
        AppCard(
          child: Row(children: [
            IconBox(emptyIcon, size: 32, bg: AppColors.divider, fg: AppColors.textFaint),
            const SizedBox(width: 10),
            const Expanded(child: Text('Belum ada pengajuan.', style: T.bodyMuted)),
          ]),
        )
      else
        for (final r in list) ...[_RequestTile(r), const SizedBox(height: 8)],
    ]);
  }
}

class _RequestTile extends StatelessWidget {
  final LeaveRequest r;
  const _RequestTile(this.r);

  @override
  Widget build(BuildContext context) {
    final darurat = r.type == RequestType.darurat;
    final detail = darurat
        ? '${r.attendanceKind?.label ?? 'Absen Masuk'} · ${Fmt.dateShort(r.createdAt)}, ${Fmt.timeWib(r.createdAt)} · ${Fmt.meters(r.distance ?? 0)} dari titik'
        : '${r.title} · ${r.startDate == null ? '' : Fmt.dateShort(r.startDate!)} · ${r.days} hari';
    return AppCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReviewRequestScreen(request: r))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AvatarInitials(r.workerName, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.workerName, style: T.label),
              const SizedBox(height: 2),
              Text('${r.workerId} · ${r.workerPosition}', style: T.tiny.copyWith(color: AppColors.textMuted)),
            ]),
          ),
          Pill.status(r.status.label),
        ]),
        const SizedBox(height: 10),
        Text(detail, style: T.small),
        const SizedBox(height: 10),
        Row(children: [
          Text(r.status == RequestStatus.menunggu ? 'Tinjau Pengajuan' : 'Lihat Detail',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
          const Spacer(),
          const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.primary),
        ]),
      ]),
    );
  }
}
