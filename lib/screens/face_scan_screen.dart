import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/session.dart';
import '../models/attendance.dart';
import '../models/models.dart';
import '../services/face_recognition.dart';
import '../services/face_store.dart';
import '../services/face_vault.dart';
import '../widgets/common.dart';
import '../widgets/viewfinder.dart';
import 'attendance_success_screen.dart';

enum _Phase { detecting, matching, verified, failed }

/// "Scan Wajah" — liveness + pencocokan wajah sebelum presensi (masuk, pindah lokasi, pulang).
/// [verifyOnly] dipakai untuk Absen Darurat: layar mengembalikan `true` bila wajah terverifikasi.
/// Deteksi dan pencocokan dikerjakan [FaceRecognition]; layar ini hanya menampilkan alurnya.
class FaceScanScreen extends StatefulWidget {
  final AttendanceAction action;
  final bool verifyOnly;
  final FaceVault? colleagueVault;
  final UnlockedVault? colleagueUnlocked;
  const FaceScanScreen({
    super.key,
    required this.action,
    this.verifyOnly = false,
    this.colleagueVault,
    this.colleagueUnlocked,
  });

  AttendanceKind get kind => action.kind;
  bool get isColleague => colleagueVault != null && colleagueUnlocked != null;

  @override
  State<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends State<FaceScanScreen> with WidgetsBindingObserver {
  static const _maxAttempts = 3;
  final _face = FaceRecognition.instance;
  late List<FaceStep> _steps;
  int _stepIndex = 0;
  String? _template;
  _Phase _phase = _Phase.detecting;
  int _attempts = 0;
  String? _hint;
  String? _resetNotice;
  String? _cameraError;
  bool _faceSeen = false;
  bool _submitting = false;

  /// Naik setiap kali alur liveness dihentikan, agar alur lama berhenti sendiri.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _steps = _newChallenge();
    _start();
  }

  /// 4 langkah acak dari {kedip, toleh, senyum} tanpa langkah identik berurutan.
  List<FaceStep> _newChallenge() => generateDailyLivenessChallenge();

