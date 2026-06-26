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
      return const ProfileStats(totalFocusSeconds: 0, completedFocusSessions: 0);
    }

    var totalSeconds = 0;
    var sessions = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;

    while (true) {
      Query<Map<String, dynamic>> query = _users
          .doc(uid)
          .collection('history')
          .where('type', isEqualTo: 'timer_reward')
          .orderBy('createdAt', descending: true)
          .limit(_batchSize);
      if (cursor != null) {
        query = query.startAfterDocument(cursor);
      }

      final snapshot = await query.get();
      final docs = snapshot.docs;
      if (docs.isEmpty) break;

      for (final doc in docs) {
        final data = doc.data()['data'];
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
