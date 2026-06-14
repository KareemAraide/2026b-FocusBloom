import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/app_settings.dart';
import 'package:focusbloom/shared/state/app_settings_store.dart';

void main() {
  group('AppSettingsStore', () {
    late AppSettingsStore store;

    setUp(() {
      store = AppSettingsStore.instance;
      store.reset();
    });

    test('initially has default settings and loaded=false', () {
      expect(store.settings, AppSettings.defaults);
      expect(store.loaded, false);
    });

    test('setSettings updates and marks loaded', () {
      final customSettings = AppSettings.defaults.copyWith(
        theme: AppThemeSetting.dark,
      );
      store.setSettings(customSettings);
      expect(store.settings.theme, AppThemeSetting.dark);
      expect(store.loaded, true);
    });

    test('reset restores defaults and marks not loaded', () {
      final customSettings = AppSettings.defaults.copyWith(
        palette: AppPaletteSetting.purple,
      );
      store.setSettings(customSettings);
      expect(store.loaded, true);
      store.reset();
      expect(store.settings, AppSettings.defaults);
      expect(store.loaded, false);
    });

    test('preserves all settings fields after setSettings', () {
      final customSettings = AppSettings.defaults.copyWith(
        theme: AppThemeSetting.light,
        palette: AppPaletteSetting.pink,
      );
      store.setSettings(customSettings);
      final retrieved = store.settings;
      expect(retrieved.theme, AppThemeSetting.light);
      expect(retrieved.palette, AppPaletteSetting.pink);
    });
  });
}
