import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentia/services/face_recognition.dart';

void main() {
  group('generateDailyLivenessChallenge', () {
    test('returns 4 randomized steps containing blink, turn, smile with no adjacent repeats', () {
      final rng = math.Random(42);
      final seenSequences = <String>{};
      for (var i = 0; i < 40; i++) {
        final steps = generateDailyLivenessChallenge(rng);
        expect(steps.length, kDailyLivenessSteps);
        expect(steps.length, 4);
        expect(steps.contains(FaceStep.blink), isTrue);
        expect(steps.contains(FaceStep.turn), isTrue);
        expect(steps.contains(FaceStep.smile), isTrue);
        expect(steps.contains(FaceStep.straight), isFalse);
        for (var j = 1; j < steps.length; j++) {
          expect(steps[j], isNot(steps[j - 1]));
        }
        seenSequences.add(steps.map((s) => s.name).join(','));
      }
      // Multiple distinct random orders are produced.
      expect(seenSequences.length, greaterThan(5));
    });
  });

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

    test('detects deliberate turn during smile step as wrongAction', () {
      final t = LivenessTracker(FaceStep.smile, detectWrongAction: true);
      // Neutral head arms the mismatch detector.
      expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.1), LivenessOutcome.pending);
      // Two consecutive deliberate turn frames without smiling trigger wrongAction.
      expect(t.feedMetricsOutcome(headEulerAngleY: 26, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.1), LivenessOutcome.pending);
      expect(t.feedMetricsOutcome(headEulerAngleY: 28, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.1), LivenessOutcome.wrongAction);
    });

    test('detects deliberate smile during turn step as wrongAction (after neutral baseline)', () {
      final t = LivenessTracker(FaceStep.turn, detectWrongAction: true);
      // Residual smile immediately after a previous smile step must NOT trigger a false positive.
      expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.90), LivenessOutcome.pending);
      expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.85), LivenessOutcome.pending);
      // Mouth relaxes to neutral -> detector arms.
      expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.20), LivenessOutcome.pending);
      // Fresh deliberate smile while looking straight triggers wrongAction on 2nd frame.
      expect(t.feedMetricsOutcome(headEulerAngleY: 2, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.88), LivenessOutcome.pending);
      expect(t.feedMetricsOutcome(headEulerAngleY: 1, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.91), LivenessOutcome.wrongAction);
    });

    test('blinking during turn or smile is NEVER counted as wrongAction', () {
      for (final step in [FaceStep.turn, FaceStep.smile]) {
        final t = LivenessTracker(step, detectWrongAction: true);
        expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.1), LivenessOutcome.pending);
        expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.05, rightEyeOpen: 0.05, smiling: 0.1), LivenessOutcome.pending);
        expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.05, rightEyeOpen: 0.05, smiling: 0.1), LivenessOutcome.pending);
        expect(t.feedMetricsOutcome(headEulerAngleY: 0, leftEyeOpen: 0.9, rightEyeOpen: 0.9, smiling: 0.1), LivenessOutcome.pending);
      }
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
