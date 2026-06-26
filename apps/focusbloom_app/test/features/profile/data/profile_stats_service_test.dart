import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/features/profile/data/profile_stats_service.dart';

void main() {
  group('ProfileLevelProgress', () {
    test('starts at level 1 with zero XP', () {
      final progress = ProfileLevelProgress.fromTotalXp(0);

      expect(progress.level, 1);
      expect(progress.xpIntoLevel, 0);
      expect(progress.xpForNextLevel, 100);
      expect(progress.progressFraction, 0);
    });

    test('uses a linear growth curve for next level XP', () {
      expect(ProfileLevelProgress.xpNeededForNextLevel(1), 100);
      expect(ProfileLevelProgress.xpNeededForNextLevel(2), 150);
      expect(ProfileLevelProgress.xpNeededForNextLevel(3), 200);
      expect(ProfileLevelProgress.xpNeededForNextLevel(10), 550);
    });

    test('rolls excess XP into later levels', () {
      final progress = ProfileLevelProgress.fromTotalXp(275);

      expect(progress.level, 3);
      expect(progress.xpIntoLevel, 25);
      expect(progress.xpForNextLevel, 200);
      expect(progress.nextLevel, 4);
      expect(progress.progressFraction, 0.125);
    });

    test('treats negative XP as zero XP', () {
      final progress = ProfileLevelProgress.fromTotalXp(-40);

      expect(progress.level, 1);
      expect(progress.xpIntoLevel, 0);
      expect(progress.xpForNextLevel, 100);
    });
  });
}
