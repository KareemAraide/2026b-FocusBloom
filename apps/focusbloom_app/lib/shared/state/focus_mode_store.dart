import 'package:flutter/foundation.dart';

class FocusModeStore extends ChangeNotifier {
  FocusModeStore._();

  static final FocusModeStore instance = FocusModeStore._();

  static const List<String> mockApps = <String>[
    'Instagram',
    'TikTok',
    'YouTube',
    'X',
    'Facebook',
  ];

  bool _enabled = false;
  Set<String> _blockedApps = <String>{};

  bool get enabled => _enabled;
  Set<String> get blockedApps => <String>{..._blockedApps};
  int get blockedCount => _blockedApps.length;

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
  }

  void setBlockedApps(Set<String> apps) {
    _blockedApps = <String>{...apps};
    notifyListeners();
  }
}
