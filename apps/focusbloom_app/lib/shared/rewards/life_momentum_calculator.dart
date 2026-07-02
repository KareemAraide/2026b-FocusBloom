import 'dart:math' as math;

import '../state/app_life_store.dart';

enum TimerRewardMode { completed, stoppedComplete, stoppedOpen }

class TimerEconomyResult {
  const TimerEconomyResult({
    required this.mode,
    required this.totalSeconds,
    required this.elapsedSeconds,
    required this.lifeBefore,
    required this.lifeDelta,
    required this.goldDelta,
    required this.earnMultiplier,
    required this.lossMultiplier,
    required this.elapsedFraction,
    required this.remainingFraction,
  });

  final TimerRewardMode mode;
  final double totalSeconds;
  final double elapsedSeconds;
  final double lifeBefore;
  final double lifeDelta;
  final double goldDelta;
  final double earnMultiplier;
  final double lossMultiplier;
  final double elapsedFraction;
  final double remainingFraction;

  double get lifeAfter => (lifeBefore + lifeDelta)
      .clamp(AppLifeStore.minLife, AppLifeStore.maxLife)
      .toDouble();
}

class LifeMomentumCalculator {
  const LifeMomentumCalculator();

  static const double sadAvatarLifeThreshold = 30;

  static const double minEarnMultiplier = 0.5;
  static const double maxEarnMultiplier = 1.5;
  static const double earnCurve = 1.5;

  static const double minLossMultiplier = 0.25;
  static const double maxLossMultiplier = 2.0;
  static const double lossCurve = 1.5;

  static const double durationScaleMinutes = 25;
  static const double maxLifeGain = 8;
  static const double maxLifeLoss = 12;
  static const double manualCompletionGoldFactor = 0.85;
  static const double manualCompletionLifeFactor = 0.5;
  static const double stoppedOpenPenaltyCurve = 1.2;
  static const double stoppedOpenPenaltyRate = 0.35;

  TimerEconomyResult calculate({
    required TimerRewardMode mode,
    required double totalSeconds,
    required double elapsedSeconds,
    required double lifeBefore,
    double manualCompletionFraction = 0.8,
  }) {
    final safeTotalSeconds = math.max(totalSeconds, 0.0);
    final safeElapsedSeconds = elapsedSeconds
        .clamp(0, safeTotalSeconds)
        .toDouble();
    final safeLife = lifeBefore
        .clamp(AppLifeStore.minLife, AppLifeStore.maxLife)
        .toDouble();
    final elapsedFraction = safeTotalSeconds <= 0
        ? 0.0
        : (safeElapsedSeconds / safeTotalSeconds).clamp(0.0, 1.0).toDouble();
    final remainingFraction = (1 - elapsedFraction).clamp(0.0, 1.0).toDouble();
    final earnMultiplier = earnMultiplierForLife(safeLife);
    final lossMultiplier = lossMultiplierForLife(safeLife);
    final baseGold = safeTotalSeconds / 60.0;

    return switch (mode) {
      TimerRewardMode.completed => TimerEconomyResult(
        mode: mode,
        totalSeconds: safeTotalSeconds,
        elapsedSeconds: safeElapsedSeconds,
        lifeBefore: safeLife,
        lifeDelta: _completionLifeGain(safeTotalSeconds),
        goldDelta: baseGold * earnMultiplier,
        earnMultiplier: earnMultiplier,
        lossMultiplier: lossMultiplier,
        elapsedFraction: elapsedFraction,
        remainingFraction: remainingFraction,
      ),
      TimerRewardMode.stoppedComplete => _stoppedCompleteResult(
        totalSeconds: safeTotalSeconds,
        elapsedSeconds: safeElapsedSeconds,
        lifeBefore: safeLife,
        manualCompletionFraction: manualCompletionFraction,
        elapsedFraction: elapsedFraction,
        remainingFraction: remainingFraction,
        earnMultiplier: earnMultiplier,
        lossMultiplier: lossMultiplier,
        baseGold: baseGold,
      ),
      TimerRewardMode.stoppedOpen => _stoppedOpenResult(
        totalSeconds: safeTotalSeconds,
        elapsedSeconds: safeElapsedSeconds,
        lifeBefore: safeLife,
        elapsedFraction: elapsedFraction,
        remainingFraction: remainingFraction,
        earnMultiplier: earnMultiplier,
        lossMultiplier: lossMultiplier,
        baseGold: baseGold,
      ),
    };
  }

