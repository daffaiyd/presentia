import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/session.dart';
import '../services/face_recognition.dart';
import '../widgets/common.dart';
import '../widgets/viewfinder.dart';

/// "Kenali wajah Anda" — perekaman wajah otomatis pada login pertama.
/// Tidak ada tombol rekam: wajah direkam sendiri setelah tiap gerakan liveness terdeteksi.
/// Deteksi dan perekaman dikerjakan [FaceRecognition]; layar ini hanya menampilkan alurnya.
class FaceEnrollScreen extends StatefulWidget {
  const FaceEnrollScreen({super.key});

  @override
  State<FaceEnrollScreen> createState() => _FaceEnrollScreenState();
}

class _FaceEnrollScreenState extends State<FaceEnrollScreen> with WidgetsBindingObserver {
  static const _steps = [FaceStep.straight, FaceStep.blink, FaceStep.turn];
  static const _total = 3;

  final _face = FaceRecognition.instance;
  final List<FaceSample> _samples = [];
  String? _hint;
  String? _cameraError;
  bool _capturing = false;
  bool _finishing = false;
  bool _faceSeen = false;

  /// Naik setiap kali alur perekaman dihentikan, agar alur lama berhenti sendiri.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    final err = await _face.open();
    if (!mounted) return;
    if (err != null) {
      setState(() => _cameraError = err);
      return;
    }
    setState(() {});
    _record();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (!_capturing && !_finishing) {
        _run++;
        _face.cancel();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_cameraError != null) {
        _cameraError = null;
        _start();
      } else if (_face.controller != null && !_capturing && !_finishing) {
        _record();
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

  /// Menunggu tiap langkah liveness, lalu merekam satu sampel setelah setiap langkah.
  Future<void> _record() async {
    final run = ++_run;
    bool live() => mounted && run == _run;
    while (_samples.length < _total) {
      final result = await _face.waitForStep(
        _steps[_samples.length],
        onHint: (h) {
          if (live() && h != _hint) setState(() => _hint = h);
        },
        onFace: (seen) {
          if (live() && seen != _faceSeen) setState(() => _faceSeen = seen);
        },
      );
      if (result == StepResult.cancelled || !live()) return;
      setState(() {
        _capturing = true;
        _hint = null;
      });
      final sample = await _face.capture();
      if (!live()) return;
      String? hint;
      if (!sample.ok) {
        hint = sample.error;
      } else if (_samples.isNotEmpty && !_face.sameFace(_samples.first, sample)) {
        _samples.clear();
        hint = 'Wajah berubah. Perekaman diulang dari awal.';
      } else {
        _samples.add(sample);
      }
      setState(() {
        _capturing = false;
        _hint = hint;
      });
    }
    setState(() => _finishing = true);
    await context.read<Session>().completeFaceEnrollment(_face.buildTemplate(_samples));
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Batalkan perekaman?'),
        content: const Text('Perekaman wajah wajib dilakukan sebelum presensi. Anda akan keluar dari akun.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Lanjutkan')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar', style: TextStyle(color: AppColors.red))),
        ],
      ),
    );
    if (ok == true && mounted) await context.read<Session>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final done = _samples.length;
    final step = _steps[done < _total ? done : _total - 1];
    final String instruction;
    if (_finishing) {
      instruction = 'Wajah tersimpan';
    } else if (_capturing) {
      instruction = 'Tahan sebentar…';
    } else {
      instruction = _hint ?? step.instruction;
    }
    final status = _finishing
        ? 'Menyimpan data wajah…'
        : (_faceSeen || done > 0 ? 'Merekam wajah…' : 'Mendeteksi wajah…');

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            ScreenHeader(title: 'Kenali wajah Anda', subtitle: 'Login pertama · Perekaman otomatis', onLeading: _cancel),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Sekali rekam, siap absen.', style: T.h2),
                  const SizedBox(height: 6),
                  const Text('Wajah disimpan otomatis untuk presensi berikutnya.', style: T.bodyMuted),
                  const SizedBox(height: 16),
                  Viewfinder(
                    controller: _face.controller,
                    instruction: instruction,
                    instructionIcon: _hint != null ? Icons.info_outline_rounded : step.icon,
                    success: _finishing,
                    busy: _capturing || _faceSeen,
                    errorText: _cameraError,
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: Text(status, style: T.label)),
                    Text('$done dari $_total', style: T.label.copyWith(color: AppColors.primary)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    for (var i = 0; i < _total; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: 5,
                          decoration: BoxDecoration(
                            color: i < done ? AppColors.primary : AppColors.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 10),
                  const Text('Jangan tutup layar. Setelah selesai, Anda akan masuk ke Beranda.', style: T.small),
                  if (_cameraError != null) ...[
                    const SizedBox(height: 12),
                    InfoBanner(_cameraError!, tone: Tone.danger, icon: Icons.no_photography_outlined),
                  ],
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: const [
                Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.textFaint),
                SizedBox(width: 5),
                Text('Disimpan hanya di perangkat ini untuk verifikasi presensi', style: T.tiny),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
