import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ProfileStats {
  const ProfileStats({
    required this.totalFocusSeconds,
    required this.completedFocusSessions,
  });

  final int totalFocusSeconds;
  final int completedFocusSessions;

  int get completedFocusMinutes => totalFocusSeconds ~/ 60;
  int get totalXp => completedFocusMinutes;
  ProfileLevelProgress get levelProgress =>
      ProfileLevelProgress.fromTotalXp(totalXp);
}

class ProfileLevelProgress {
  const ProfileLevelProgress({
    required this.level,
    required this.totalXp,
    required this.xpIntoLevel,
    required this.xpForNextLevel,
  });

  final int level;
  final int totalXp;
  final int xpIntoLevel;
  final int xpForNextLevel;

  int get nextLevel => level + 1;
  double get progressFraction {
    if (xpForNextLevel <= 0) return 0;
    return (xpIntoLevel / xpForNextLevel).clamp(0, 1).toDouble();
  }

  static int xpNeededForNextLevel(int level) {
    final safeLevel = level < 1 ? 1 : level;
    return 100 + ((safeLevel - 1) * 50);
  }

  factory ProfileLevelProgress.fromTotalXp(int totalXp) {
    final safeTotalXp = totalXp < 0 ? 0 : totalXp;
    var level = 1;
    var remainingXp = safeTotalXp;
    var nextLevelXp = xpNeededForNextLevel(level);

    while (remainingXp >= nextLevelXp) {
      remainingXp -= nextLevelXp;
      level++;
      nextLevelXp = xpNeededForNextLevel(level);
    }

    return ProfileLevelProgress(
      level: level,
      totalXp: safeTotalXp,
      xpIntoLevel: remainingXp,
      xpForNextLevel: nextLevelXp,
    );
  }
}

class ProfileStatsService {
  ProfileStatsService._();

  static final ProfileStatsService instance = ProfileStatsService._();
  static const int _batchSize = 200;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  Future<ProfileStats> fetchStats() async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return const ProfileStats(
        totalFocusSeconds: 0,
        completedFocusSessions: 0,
      );
    }

    var totalSeconds = 0;
    var sessions = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;

    while (true) {
      Query<Map<String, dynamic>> query = _users
          .doc(uid)
          .collection('history')
          .orderBy('createdAt', descending: true)
          .limit(_batchSize);
      if (cursor != null) {
        query = query.startAfterDocument(cursor);
      }

      final snapshot = await query.get();
      final docs = snapshot.docs;
      if (docs.isEmpty) break;

      for (final doc in docs) {
        final event = doc.data();
        if (event['type'] != 'timer_reward') continue;
        final data = event['data'];
        if (data is! Map<String, dynamic>) continue;
        final elapsedSeconds = data['elapsedSeconds'];
        if (elapsedSeconds is! num || elapsedSeconds <= 0) continue;
        totalSeconds += elapsedSeconds.round();
        sessions++;
      }

      if (docs.length < _batchSize) break;
      cursor = docs.last;
    }

    return ProfileStats(
      totalFocusSeconds: totalSeconds,
      completedFocusSessions: sessions,
    );
  }
}
