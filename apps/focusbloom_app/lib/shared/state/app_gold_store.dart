import 'package:flutter/foundation.dart';

class AppGoldStore extends ChangeNotifier {
  AppGoldStore._();

  static final AppGoldStore instance = AppGoldStore._();

  double _preciseGold = 0;

  double get preciseGold => _preciseGold;
  int get displayGold => _preciseGold.floor();

  void setGold(double amount) {
    _preciseGold = amount < 0 ? 0 : amount;
    notifyListeners();
  }

  void addGold(double amount) {
    if (amount <= 0) return;
    _preciseGold += amount;
    notifyListeners();
  }

  double applyGoldDelta(double amount) {
    final previous = _preciseGold;
    setGold(_preciseGold + amount);
    return _preciseGold - previous;
  }

  bool spendGold(double amount) {
    if (amount <= 0) return true;
    if (_preciseGold + 1e-9 < amount) return false;
    _preciseGold -= amount;
    if (_preciseGold < 0) {
      _preciseGold = 0;
    }
    notifyListeners();
    return true;
  }

  void reset() {
    _preciseGold = 0;
    notifyListeners();
  }
}
