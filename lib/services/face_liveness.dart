import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_recognition.dart';

/// Mendeteksi tantangan liveness dari urutan frame. Selesai bila gerakan alami terdeteksi.
class LivenessTracker {
  FaceStep step;
  int _stable = 0;
  int _blinkPhase = 0; // 0: tunggu mata terbuka, 1: tunggu tertutup, 2: tunggu terbuka lagi
  bool _turned = false;
  bool _smiled = false;

  LivenessTracker(this.step);

  void reset(FaceStep s) {
    step = s;
    _stable = 0;
    _blinkPhase = 0;
    _turned = false;
    _smiled = false;
  }

  static bool isStraightAngles(double? headY, double? headZ) => (headY ?? 0).abs() < 12 && (headZ ?? 0).abs() < 12;

  static bool isStraight(Face f) => isStraightAngles(f.headEulerAngleY, f.headEulerAngleZ);

  static bool eyesOpenProb(double? left, double? right) => (left ?? 0) > 0.55 && (right ?? 0) > 0.55;

  static bool eyesOpen(Face f) => eyesOpenProb(f.leftEyeOpenProbability, f.rightEyeOpenProbability);

  /// Mengembalikan true ketika langkah saat ini selesai dan wajah siap direkam (posisi lurus, mata terbuka).
  bool feed(Face f) => feedMetrics(
        headEulerAngleY: f.headEulerAngleY,
        headEulerAngleZ: f.headEulerAngleZ,
        leftEyeOpen: f.leftEyeOpenProbability,
        rightEyeOpen: f.rightEyeOpenProbability,
        smiling: f.smilingProbability,
      );

  bool feedMetrics({
    double? headEulerAngleY,
    double? headEulerAngleZ,
    double? leftEyeOpen,
    double? rightEyeOpen,
    double? smiling,
  }) {
    final straight = isStraightAngles(headEulerAngleY, headEulerAngleZ);
    final open = eyesOpenProb(leftEyeOpen, rightEyeOpen);
    switch (step) {
      case FaceStep.straight:
        if (straight && open) {
          _stable++;
        } else {
          _stable = 0;
        }
        return _stable >= 6;
      case FaceStep.blink:
        if (leftEyeOpen == null || rightEyeOpen == null) return false;
        if (_blinkPhase == 0 && leftEyeOpen > 0.6 && rightEyeOpen > 0.6) _blinkPhase = 1;
        if (_blinkPhase == 1 && leftEyeOpen < 0.25 && rightEyeOpen < 0.25) _blinkPhase = 2;
        if (_blinkPhase == 2 && leftEyeOpen > 0.6 && rightEyeOpen > 0.6 && straight) return true;
        return false;
      case FaceStep.turn:
        final y = (headEulerAngleY ?? 0).abs();
        if (y > 20) _turned = true;
        return _turned && straight && open;
      case FaceStep.smile:
        final s = smiling ?? 0;
        if (s > 0.75) _smiled = true;
        return _smiled && straight && open;
    }
  }
}

/// Memeriksa posisi kotak wajah di dalam bingkai tegak. Null bila sudah baik.
String? framingHintForBox(Rect b, Size upright) {
  if (b.width < upright.width * 0.28) return 'Dekatkan wajah ke kamera';
  if (b.width > upright.width * 0.9) return 'Jauhkan sedikit wajah';
  final cx = b.center.dx / upright.width;
  final cy = b.center.dy / upright.height;
  if (cx < 0.22 || cx > 0.78 || cy < 0.18 || cy > 0.78) return 'Posisikan wajah di tengah bingkai';
  return null;
}

/// Memeriksa posisi wajah di dalam bingkai. Null bila sudah baik.
String? framingHint(Face f, Size upright) => framingHintForBox(f.boundingBox, upright);

