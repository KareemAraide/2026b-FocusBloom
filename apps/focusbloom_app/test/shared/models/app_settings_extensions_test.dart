import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/app_settings.dart';

void main() {
  group('AppThemeSetting extensions', () {
    test('converts to correct ThemeMode', () {
      expect(AppThemeSetting.system.toThemeMode, ThemeMode.system);
      expect(AppThemeSetting.light.toThemeMode, ThemeMode.light);
      expect(AppThemeSetting.dark.toThemeMode, ThemeMode.dark);
    });

    test('firestoreValue encodes correctly', () {
      expect(AppThemeSetting.system.firestoreValue, 'system');
      expect(AppThemeSetting.light.firestoreValue, 'light');
      expect(AppThemeSetting.dark.firestoreValue, 'dark');
    });

    test('label displays correctly', () {
      expect(AppThemeSetting.system.label, 'Device Theme');
      expect(AppThemeSetting.light.label, 'Light');
      expect(AppThemeSetting.dark.label, 'Dark');
    });

    test('fromFirestore decodes correctly', () {
      expect(AppThemeSettingX.fromFirestore('light'), AppThemeSetting.light);
      expect(AppThemeSettingX.fromFirestore('dark'), AppThemeSetting.dark);
      expect(AppThemeSettingX.fromFirestore('system'), AppThemeSetting.system);
    });

    test('fromFirestore defaults to system for unknown values', () {
      expect(AppThemeSettingX.fromFirestore('unknown'), AppThemeSetting.system);
      expect(AppThemeSettingX.fromFirestore(null), AppThemeSetting.system);
      expect(AppThemeSettingX.fromFirestore(''), AppThemeSetting.system);
    });
  });

  group('AppPaletteSetting extensions', () {
    test('firestoreValue encodes all palettes', () {
      expect(AppPaletteSetting.blue.firestoreValue, 'blue');
      expect(AppPaletteSetting.green.firestoreValue, 'green');
      expect(AppPaletteSetting.purple.firestoreValue, 'purple');
      expect(AppPaletteSetting.pink.firestoreValue, 'pink');
      expect(AppPaletteSetting.orange.firestoreValue, 'orange');
      expect(AppPaletteSetting.custom.firestoreValue, 'custom');
    });

    test('label displays all palettes', () {
      expect(AppPaletteSetting.blue.label, 'Blue');
      expect(AppPaletteSetting.green.label, 'Green');
      expect(AppPaletteSetting.purple.label, 'Purple');
      expect(AppPaletteSetting.pink.label, 'Pink');
      expect(AppPaletteSetting.orange.label, 'Orange');
      expect(AppPaletteSetting.custom.label, 'Custom');
    });

    test('fromFirestore decodes all palettes', () {
      expect(AppPaletteSettingX.fromFirestore('blue'), AppPaletteSetting.blue);
      expect(AppPaletteSettingX.fromFirestore('green'), AppPaletteSetting.green);
      expect(AppPaletteSettingX.fromFirestore('purple'), AppPaletteSetting.purple);
      expect(AppPaletteSettingX.fromFirestore('pink'), AppPaletteSetting.pink);
      expect(AppPaletteSettingX.fromFirestore('orange'), AppPaletteSetting.orange);
      expect(AppPaletteSettingX.fromFirestore('custom'), AppPaletteSetting.custom);
    });

    test('fromFirestore defaults to blue for unknown values', () {
      expect(AppPaletteSettingX.fromFirestore('unknown'), AppPaletteSetting.blue);
      expect(AppPaletteSettingX.fromFirestore(null), AppPaletteSetting.blue);
    });

    test('seedColor returns appropriate colors', () {
      expect(AppPaletteSetting.blue.seedColor, Colors.blue);
      expect(AppPaletteSetting.green.seedColor, Colors.teal);
      expect(AppPaletteSetting.purple.seedColor, Colors.purple);
      expect(AppPaletteSetting.pink.seedColor, Colors.pink);
      expect(AppPaletteSetting.orange.seedColor, Colors.deepOrange);
    });
  });

  group('HomeFeedScope extensions', () {
    test('firestoreValue encodes all scopes', () {
      expect(HomeFeedScope.today.firestoreValue, 'today');
      expect(HomeFeedScope.next3Days.firestoreValue, 'next_3_days');
      expect(HomeFeedScope.next7Days.firestoreValue, 'next_7_days');
      expect(HomeFeedScope.allUpcoming.firestoreValue, 'all_upcoming');
    });

    test('label displays all scopes', () {
      expect(HomeFeedScope.today.label, 'Today');
      expect(HomeFeedScope.next3Days.label, 'Next 3 days');
      expect(HomeFeedScope.next7Days.label, 'Next 7 days');
      expect(HomeFeedScope.allUpcoming.label, 'All upcoming');
    });

    test('fromFirestore decodes correctly', () {
      expect(HomeFeedScopeX.fromFirestore('today'), HomeFeedScope.today);
      expect(HomeFeedScopeX.fromFirestore('next_7_days'), HomeFeedScope.next7Days);
      expect(HomeFeedScopeX.fromFirestore('all_upcoming'), HomeFeedScope.allUpcoming);
    });

    test('fromFirestore defaults to next3Days for unknown/null values', () {
      expect(HomeFeedScopeX.fromFirestore('unknown'), HomeFeedScope.next3Days);
      expect(HomeFeedScopeX.fromFirestore(null), HomeFeedScope.next3Days);
    });
  });
}
