import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/focus_task.dart';

class TaskService {
  TaskService._();

  static final TaskService instance = TaskService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> _tasksForUser(String uid) {
    return _users.doc(uid).collection('tasks');
  }

  Stream<List<FocusTask>> watchTasksForDay(DateTime day) {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<FocusTask>>.value(const <FocusTask>[]);
    }

    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));

    return _tasksForUser(uid)
        .where('startAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('startAt', isLessThan: Timestamp.fromDate(end))
        .orderBy('startAt')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(FocusTask.fromDoc).toList(growable: false),
        );
  }

  Stream<Map<DateTime, int>> watchTaskCountsForRange(
    DateTime start,
    DateTime endExclusive,
  ) {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<Map<DateTime, int>>.value(const <DateTime, int>{});
    }

    return _tasksForUser(uid)
        .where('startAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('startAt', isLessThan: Timestamp.fromDate(endExclusive))
        .orderBy('startAt')
        .snapshots()
        .map((snapshot) {
          final counts = <DateTime, int>{};
          for (final doc in snapshot.docs) {
            final task = FocusTask.fromDoc(doc);
            final key = DateTime(
              task.startAt.year,
              task.startAt.month,
              task.startAt.day,
            );
            counts[key] = (counts[key] ?? 0) + 1;
          }
          return counts;
        });
  }

  Future<void> createTask(TaskDraft draft) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final now = FieldValue.serverTimestamp();
    await _tasksForUser(uid).add({
      'title': draft.title.trim(),
      'description': draft.description.trim(),
      'startAt': Timestamp.fromDate(draft.startAt),
      'endAt': Timestamp.fromDate(draft.endAt),
      'workTimeMinutes': draft.workTimeMinutes,
      'completed': false,
      'createdAt': now,
      'updatedAt': now,
    });
  }

  Future<void> updateTask({
    required String taskId,
    required TaskDraft draft,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    await _tasksForUser(uid).doc(taskId).set({
      'title': draft.title.trim(),
      'description': draft.description.trim(),
      'startAt': Timestamp.fromDate(draft.startAt),
      'endAt': Timestamp.fromDate(draft.endAt),
      'workTimeMinutes': draft.workTimeMinutes,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteTask(String taskId) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    await _tasksForUser(uid).doc(taskId).delete();
  }

  Future<void> setCompleted({
    required String taskId,
    required bool completed,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    await _tasksForUser(uid).doc(taskId).set({
      'completed': completed,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
