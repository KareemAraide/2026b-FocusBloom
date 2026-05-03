import 'package:flutter/material.dart';

import '../models/app_settings.dart';

class AppSettingsStore extends ChangeNotifier {
  AppSettingsStore._();

  static final AppSettingsStore instance = AppSettingsStore._();

  AppSettings _settings = AppSettings.defaults;
  bool _loaded = false;

  AppSettings get settings => _settings;
  bool get loaded => _loaded;

  void setSettings(AppSettings settings) {
    _settings = settings;
    _loaded = true;
    notifyListeners();
  }

  void reset() {
    _settings = AppSettings.defaults;
    _loaded = false;
    notifyListeners();
  }
}
