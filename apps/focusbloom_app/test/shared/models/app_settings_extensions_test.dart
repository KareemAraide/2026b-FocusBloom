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
      expect(
        AppPaletteSettingX.fromFirestore('green'),
        AppPaletteSetting.green,
      );
      expect(
        AppPaletteSettingX.fromFirestore('purple'),
        AppPaletteSetting.purple,
      );
      expect(AppPaletteSettingX.fromFirestore('pink'), AppPaletteSetting.pink);
      expect(
        AppPaletteSettingX.fromFirestore('orange'),
        AppPaletteSetting.orange,
      );
      expect(
        AppPaletteSettingX.fromFirestore('custom'),
        AppPaletteSetting.custom,
      );
    });

    test('fromFirestore defaults to blue for unknown values', () {
      expect(
        AppPaletteSettingX.fromFirestore('unknown'),
        AppPaletteSetting.blue,
      );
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

  group('HomeFeedFilter extensions', () {
    test('firestoreValue encodes all filters', () {
      expect(HomeFeedFilter.today.firestoreValue, 'today');
      expect(HomeFeedFilter.tomorrow.firestoreValue, 'tomorrow');
      expect(HomeFeedFilter.week.firestoreValue, 'week');
      expect(HomeFeedFilter.custom.firestoreValue, 'custom');
      expect(HomeFeedFilter.all.firestoreValue, 'all');
    });

    test('label displays all filters', () {
      expect(HomeFeedFilter.today.label, 'Today');
      expect(HomeFeedFilter.tomorrow.label, 'Tomorrow');
      expect(HomeFeedFilter.week.label, 'This Week');
      expect(HomeFeedFilter.custom.label, 'Custom');
      expect(HomeFeedFilter.all.label, 'All');
    });

    test('fromFirestore decodes correctly', () {
      expect(HomeFeedFilterX.fromFirestore('today'), HomeFeedFilter.today);
      expect(
        HomeFeedFilterX.fromFirestore('tomorrow'),
        HomeFeedFilter.tomorrow,
      );
      expect(HomeFeedFilterX.fromFirestore('week'), HomeFeedFilter.week);
      expect(HomeFeedFilterX.fromFirestore('custom'), HomeFeedFilter.custom);
      expect(HomeFeedFilterX.fromFirestore('all'), HomeFeedFilter.all);
    });

    test('fromFirestore defaults to today for unknown/null values', () {
      expect(HomeFeedFilterX.fromFirestore('unknown'), HomeFeedFilter.today);
      expect(HomeFeedFilterX.fromFirestore(null), HomeFeedFilter.today);
    });
  });

  group('AppSettings avatar skins', () {
    test('serializes selected skin package to Firestore', () {
      final settings = AppSettings.defaults.copyWith(
        selectedSkinPackageId: 'project_orion',
      );

      final map = settings.toFirestoreMap();

      expect(map['skinPackageSelection'], {'skinPackageId': 'project_orion'});
    });

    test('deserializes selected skin package from Firestore', () {
      final settings = AppSettings.fromFirestoreMap({
        'skinPackageSelection': {'skinPackageId': 'project_orion'},
      });

      expect(settings.selectedSkinPackageId, 'project_orion');
    });

    test('falls back to Orion for invalid skin package values', () {
      final settings = AppSettings.fromFirestoreMap({
        'skinPackageSelection': {'skinPackageId': 'unknown'},
      });

      expect(settings.selectedSkinPackageId, 'orion');
    });
  });
}
