import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/focus_task.dart';
import '../models/history_event.dart';
import '../models/history_list_filter.dart';

class HistoryPage {
  const HistoryPage({
    required this.events,
    required this.lastSnapshot,
    required this.hasMore,
  });

  final List<HistoryEvent> events;
  final QueryDocumentSnapshot<Map<String, dynamic>>? lastSnapshot;
  final bool hasMore;
}

class HistoryService {
  HistoryService._();

  static final HistoryService instance = HistoryService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> _historyForUser(String uid) {
    return _users.doc(uid).collection('history');
  }

  Future<HistoryPage> fetchPage({
    required HistoryListFilter filter,
    required int limit,
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return const HistoryPage(
        events: <HistoryEvent>[],
        lastSnapshot: null,
        hasMore: false,
      );
    }

    Query<Map<String, dynamic>> query = _historyForUser(
      uid,
    ).orderBy('createdAt', descending: true);
    final category = filter.category.toCategoryOrNull;
    if (category != null) {
      query = query.where('category', isEqualTo: category.firestoreValue);
    }
    if (filter.from != null) {
      query = query.where(
        'createdAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(filter.from!),
      );
    }
    if (filter.to != null) {
      query = query.where(
        'createdAt',
        isLessThanOrEqualTo: Timestamp.fromDate(filter.to!),
      );
    }
    if (cursor != null) {
      query = query.startAfterDocument(cursor);
    }
    final snapshot = await query.limit(limit).get();
    final docs = snapshot.docs;
    return HistoryPage(
      events: docs.map(HistoryEvent.fromDoc).toList(growable: false),
      lastSnapshot: docs.isNotEmpty ? docs.last : cursor,
      hasMore: docs.length == limit,
    );
  }

  Future<void> logEvent({
    required HistoryEventCategory category,
    required String type,
    required String title,
    required String description,
    Map<String, dynamic> data = const <String, dynamic>{},
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;
    try {
      await _historyForUser(uid).add({
        'category': category.firestoreValue,
        'type': type,
        'title': title,
        'description': description,
        'data': data,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Best-effort logging only.
    }
  }

  Future<void> logTaskCreated({
    required String taskId,
    required TaskDraft draft,
  }) async {
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: 'task_created',
      title: 'Task created: ${draft.title.trim()}',
      description:
          'Start: ${_fmtDateTime(draft.startAt)} • Work: ${_fmtWork(draft.workTimeSeconds)}',
      data: <String, dynamic>{
        'taskId': taskId,
        'taskTitle': draft.title.trim(),
        'startAt': draft.startAt.toIso8601String(),
        'workTimeSeconds': draft.workTimeSeconds,
        'deadlineAt': draft.deadlineAt?.toIso8601String(),
      },
    );
  }

  Future<void> logTaskUpdated({
    required String taskId,
    required String taskTitle,
    required List<String> changedFields,
  }) async {
    if (changedFields.isEmpty) return;
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: 'task_updated',
      title: 'Task updated: ${taskTitle.trim()}',
      description: 'Changed: ${changedFields.join(', ')}',
      data: <String, dynamic>{
        'taskId': taskId,
        'taskTitle': taskTitle.trim(),
        'changedFields': changedFields,
      },
    );
  }

  Future<void> logTaskDeleted({
    required String taskId,
    required String taskTitle,
  }) async {
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: 'task_deleted',
      title: 'Task deleted: ${taskTitle.trim()}',
      description: 'Task removed from list.',
      data: <String, dynamic>{'taskId': taskId, 'taskTitle': taskTitle.trim()},
    );
  }

