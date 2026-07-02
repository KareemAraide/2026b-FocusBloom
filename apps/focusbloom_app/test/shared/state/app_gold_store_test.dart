import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/state/app_gold_store.dart';

void main() {
  group('AppGoldStore', () {
    late AppGoldStore store;

    setUp(() {
      store = AppGoldStore.instance;
      store.reset();
    });

    test('initial gold is zero', () {
      expect(store.preciseGold, 0);
      expect(store.displayGold, 0);
    });

    test('setGold updates gold amount', () {
      store.setGold(100.5);
      expect(store.preciseGold, 100.5);
      expect(store.displayGold, 100);
    });

    test('setGold clamps negative amounts to zero', () {
      store.setGold(50);
      store.setGold(-10);
      expect(store.preciseGold, 0);
    });

    test('addGold increases amount', () {
      store.setGold(100);
      store.addGold(50);
      expect(store.preciseGold, 150);
    });

    test('addGold ignores zero or negative amounts', () {
      store.setGold(100);
      store.addGold(0);
      expect(store.preciseGold, 100);
      store.addGold(-10);
      expect(store.preciseGold, 100);
    });

    test('spendGold returns true and deducts amount', () {
      store.setGold(100);
      final success = store.spendGold(30);
      expect(success, true);
      expect(store.preciseGold, 70);
    });

    test('spendGold returns false when insufficient gold', () {
      store.setGold(20);
      final success = store.spendGold(50);
      expect(success, false);
      expect(store.preciseGold, 20); // unchanged
    });

    test('spendGold handles floating-point edge cases', () {
      store.setGold(100);
      final success = store.spendGold(99.9999999);
      expect(success, true);
      expect(store.preciseGold, greaterThan(0.0));
    });

    test('applyGoldDelta returns actual bounded delta', () {
      store.setGold(5);
      expect(store.applyGoldDelta(3), 3);
      expect(store.preciseGold, 8);

      expect(store.applyGoldDelta(-20), -8);
      expect(store.preciseGold, 0);
    });

    test('spendGold clamps result to zero when near-zero', () {
      store.setGold(0.5);
      store.spendGold(0.5);
      expect(store.preciseGold, lessThanOrEqualTo(0));
    });

    test('reset clears gold to zero', () {
      store.setGold(500);
      store.reset();
      expect(store.preciseGold, 0);
      expect(store.displayGold, 0);
    });

    test('displayGold floors precise gold', () {
      store.setGold(42.99);
      expect(store.displayGold, 42);
      store.setGold(42.01);
      expect(store.displayGold, 42);
    });

    test('multiple operations accumulate correctly', () {
      store.setGold(100);
      store.addGold(50);
      expect(store.spendGold(75), true);
      store.addGold(25);
      expect(store.preciseGold, 100);
    });
  });
}