  double earnMultiplierForLife(double life) {
    final normalized = _normalizedLife(life);
    return minEarnMultiplier +
        math.pow(normalized, earnCurve) *
            (maxEarnMultiplier - minEarnMultiplier);
  }

  double lossMultiplierForLife(double life) {
    final normalized = _normalizedLife(life);
    return minLossMultiplier +
        math.pow(1 - normalized, lossCurve) *
            (maxLossMultiplier - minLossMultiplier);
  }

  TimerEconomyResult _stoppedCompleteResult({
    required double totalSeconds,
    required double elapsedSeconds,
    required double lifeBefore,
    required double manualCompletionFraction,
    required double elapsedFraction,
    required double remainingFraction,
    required double earnMultiplier,
    required double lossMultiplier,
    required double baseGold,
  }) {
    final safeCompletionFraction = manualCompletionFraction
        .clamp(0.0, 1.0)
        .toDouble();
    final effectiveCompletion = elapsedFraction * safeCompletionFraction;
    final effectiveSeconds = totalSeconds * effectiveCompletion;
    return TimerEconomyResult(
      mode: TimerRewardMode.stoppedComplete,
      totalSeconds: totalSeconds,
      elapsedSeconds: elapsedSeconds,
      lifeBefore: lifeBefore,
      lifeDelta:
          _completionLifeGain(effectiveSeconds) * manualCompletionLifeFactor,
      goldDelta:
          baseGold *
          effectiveCompletion *
          manualCompletionGoldFactor *
          earnMultiplier,
      earnMultiplier: earnMultiplier,
      lossMultiplier: lossMultiplier,
      elapsedFraction: elapsedFraction,
      remainingFraction: remainingFraction,
    );
  }

  TimerEconomyResult _stoppedOpenResult({
    required double totalSeconds,
    required double elapsedSeconds,
    required double lifeBefore,
    required double elapsedFraction,
    required double remainingFraction,
    required double earnMultiplier,
    required double lossMultiplier,
    required double baseGold,
  }) {
    final graceSeconds = math.min(10.0, totalSeconds * 0.1);
    if (elapsedSeconds <= graceSeconds) {
      return TimerEconomyResult(
        mode: TimerRewardMode.stoppedOpen,
        totalSeconds: totalSeconds,
        elapsedSeconds: elapsedSeconds,
        lifeBefore: lifeBefore,
        lifeDelta: 0,
        goldDelta: 0,
        earnMultiplier: earnMultiplier,
        lossMultiplier: lossMultiplier,
        elapsedFraction: elapsedFraction,
        remainingFraction: remainingFraction,
      );
    }

    final partialGold = baseGold * elapsedFraction * earnMultiplier;
    final penaltyGold =
        baseGold * remainingFraction * stoppedOpenPenaltyRate * lossMultiplier;
    final goldDelta = math.max(partialGold - penaltyGold, -baseGold);
    final lossBase =
        maxLifeLoss *
        _durationWeight(totalSeconds) *
        math.pow(remainingFraction, stoppedOpenPenaltyCurve);
    final lifeLoss = math.min(maxLifeLoss, lossBase * lossMultiplier);

    return TimerEconomyResult(
      mode: TimerRewardMode.stoppedOpen,
      totalSeconds: totalSeconds,
      elapsedSeconds: elapsedSeconds,
      lifeBefore: lifeBefore,
      lifeDelta: -lifeLoss,
      goldDelta: goldDelta,
      earnMultiplier: earnMultiplier,
      lossMultiplier: lossMultiplier,
      elapsedFraction: elapsedFraction,
      remainingFraction: remainingFraction,
    );
  }

  double _completionLifeGain(double seconds) {
    if (seconds <= 0) return 0;
    return maxLifeGain * _durationWeight(seconds);
  }

  double _durationWeight(double seconds) {
    if (seconds <= 0) return 0;
    final minutes = seconds / 60.0;
    return 1 - math.exp(-minutes / durationScaleMinutes);
  }

  double _normalizedLife(double life) {
    return (life / AppLifeStore.maxLife).clamp(0.0, 1.0).toDouble();
  }
}