  Future<void> logTaskCompletionChanged({
    required String taskId,
    required String taskTitle,
    required bool completed,
  }) async {
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: completed ? 'task_completed' : 'task_uncompleted',
      title: completed
          ? 'Task completed: ${taskTitle.trim()}'
          : 'Task marked incomplete: ${taskTitle.trim()}',
      description: completed ? 'Completion recorded.' : 'Completion cleared.',
      data: <String, dynamic>{
        'taskId': taskId,
        'taskTitle': taskTitle.trim(),
        'completed': completed,
      },
    );
  }

  Future<void> logTaskTimerStarted({
    required String taskId,
    required String taskTitle,
    required int plannedWorkTimeSeconds,
  }) async {
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: 'timer_started',
      title: 'Timer started: ${taskTitle.trim()}',
      description: 'Planned work time: ${_fmtWork(plannedWorkTimeSeconds)}',
      data: <String, dynamic>{
        'taskId': taskId,
        'taskTitle': taskTitle.trim(),
        'plannedWorkTimeSeconds': plannedWorkTimeSeconds,
      },
    );
  }

  Future<void> logTimerReward({
    required String timerSource,
    required String stopMode,
    required int elapsedSeconds,
    required double goldEarned,
    String? taskId,
    String? taskTitle,
  }) async {
    final hasTask = taskId != null && taskId.isNotEmpty;
    final timerTitle = hasTask
        ? 'Timer reward: ${taskTitle?.trim().isNotEmpty == true ? taskTitle!.trim() : 'Task'}'
        : 'Timer reward: Standalone session';
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: 'timer_reward',
      title: timerTitle,
      description:
          'Elapsed: ${_fmtWork(elapsedSeconds)} • Stop mode: ${_labelStopMode(stopMode)} • Gold: +${goldEarned.toStringAsFixed(2)}',
      data: <String, dynamic>{
        'timerSource': timerSource,
        'stopMode': stopMode,
        'elapsedSeconds': elapsedSeconds,
        'goldEarned': goldEarned,
        'taskId': taskId,
        'taskTitle': taskTitle,
      },
    );
  }

  Future<void> logGoldTransaction({
    required bool earned,
    required double amount,
    required String source,
    String? itemName,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    final direction = earned ? 'earned' : 'spent';
    await logEvent(
      category: HistoryEventCategory.goldShop,
      type: earned ? 'gold_earned' : 'gold_spent',
      title: earned ? 'Gold earned' : 'Gold spent',
      description: earned
          ? '+${amount.toStringAsFixed(2)} from $source'
          : '-${amount.toStringAsFixed(2)} on ${itemName?.trim().isNotEmpty == true ? itemName!.trim() : source}',
      data: <String, dynamic>{
        'direction': direction,
        'amount': amount,
        'source': source,
        'itemName': itemName,
        ...extra,
      },
    );
  }

  Future<void> logAvatarCustomization({
    required String action,
    required String detail,
  }) async {
    await logEvent(
      category: HistoryEventCategory.avatar,
      type: 'avatar_change',
      title: 'Avatar updated',
      description: '$action: $detail',
      data: <String, dynamic>{'action': action, 'detail': detail},
    );
  }

  Future<void> logUserSettingsUpdated({
    required List<String> changedFields,
    Map<String, dynamic> data = const <String, dynamic>{},
  }) async {
    if (changedFields.isEmpty) return;
    await logEvent(
      category: HistoryEventCategory.userSettings,
      type: 'settings_updated',
      title: 'Settings updated',
      description: 'Changed: ${changedFields.join(', ')}',
      data: <String, dynamic>{
        'changedFields': changedFields,
        ...data,
      },
    );
  }

  Future<void> logUserSettingsReset({
    required List<String> resetFields,
    Map<String, dynamic> data = const <String, dynamic>{},
  }) async {
    await logEvent(
      category: HistoryEventCategory.userSettings,
      type: 'settings_reset',
      title: 'Settings reset to defaults',
      description: resetFields.isEmpty
          ? 'No custom settings were active.'
          : 'Reset: ${resetFields.join(', ')}',
      data: <String, dynamic>{
        'resetFields': resetFields,
        ...data,
      },
    );
  }

  Future<void> logPasswordChanged() async {
    await logEvent(
      category: HistoryEventCategory.userSettings,
      type: 'password_changed',
      title: 'Password changed',
      description: 'Password was updated successfully.',
    );
  }

  Future<void> logSessionEvent({
    required String action,
    String? email,
  }) async {
    final normalized = action.trim().toLowerCase();
    final isLogin = normalized == 'login';
    await logEvent(
      category: HistoryEventCategory.userSettings,
      type: isLogin ? 'session_login' : 'session_logout',
      title: isLogin ? 'Login' : 'Logout',
      description: email?.trim().isNotEmpty == true
          ? 'Account: ${email!.trim()}'
          : 'Account session updated.',
      data: <String, dynamic>{'action': normalized, 'email': email},
    );
  }

  Future<void> logShopPurchase({
    required String itemName,
    required double amountSpent,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    final safeName = itemName.trim().isEmpty ? 'Item' : itemName.trim();
    await logEvent(
      category: HistoryEventCategory.goldShop,
      type: 'shop_purchase',
      title: 'Shop purchase: $safeName',
      description: '-${amountSpent.toStringAsFixed(2)} gold',
      data: <String, dynamic>{
        'itemName': safeName,
        'amountSpent': amountSpent,
        ...extra,
      },
    );
  }

  String _fmtDateTime(DateTime dateTime) {
    final y = dateTime.year.toString().padLeft(4, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final d = dateTime.day.toString().padLeft(2, '0');
    final hh = dateTime.hour.toString().padLeft(2, '0');
    final mm = dateTime.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  String _fmtWork(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final h = (safe ~/ 3600).toString().padLeft(2, '0');
    final m = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '${h}h ${m}m ${s}s';
  }

  String _labelStopMode(String stopMode) {
    return switch (stopMode) {
      'completed' => 'Completed',
      'stopped_open' => 'Stopped (kept open)',
      'stopped_complete' => 'Stopped and completed',
      _ => stopMode,
    };
  }
}
