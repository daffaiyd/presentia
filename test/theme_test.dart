import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentia/core/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppColors.setDark(false);
    });

    test('defaults to ThemeMode.system', () async {
      final c = ThemeController();
      await c.load();
      expect(c.mode, ThemeMode.system);
    });

    test('persists light, dark, and system choices', () async {
      final c = ThemeController();
      await c.setMode(ThemeMode.dark);
      expect(c.mode, ThemeMode.dark);

      final reloaded = ThemeController();
      await reloaded.load();
      expect(reloaded.mode, ThemeMode.dark);

      await reloaded.setMode(ThemeMode.light);
      final reloaded2 = ThemeController();
      await reloaded2.load();
      expect(reloaded2.mode, ThemeMode.light);

      await reloaded2.setMode(ThemeMode.system);
      final reloaded3 = ThemeController();
      await reloaded3.load();
      expect(reloaded3.mode, ThemeMode.system);
    });
  });

  group('AppColors & AppTheme', () {
    tearDown(() => AppColors.setDark(false));

    test('switches palette cleanly between light and dark', () {
      AppColors.setDark(false);
      final lightBg = AppColors.bg;
      final lightText = AppColors.text;

      AppColors.setDark(true);
      expect(AppColors.isDark, isTrue);
      expect(AppColors.bg, isNot(lightBg));
      expect(AppColors.text, isNot(lightText));
      expect(AppColors.bg.computeLuminance(), lessThan(0.05));
      expect(AppColors.text.computeLuminance(), greaterThan(0.7));
      expect(AppTheme.light().brightness, Brightness.light);
      expect(AppTheme.dark().brightness, Brightness.dark);
    });
  });
}