  Future<void> _start() async {
    final s = context.read<Session>();
    if (widget.isColleague) {
      _template = widget.colleagueUnlocked!.template;
    } else if (!s.isDemo) {
      _template = await FaceStore.load(s.person!.uid);
    }
    final err = await _face.open();
    if (!mounted) return;
    if (err != null) {
      setState(() => _cameraError = err);
      return;
    }
    if (!widget.isColleague && !s.isDemo && _template == null) {
      setState(() => _cameraError = 'Data wajah tidak ditemukan di perangkat ini. Hubungi admin proyek.');
      return;
    }
    setState(() {});
    _liveness();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (_phase == _Phase.detecting) {
        _run++;
        _face.cancel();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_cameraError != null && _cameraError!.startsWith('Izin kamera')) {
        _cameraError = null;
        _start();
      } else if (_face.controller != null && _phase == _Phase.detecting) {
        _liveness();
      }
    }
  }

  @override
  void dispose() {
    _run++;
    WidgetsBinding.instance.removeObserver(this);
    _face.close();
    super.dispose();
  }

  /// Menunggu 4 langkah liveness acak satu per satu, lalu mencocokkan wajah.
  /// Gerakan berlawanan (toleh saat senyum atau sebaliknya), pergantian wajah, atau timeout mengulang dari awal.
  Future<void> _liveness() async {
    final run = ++_run;
    bool live() => mounted && run == _run;
    _face.resetFaceSession();
    while (true) {
      final expected = _steps[_stepIndex];
      final result = await _face.waitForStep(
        expected,
        detectWrongAction: true,
        trackFace: true,
        timeout: kLivenessStepTimeout,
        onHint: (h) {
          if (live() && h != _hint) setState(() => _hint = h);
        },
        onFace: (seen) {
          if (live() && seen != _faceSeen) setState(() => _faceSeen = seen);
        },
      );
      if (result == StepResult.cancelled || !live()) return;
      if (result == StepResult.wrongAction) {
        final reason = expected == FaceStep.smile
            ? 'Menoleh saat diminta senyum'
            : 'Tersenyum saat diminta menoleh';
        if (mounted) {
          context.read<Session>().recordLivenessExploit(reason);
        }
        setState(() {
          _resetNotice = 'Gerakan tidak sesuai instruksi. Tantangan diulang dari awal.';
          _hint = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (!live()) return;
        _restartChallenge(null, keepNotice: true);
        return;
      }
      if (result == StepResult.faceChanged) {
        setState(() {
          _resetNotice = 'Wajah terputus atau berganti. Tantangan diulang dari awal.';
          _hint = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!live()) return;
        _restartChallenge(null, keepNotice: true);
        return;
      }
      if (result == StepResult.timeout) {
        setState(() {
          _resetNotice = 'Waktu langkah habis. Tantangan diulang dari awal.';
          _hint = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!live()) return;
        _restartChallenge(null, keepNotice: true);
        return;
      }
      if (_stepIndex < _steps.length - 1) {
        setState(() {
          _stepIndex++;
          _hint = null;
          _resetNotice = null;
        });
        continue;
      }
      break;
    }
    _match();
  }

  Future<void> _match() async {
    setState(() {
      _phase = _Phase.matching;
      _hint = null;
    });
    final s = context.read<Session>();
    final r = await _face.capture();
    if (!mounted) return;
    var ok = false;
    String? hint;
    if (!r.ok) {
      hint = r.error;
    } else if (!widget.isColleague && s.isDemo) {
      ok = true; // akun demo tidak memiliki data wajah
    } else {
      ok = _face.score(r, _template!) >= _face.threshold;
      if (!ok) hint = 'Wajah belum cocok. Coba lagi dengan cahaya cukup.';
    }

    if (ok) {
      setState(() => _phase = _Phase.verified);
      return;
    }
    _attempts++;
    if (_attempts >= _maxAttempts) {
      setState(() {
        _phase = _Phase.failed;
        _hint = 'Wajah tidak cocok dengan data terdaftar';
      });
      return;
    }
    _restartChallenge(hint);
  }

  void _restartChallenge(String? hint, {bool keepNotice = false}) {
    _steps = _newChallenge();
    _stepIndex = 0;
    _face.resetFaceSession();
    setState(() {
      _phase = _Phase.detecting;
      _hint = hint;
      if (!keepNotice) _resetNotice = null;
    });
    _liveness();
  }

  void _retryAll() {
    _attempts = 0;
    _restartChallenge(null);
  }

  Future<void> _confirm() async {
    if (widget.verifyOnly) {
      Navigator.of(context).pop(true);
      return;
    }
    final s = context.read<Session>();
    setState(() => _submitting = true);
    try {
      final pos = await s.freshPosition();
      if (!mounted) return;
      if (pos == null) {
        showSnack(context, 'Lokasi belum ditemukan. Pastikan GPS aktif lalu coba lagi.');
        return;
      }
      if (pos.isMocked) {
        showSnack(context, 'Lokasi palsu terdeteksi. Matikan aplikasi pengubah lokasi.');
        return;
      }
      if (widget.isColleague) {
        final col = widget.colleagueVault!;
        final onsite = col.policy == 'onsite';
        final here = s.projectHereFor(col.projectIds, pos.latitude, pos.longitude);
        if (onsite && here == null) {
          showSnack(context, 'Di luar radius lokasi kerja ${col.name}.');
          return;
        }
        final current = col.lastShift?.open == true ? col.lastShift?.projectId : null;
        final project = widget.kind == AttendanceKind.pulang ? (here ?? s.projectById(current)) : here;
        final result = await s.recordColleagueAttendance(
          colleague: col,
          colleagueSecret: widget.colleagueUnlocked!.colleagueSecret,
          kind: widget.kind,
          project: project,
          pos: pos,
        );
        if (!mounted) return;
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => AttendanceSuccessScreen(result: result)));
        return;
      }
      // Periksa ulang lokasi dengan posisi terbaru.
      final onsite = s.employee?.policy == AttendancePolicy.onsite;
      final here = s.projectHere(pos.latitude, pos.longitude);
      if (onsite && here == null) {
        final near = s.nearestProject(pos.latitude, pos.longitude);
        final d = near == null ? null : s.distanceTo(near, pos.latitude, pos.longitude);
        showSnack(context, 'Anda di luar radius lokasi kerja${d == null ? '' : ' (${Fmt.meters(d)})'}. Gunakan Absen Darurat.');
        return;
      }
      final current = s.currentShift?.currentVisit?.projectId;
      if (widget.kind == AttendanceKind.pindah && (here == null || here.id == current)) {
        showSnack(context, 'Anda masih di lokasi yang sama. Pindah lokasi dicatat saat tiba di lokasi lain.');
        return;
      }
      final project = widget.kind == AttendanceKind.pulang ? (here ?? s.projectById(current)) : here;
      if (widget.kind == AttendanceKind.pulang) {
        final shift = s.currentShift;
        final (early, _) = shift == null ? (0, 0) : earlyAndOvertime(DateTime.now(), shift.date, s.employee!);
        if (early > 0) {
          final go = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Belum jam pulang'),
              content: Text('Jadwal pulang ${Fmt.hhmm(s.employee!.scheduleEnd)} WIB. Tetap catat Absen Pulang sekarang?'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tetap pulang')),
              ],
            ),
          );
          if (go != true || !mounted) return;
        }
      }
      final result = await s.recordAttendance(widget.kind, project, pos);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => AttendanceSuccessScreen(result: result)));
    } catch (_) {
      if (mounted) showSnack(context, 'Gagal mencatat kehadiran. Coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final col = widget.colleagueVault;
    final flexible = col != null ? col.policy == 'flexible' : s.employee?.policy == AttendancePolicy.flexible;
    final here = col != null ? s.projectHereFor(col.projectIds) : s.projectHere();
    final p = col != null
        ? (here ?? widget.action.project ?? (s.projectsForIds(col.projectIds).isEmpty ? null : s.projectsForIds(col.projectIds).first))
        : (widget.verifyOnly ? s.nearestProject() : (here ?? widget.action.project ?? s.nearestProject()));
    final d = p == null ? null : s.distanceTo(p);
    final pos = s.position;
    final inRadius = here != null;

    final step = _steps[_stepIndex];
    final String instruction = switch (_phase) {
      _Phase.matching => 'Mencocokkan wajah…',
      _Phase.verified => 'Wajah terverifikasi',
      _Phase.failed => 'Wajah tidak cocok',
      _Phase.detecting => _hint ?? step.instruction,
    };

    final locOk = widget.verifyOnly || flexible || inRadius;
    final canConfirm = _phase == _Phase.verified && locOk && !_submitting;
    final title = widget.verifyOnly ? widget.kind.label : widget.action.label;
    final subtitle = col != null ? '${col.name} · $title' : '$title · ${Fmt.date(DateTime.now())}';

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(title: 'Scan Wajah', subtitle: subtitle),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Posisikan wajah di bingkai', style: T.h2),
                const SizedBox(height: 6),
                Text('Pastikan wajah terlihat jelas dan cukup terang.', style: T.bodyMuted),
                const SizedBox(height: 16),
                Viewfinder(
                  controller: _face.controller,
                  instruction: instruction,
                  instructionIcon: _hint != null && _phase == _Phase.detecting ? Icons.info_outline_rounded : step.icon,
                  success: _phase == _Phase.verified,
                  busy: _faceSeen && _phase == _Phase.detecting,
                  errorText: _cameraError,
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Text(
                    _phase == _Phase.verified
                        ? 'Verifikasi selesai'
                        : (_phase == _Phase.matching ? 'Mencocokkan wajah…' : 'Langkah ${_stepIndex + 1} dari ${_steps.length}'),
                    style: T.label,
                  ),
                  const Spacer(),
                  Text(
                    '${_phase == _Phase.verified || _phase == _Phase.matching ? _steps.length : _stepIndex}/${_steps.length}',
                    style: T.small,
                  ),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  for (var i = 0; i < _steps.length; i++) ...[
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: (i < _stepIndex || _phase == _Phase.verified || _phase == _Phase.matching)
                              ? AppColors.primary
                              : (i == _stepIndex && _phase == _Phase.detecting ? AppColors.primaryLine : AppColors.divider),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    if (i < _steps.length - 1) const SizedBox(width: 6),
                  ],
                ]),
                if (_resetNotice != null && _phase == _Phase.detecting) ...[
                  const SizedBox(height: 10),
                  InfoBanner(_resetNotice!, tone: Tone.warning, icon: Icons.replay_rounded),
                ],
                const SizedBox(height: 14),
                Row(children: [
                  if (pos == null)
                    const Pill('Mencari lokasi…', tone: Tone.neutral, icon: Icons.gps_not_fixed_rounded)
                  else if (flexible && !inRadius)
                    const Pill('Presensi fleksibel', tone: Tone.info, icon: Icons.public_rounded)
                  else if (inRadius)
                    Pill('Dalam radius${d == null ? '' : ' · ${Fmt.meters(d)}'}', tone: Tone.success, icon: Icons.check_circle_outline_rounded)
                  else
                    Pill('Di luar radius${d == null ? '' : ' · ${Fmt.meters(d)}'}', tone: Tone.warning, icon: Icons.warning_amber_rounded),
                  const Spacer(),
                  if (pos != null) Text('GPS ±${pos.accuracy.round()} m', style: T.small),
                ]),
                const SizedBox(height: 8),
                if (p != null) Text('${p.name} · Radius ${p.radius} m', style: T.small),
                if (_phase == _Phase.verified && !locOk) ...[
                  const SizedBox(height: 12),
                  const InfoBanner('Wajah terverifikasi, tetapi Anda di luar radius lokasi kerja. Mendekatlah ke lokasi atau gunakan Absen Darurat.',
                      tone: Tone.warning, icon: Icons.location_searching_rounded),
                ],
                if (_phase == _Phase.failed) ...[
                  const SizedBox(height: 12),
                  const InfoBanner('Wajah tidak cocok dengan data yang terdaftar di perangkat ini setelah 3 percobaan.',
                      tone: Tone.danger, icon: Icons.face_retouching_off_outlined),
                ],
                if (_cameraError != null) ...[
                  const SizedBox(height: 12),
                  InfoBanner(_cameraError!, tone: Tone.danger, icon: Icons.no_photography_outlined),
                ],
              ]),
            ),
          ),
          BottomActions(children: [
            if (_phase == _Phase.failed)
              PrimaryButton(label: 'Scan Ulang', icon: Icons.refresh_rounded, onPressed: _retryAll)
            else
              PrimaryButton(
                label: widget.verifyOnly ? 'Konfirmasi Wajah' : 'Konfirmasi Kehadiran',
                icon: Icons.check_circle_outline_rounded,
                loading: _submitting,
                onPressed: canConfirm ? _confirm : null,
              ),
          ]),
        ]),
      ),
    );
  }
}
