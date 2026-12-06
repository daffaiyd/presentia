import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentia/services/face_recognition.dart';

void main() {
  group('LivenessTracker', () {
    test('straight requires 6 consecutive straight frames with eyes open', () {
      final t = LivenessTracker(FaceStep.straight);
      for (var i = 0; i < 5; i++) {
        expect(t.feedMetrics(headEulerAngleY: 0, headEulerAngleZ: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isFalse);
      }
      // Looking away resets the streak.
      expect(t.feedMetrics(headEulerAngleY: 20, headEulerAngleZ: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isFalse);
      for (var i = 0; i < 5; i++) {
        expect(t.feedMetrics(headEulerAngleY: 2, headEulerAngleZ: -2, leftEyeOpen: 0.8, rightEyeOpen: 0.8), isFalse);
      }
      expect(t.feedMetrics(headEulerAngleY: 0, headEulerAngleZ: 0, leftEyeOpen: 0.8, rightEyeOpen: 0.8), isTrue);
    });

    test('blink requires open -> closed -> open while looking straight', () {
      final t = LivenessTracker(FaceStep.blink);
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isFalse);
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.1, rightEyeOpen: 0.1), isFalse);
      // Opening eyes while head is turned does not complete yet.
      expect(t.feedMetrics(headEulerAngleY: 18, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isFalse);
      // Looking straight with eyes open completes.
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isTrue);
    });

    test('turn requires head yaw > 20 then returning straight with eyes open', () {
      final t = LivenessTracker(FaceStep.turn);
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isFalse);
      expect(t.feedMetrics(headEulerAngleY: 25, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isFalse);
      // Eyes closed when straight should not complete yet.
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.2, rightEyeOpen: 0.2), isFalse);
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9), isTrue);
    });

    test('smile requires smiling > 0.75 then straight with eyes open', () {
      final t = LivenessTracker(FaceStep.smile);
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.2), isFalse);
      expect(t.feedMetrics(headEulerAngleY: 15, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.85), isFalse);
      expect(t.feedMetrics(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.5), isTrue);
    });
  });

  group('framingHintForBox', () {
    const frame = Size(1000, 1000);

    test('warns when face is too small or too large', () {
      expect(framingHintForBox(const Rect.fromLTWH(400, 400, 200, 200), frame), 'Dekatkan wajah ke kamera');
      expect(framingHintForBox(const Rect.fromLTWH(30, 30, 940, 940), frame), 'Jauhkan sedikit wajah');
    });

    test('warns when face is off-center and returns null when well framed', () {
      expect(framingHintForBox(const Rect.fromLTWH(0, 300, 350, 350), frame), 'Posisikan wajah di tengah bingkai');
      expect(framingHintForBox(const Rect.fromLTWH(300, 300, 400, 400), frame), isNull);
    });
  });
}
