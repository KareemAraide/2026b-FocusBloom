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

  void reset() {
    _preciseGold = 0;
    notifyListeners();
  }
}
