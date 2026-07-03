import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DailyFocusStreakService {
  DailyFocusStreakService._();

  static final DailyFocusStreakService instance = DailyFocusStreakService._();
  static const int _historyScanLimit = 1000;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  Stream<int> watchCurrentStreak() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<int>.value(0);
    }

    return _users
        .doc(uid)
        .collection('history')
        .orderBy('createdAt', descending: true)
        .limit(_historyScanLimit)
        .snapshots()
        .map((snapshot) {
          final completedAt = <DateTime>[];
          for (final doc in snapshot.docs) {
            final map = doc.data();
            if (!_isCompletedFocusSession(map)) continue;
            final createdAt = map['createdAt'];
            if (createdAt is Timestamp) {
              completedAt.add(createdAt.toDate());
            }
          }
          return calculateDailyFocusStreak(completedAt);
        });
  }

  static bool _isCompletedFocusSession(Map<String, dynamic> event) {
    if (event['type'] != 'timer_reward') return false;
    final data = event['data'];
    if (data is! Map) return false;

    final stopMode = data['stopMode'];
    if (stopMode != 'completed' && stopMode != 'stopped_complete') {
      return false;
    }

    final elapsedSeconds = data['elapsedSeconds'];
    return elapsedSeconds is num && elapsedSeconds > 0;
  }
}

int calculateDailyFocusStreak(
  Iterable<DateTime> focusSessionCompletedAt, {
  DateTime? now,
}) {
  final completedDays = <DateTime>{
    for (final completedAt in focusSessionCompletedAt)
      _dateOnly(completedAt.toLocal()),
  };
  if (completedDays.isEmpty) return 0;

  final today = _dateOnly((now ?? DateTime.now()).toLocal());
  var cursor = completedDays.contains(today) ? today : _previousDay(today);
  var streak = 0;

  while (completedDays.contains(cursor)) {
    streak++;
    cursor = _previousDay(cursor);
  }

  return streak;
}

DateTime _dateOnly(DateTime value) {
  return DateTime(value.year, value.month, value.day);
}

DateTime _previousDay(DateTime value) {
  return DateTime(value.year, value.month, value.day - 1);
}
