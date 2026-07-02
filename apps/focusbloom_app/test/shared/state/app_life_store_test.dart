import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/state/app_life_store.dart';

void main() {
  group('AppLifeStore', () {
    late AppLifeStore store;

    setUp(() {
      store = AppLifeStore.instance;
      store.reset();
    });

    test('starts at default life after reset', () {
      expect(store.life, AppLifeStore.defaultLife);
      expect(store.displayLife, AppLifeStore.defaultLife.round());
    });

    test('setLife clamps to bounds', () {
      store.setLife(150);
      expect(store.life, AppLifeStore.maxLife);

      store.setLife(-20);
      expect(store.life, AppLifeStore.minLife);
    });

    test('applyLifeDelta returns actual bounded delta', () {
      store.setLife(95);
      final positiveDelta = store.applyLifeDelta(10);
      expect(positiveDelta, 5);
      expect(store.life, AppLifeStore.maxLife);

      final negativeDelta = store.applyLifeDelta(-150);
      expect(negativeDelta, -100);
      expect(store.life, AppLifeStore.minLife);
    });
  });
}