/// Dasar [FaceRecognition] dengan deteksi liveness nyata memakai kamera depan + ML Kit.
///
/// Tim pengenalan wajah dapat mewarisi kelas ini (`extends LivenessFaceRecognition`) agar hanya perlu
/// mengimplementasikan perekaman sampel & pencocokan wajah ([capture], [sameFace], [buildTemplate],
/// [score], [threshold]). Sebelum memanggil `controller!.takePicture()` di dalam [capture], panggil
/// `await stopStream()` terlebih dahulu.
abstract class LivenessFaceRecognition implements FaceRecognition {
  CameraController? _controller;
  CameraDescription? _camera;
  FaceDetector? _detector;

  bool _streaming = false;
  bool _processing = false;
  Future<void> _streamLock = Future<void>.value();

  int _stepGen = 0;
  Completer<StepResult>? _completer;
  LivenessTracker? _tracker;
  void Function(String? hint)? _onHint;
  void Function(bool seen)? _onFace;

  @override
  CameraController? get controller => _controller;

  /// Mengantrekan operasi aliran kamera agar start/stop/dispose tidak saling bertabrakan.
  Future<void> _enqueue(Future<void> Function() action) {
    final next = _streamLock.then((_) => action());
    _streamLock = next.catchError((_) {});
    return next;
  }

  void _completePending(StepResult result) {
    final c = _completer;
    _completer = null;
    _tracker = null;
    _onHint = null;
    _onFace = null;
    if (c != null && !c.isCompleted) c.complete(result);
  }

  @override
  Future<String?> open() async {
    _stepGen++;
    _completePending(StepResult.cancelled);
    await stopStream();
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) return 'Kamera tidak ditemukan pada perangkat ini.';
      final old = _controller;
      _controller = null;
      await old?.dispose();

      final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
      _camera = cam;
      final c = CameraController(
        cam,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      await c.initialize();
      try {
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
      _controller = c;
      _detector ??= FaceDetector(
        options: FaceDetectorOptions(
          enableClassification: true,
          enableLandmarks: false,
          enableContours: false,
          enableTracking: false,
          minFaceSize: 0.2,
          performanceMode: FaceDetectorMode.fast,
        ),
      );
      return null;
    } on CameraException catch (e) {
      if (e.code.startsWith('CameraAccess')) {
        return 'Izin kamera ditolak. Aktifkan izin kamera untuk Presentia di pengaturan perangkat.';
      }
      return 'Kamera tidak dapat dibuka. Tutup aplikasi lain yang memakai kamera lalu coba lagi.';
    } catch (e) {
      debugPrint('liveness open: $e');
      return 'Kamera tidak dapat dibuka. Coba lagi.';
    }
  }

  @override
  Future<StepResult> waitForStep(
    FaceStep step, {
    required void Function(String? hint) onHint,
    required void Function(bool seen) onFace,
  }) async {
    final gen = ++_stepGen;
    _completePending(StepResult.cancelled);

    final completer = Completer<StepResult>();
    _completer = completer;
    _tracker = LivenessTracker(step);
    _onHint = onHint;
    _onFace = onFace;

    await _ensureStreaming();
    if (gen != _stepGen || completer.isCompleted) {
      return completer.isCompleted ? completer.future : StepResult.cancelled;
    }
    if (!_streaming) {
      _completePending(StepResult.cancelled);
      return StepResult.cancelled;
    }
    return completer.future;
  }

  Future<void> _ensureStreaming() => _enqueue(() async {
        final c = _controller;
        if (c == null || !c.value.isInitialized || _streaming) return;
        _streaming = true;
        try {
          await c.startImageStream(_onFrame);
        } catch (e) {
          _streaming = false;
          debugPrint('liveness startStream: $e');
        }
      });

  /// Menghentikan aliran frame liveness. Panggil sebelum `controller!.takePicture()`.
  Future<void> stopStream() => _enqueue(() async {
        final c = _controller;
        if (c != null && _streaming) {
          _streaming = false;
          try {
            await c.stopImageStream();
          } catch (_) {}
        } else {
          _streaming = false;
        }
        var guard = 0;
        while (_processing && guard++ < 40) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });

