import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

class AppConnectivityStore extends ChangeNotifier {
  AppConnectivityStore._();

  static final AppConnectivityStore instance = AppConnectivityStore._();

  bool _isOnline = true;
  bool _isChecking = false;
  Timer? _pollTimer;

  bool get isOnline => _isOnline;
  bool get isOffline => !_isOnline;
  bool get isChecking => _isChecking;

  void start() {
    _pollTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(refreshNow());
    });
    unawaited(refreshNow());
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<bool> refreshNow() async {
    _setChecking(true);
    try {
      final lookup = await InternetAddress.lookup(
        'firebase.google.com',
      ).timeout(const Duration(seconds: 2));
      final online = lookup.any((address) => address.rawAddress.isNotEmpty);
      _setOnline(online);
      return online;
    } catch (_) {
      _setOnline(false);
      return false;
    } finally {
      _setChecking(false);
    }
  }

  void setOnlineForTest(bool value) {
    _setOnline(value);
  }

  void _setOnline(bool value) {
    if (_isOnline == value) return;
    _isOnline = value;
    notifyListeners();
  }

  void _setChecking(bool value) {
    if (_isChecking == value) return;
    _isChecking = value;
    notifyListeners();
  }
}
