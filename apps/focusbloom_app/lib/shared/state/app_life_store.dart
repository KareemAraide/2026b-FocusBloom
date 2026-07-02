import 'package:flutter/foundation.dart';

class AppLifeStore extends ChangeNotifier {
  AppLifeStore._();

  static final AppLifeStore instance = AppLifeStore._();

  static const double minLife = 0;
  static const double maxLife = 100;
  static const double defaultLife = 50;

  double _life = defaultLife;

  double get life => _life;
  int get displayLife => _life.round();

  void setLife(double amount) {
    _life = amount.clamp(minLife, maxLife).toDouble();
    notifyListeners();
  }

  double applyLifeDelta(double amount) {
    final previous = _life;
    setLife(_life + amount);
    return _life - previous;
  }

  void reset() {
    setLife(defaultLife);
  }
}