  @override
  void cancel() {
    _stepGen++;
    _completePending(StepResult.cancelled);
    stopStream();
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_processing || !_streaming || _camera == null || _detector == null) return;
    final gen = _stepGen;
    final completer = _completer;
    final tracker = _tracker;
    if (completer == null || completer.isCompleted || tracker == null) return;

    _processing = true;
    try {
      final input = _toInputImage(image, _camera!);
      if (input == null) return;
      final faces = await _detector!.processImage(input);
      if (!_streaming || gen != _stepGen || completer.isCompleted) return;
      final upright = _uprightSize(image, _camera!);
      if (faces.isEmpty) {
        _onFace?.call(false);
        _onHint?.call('Wajah belum terdeteksi');
      } else if (faces.length > 1) {
        _onHint?.call('Pastikan hanya satu wajah di bingkai');
      } else {
        _onFace?.call(true);
        final hint = framingHint(faces.first, upright);
        _onHint?.call(hint);
        if (hint == null && tracker.feed(faces.first)) {
          _completePending(StepResult.done);
        }
      }
    } catch (e) {
      debugPrint('liveness frame: $e');
    } finally {
      _processing = false;
    }
  }

  @override
  Future<void> close() async {
    _stepGen++;
    _completePending(StepResult.cancelled);
    await stopStream();
    await _enqueue(() async {
      final c = _controller;
      _controller = null;
      _camera = null;
      await c?.dispose();
      final d = _detector;
      _detector = null;
      await d?.close();
    });
  }

  // ---------- Konversi frame kamera ----------

  static InputImage? _toInputImage(CameraImage image, CameraDescription camera) {
    final rotation = InputImageRotationValue.fromRawValue(camera.sensorOrientation);
    if (rotation == null) return null;
    final size = Size(image.width.toDouble(), image.height.toDouble());
    if (Platform.isAndroid) {
      Uint8List bytes;
      int bytesPerRow;
      if (image.planes.length == 1) {
        bytes = image.planes.first.bytes;
        bytesPerRow = image.planes.first.bytesPerRow;
      } else if (image.planes.length >= 3) {
        bytes = _yuv420ToNv21(image);
        bytesPerRow = image.width;
      } else {
        return null;
      }
      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(size: size, rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: bytesPerRow),
      );
    }
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(size: size, rotation: rotation, format: InputImageFormat.bgra8888, bytesPerRow: plane.bytesPerRow),
    );
  }

  static Size _uprightSize(CameraImage image, CameraDescription camera) {
    final r = camera.sensorOrientation;
    if (r == 90 || r == 270) return Size(image.height.toDouble(), image.width.toDouble());
    return Size(image.width.toDouble(), image.height.toDouble());
  }

  static Uint8List _yuv420ToNv21(CameraImage image) {
    final w = image.width, h = image.height;
    final ySize = w * h;
    final out = Uint8List(ySize + 2 * (w ~/ 2) * (h ~/ 2));
    final yPlane = image.planes[0];
    var idx = 0;
    for (var row = 0; row < h; row++) {
      final start = row * yPlane.bytesPerRow;
      final end = math.min(start + w, yPlane.bytes.length);
      out.setRange(idx, idx + (end - start), yPlane.bytes, start);
      idx += w;
    }
    final u = image.planes[1], v = image.planes[2];
    final rowStride = u.bytesPerRow;
    final pixStride = u.bytesPerPixel ?? 1;
    idx = ySize;
    for (var row = 0; row < h ~/ 2; row++) {
      for (var col = 0; col < w ~/ 2; col++) {
        final i = row * rowStride + col * pixStride;
        out[idx++] = i < v.bytes.length ? v.bytes[i] : 128;
        out[idx++] = i < u.bytes.length ? u.bytes[i] : 128;
      }
    }
    return out;
  }
}
