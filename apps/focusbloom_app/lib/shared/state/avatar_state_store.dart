import 'dart:async';

import 'package:flutter/foundation.dart';

enum AvatarMood { idle, focused, happy, sad }

class AvatarStateStore extends ChangeNotifier {
  AvatarStateStore._();

  static final AvatarStateStore instance = AvatarStateStore._();

  AvatarMood _mood = AvatarMood.idle;
  Timer? _happyResetTimer;

  AvatarMood get mood => _mood;

  void setIdle() {
    _setMood(AvatarMood.idle, resetHappyTimer: true);
  }

  void setFocused() {
    _setMood(AvatarMood.focused, resetHappyTimer: true);
  }

  void setSad() {
    _setMood(AvatarMood.sad, resetHappyTimer: true);
  }

  void celebrate({Duration duration = const Duration(seconds: 3)}) {
    _setMood(AvatarMood.happy, resetHappyTimer: true);
    _happyResetTimer = Timer(duration, () {
      _setMood(AvatarMood.idle, resetHappyTimer: false);
    });
  }

  void _setMood(AvatarMood nextMood, {required bool resetHappyTimer}) {
    if (resetHappyTimer) {
      _happyResetTimer?.cancel();
      _happyResetTimer = null;
    }
    if (_mood == nextMood) return;
    _mood = nextMood;
    notifyListeners();
  }
}
