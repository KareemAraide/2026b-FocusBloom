import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/rewards/life_momentum_calculator.dart';
import 'package:focusbloom/shared/state/app_life_store.dart';

void main() {
  group('LifeMomentumCalculator', () {
    const calculator = LifeMomentumCalculator();

    test('completion earns more gold at higher life', () {
      final lowLife = calculator.calculate(
        mode: TimerRewardMode.completed,
        totalSeconds: 25 * 60,
        elapsedSeconds: 25 * 60,
        lifeBefore: 10,
      );
      final highLife = calculator.calculate(
        mode: TimerRewardMode.completed,
        totalSeconds: 25 * 60,
        elapsedSeconds: 25 * 60,
        lifeBefore: 90,
      );

      expect(highLife.goldDelta, greaterThan(lowLife.goldDelta));
      expect(lowLife.lifeDelta, greaterThan(0));
      expect(highLife.lifeDelta, greaterThan(0));
    });

    test('stopped completion has reduced reward and life gain', () {
      final completed = calculator.calculate(
        mode: TimerRewardMode.completed,
        totalSeconds: 30 * 60,
        elapsedSeconds: 30 * 60,
        lifeBefore: AppLifeStore.defaultLife,
      );
      final stoppedComplete = calculator.calculate(
        mode: TimerRewardMode.stoppedComplete,
        totalSeconds: 30 * 60,
        elapsedSeconds: 15 * 60,
        lifeBefore: AppLifeStore.defaultLife,
      );

      expect(stoppedComplete.goldDelta, greaterThan(0));
      expect(stoppedComplete.goldDelta, lessThan(completed.goldDelta));
      expect(stoppedComplete.lifeDelta, greaterThan(0));
      expect(stoppedComplete.lifeDelta, lessThan(completed.lifeDelta));
    });

    test('stopped open penalizes low life more strongly', () {
      final highLife = calculator.calculate(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: 25 * 60,
        elapsedSeconds: 5 * 60,
        lifeBefore: 90,
      );
      final lowLife = calculator.calculate(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: 25 * 60,
        elapsedSeconds: 5 * 60,
        lifeBefore: 10,
      );

      expect(lowLife.lifeDelta, lessThan(highLife.lifeDelta));
      expect(lowLife.goldDelta, lessThan(highLife.goldDelta));
    });

    test('stopped open inside grace period leaves economy unchanged', () {
      final result = calculator.calculate(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: 10 * 60,
        elapsedSeconds: 5,
        lifeBefore: AppLifeStore.defaultLife,
      );

      expect(result.goldDelta, 0);
      expect(result.lifeDelta, 0);
    });

    test('same inputs always produce the same reward result', () {
      final solo = calculator.calculate(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: 30 * 60,
        elapsedSeconds: 4 * 60,
        lifeBefore: AppLifeStore.defaultLife,
      );
      final sharedSession = calculator.calculate(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: 30 * 60,
        elapsedSeconds: 4 * 60,
        lifeBefore: AppLifeStore.defaultLife,
      );

      expect(sharedSession.goldDelta, solo.goldDelta);
      expect(sharedSession.lifeDelta, solo.lifeDelta);
      expect(sharedSession.earnMultiplier, solo.earnMultiplier);
      expect(sharedSession.lossMultiplier, solo.lossMultiplier);
      expect(sharedSession.elapsedFraction, solo.elapsedFraction);
      expect(sharedSession.remainingFraction, solo.remainingFraction);
    });

    test('result life after is bounded', () {
      final result = calculator.calculate(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: 60 * 60,
        elapsedSeconds: 60,
        lifeBefore: 1,
      );

      expect(result.lifeAfter, greaterThanOrEqualTo(AppLifeStore.minLife));
      expect(result.lifeAfter, lessThanOrEqualTo(AppLifeStore.maxLife));
    });
  });
}
