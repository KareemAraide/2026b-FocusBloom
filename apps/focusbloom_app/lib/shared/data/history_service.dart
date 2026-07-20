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

    final category = filter.category.toCategoryOrNull;
    final searchQuery = filter.normalizedSearchQuery;
    final events = <HistoryEvent>[];
    QueryDocumentSnapshot<Map<String, dynamic>>? nextCursor = cursor;
    var reachedEnd = false;
    final batchSize = limit < 20 ? 20 : limit;

    while (events.length < limit && !reachedEnd) {
      Query<Map<String, dynamic>> query = _historyForUser(
        uid,
      ).orderBy('createdAt', descending: true);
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
      if (nextCursor != null) {
        query = query.startAfterDocument(nextCursor);
      }

      final snapshot = await query.limit(batchSize).get();
      final docs = snapshot.docs;
      if (docs.isEmpty) {
        reachedEnd = true;
        break;
      }

      var consumedAllDocs = true;
      for (final doc in docs) {
        nextCursor = doc;
        final event = HistoryEvent.fromDoc(doc);
        final matchesCategory =
            category == null || event.categories.contains(category);
        final matchesSearch =
            searchQuery.isEmpty || event.matchesSearch(searchQuery);
        if (matchesCategory && matchesSearch) {
          events.add(event);
          if (events.length == limit) {
            consumedAllDocs = false;
            break;
          }
        }
      }

      if (consumedAllDocs && docs.length < batchSize) {
        reachedEnd = true;
      }
    }

    return HistoryPage(
      events: events,
      lastSnapshot: nextCursor,
      hasMore: !reachedEnd,
    );
  }

  Future<void> logEvent({
    required HistoryEventCategory category,
    List<HistoryEventCategory> additionalCategories =
        const <HistoryEventCategory>[],
    required String type,
    required String title,
    required String description,
    Map<String, dynamic> data = const <String, dynamic>{},
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;
    try {
      final categories = <String>{category.firestoreValue};
      for (final extra in additionalCategories) {
        categories.add(extra.firestoreValue);
      }
      await _historyForUser(uid).add({
        'category': category.firestoreValue,
        'categories': categories.toList(growable: false),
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

  Future<void> logSharedSessionActivity({
    required String taskId,
    required String taskTitle,
    required String actorLabel,
    required String action,
  }) async {
    final actionLabel = switch (action) {
      'started' => 'started focusing',
      'left' => 'left the session',
      'finished' => 'finished the session',
      _ => action,
    };
    await logEvent(
      category: HistoryEventCategory.tasks,
      type: 'shared_session_$action',
      title: 'Shared session: ${taskTitle.trim()}',
      description: '$actorLabel $actionLabel.',
      data: <String, dynamic>{
        'taskId': taskId,
        'taskTitle': taskTitle.trim(),
        'actorLabel': actorLabel,
        'action': action,
        'isSharedSession': true,
      },
    );
  }

  Future<void> logTimerReward({
    required String timerSource,
    required String stopMode,
    required int elapsedSeconds,
    required double goldEarned,
    int? totalSeconds,
    double? elapsedFraction,
    double? remainingFraction,
    double? earnMultiplier,
    double? lossMultiplier,
    double? calculatedGoldDelta,
    double? calculatedLifeDelta,
    double? previousBalance,
    double? newBalance,
    double? lifeDelta,
    double? previousLife,
    double? newLife,
    String? taskId,
    String? taskTitle,
    bool isSharedSession = false,
    String? sharedSessionInviteId,
  }) async {
    final hasTask = taskId != null && taskId.isNotEmpty;
    final timerTitle = hasTask
        ? 'Timer reward: ${taskTitle?.trim().isNotEmpty == true ? taskTitle!.trim() : 'Task'}'
        : 'Timer reward: Standalone session';
    final hasBalanceDelta = previousBalance != null && newBalance != null;
    final balanceText = hasBalanceDelta
        ? ' • Balance: ${previousBalance.toStringAsFixed(2)} -> ${newBalance.toStringAsFixed(2)}'
        : '';
    final lifeText = previousLife != null && newLife != null
        ? ' • Life: ${previousLife.toStringAsFixed(2)} -> ${newLife.toStringAsFixed(2)}'
        : '';
    final goldText = goldEarned >= 0
        ? '+${goldEarned.toStringAsFixed(2)}'
        : goldEarned.toStringAsFixed(2);
    await logEvent(
      category: HistoryEventCategory.tasks,
      additionalCategories: const <HistoryEventCategory>[
        HistoryEventCategory.goldShop,
      ],
      type: 'timer_reward',
      title: timerTitle,
      description:
          'Elapsed: ${_fmtWork(elapsedSeconds)} • Stop mode: ${_labelStopMode(stopMode)} • Gold: $goldText$balanceText$lifeText',
      data: <String, dynamic>{
        'timerSource': timerSource,
        'stopMode': stopMode,
        'elapsedSeconds': elapsedSeconds,
        'totalSeconds': totalSeconds,
        'elapsedFraction': elapsedFraction,
        'remainingFraction': remainingFraction,
        'earnMultiplier': earnMultiplier,
        'lossMultiplier': lossMultiplier,
        'calculatedGoldDelta': calculatedGoldDelta,
        'calculatedLifeDelta': calculatedLifeDelta,
        'goldEarned': goldEarned,
        'previousBalance': previousBalance,
        'newBalance': newBalance,
        'lifeDelta': lifeDelta,
        'previousLife': previousLife,
        'newLife': newLife,
        'taskId': taskId,
        'taskTitle': taskTitle,
        'isSharedSession': isSharedSession,
        'sharedSessionInviteId': sharedSessionInviteId,
      },
    );
  }

  Future<void> logGoldTransaction({
    required bool earned,
    required double amount,
    required String source,
    String? itemName,
    double? previousBalance,
    double? newBalance,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    final direction = earned ? 'earned' : 'spent';
    final hasBalanceDelta = previousBalance != null && newBalance != null;
    final balanceText = hasBalanceDelta
        ? ' • Balance: ${previousBalance.toStringAsFixed(2)} -> ${newBalance.toStringAsFixed(2)}'
        : '';
    await logEvent(
      category: HistoryEventCategory.goldShop,
      type: earned ? 'gold_earned' : 'gold_spent',
      title: earned ? 'Gold earned' : 'Gold spent',
      description: earned
          ? '+${amount.toStringAsFixed(2)} from $source$balanceText'
          : '-${amount.toStringAsFixed(2)} on ${itemName?.trim().isNotEmpty == true ? itemName!.trim() : source}$balanceText',
      data: <String, dynamic>{
        'direction': direction,
        'amount': amount,
        'source': source,
        'itemName': itemName,
        'previousBalance': previousBalance,
        'newBalance': newBalance,
        ...extra,
      },
    );
  }

  Future<void> logAvatarCustomization({
    required String action,
    required String detail,
    String? previousValue,
    String? newValue,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    final normalizedAction = action.trim().isEmpty ? 'update' : action.trim();
    final previousText = previousValue?.trim() ?? '';
    final nextText = newValue?.trim() ?? '';
    final hasBeforeAfter = previousText.isNotEmpty && nextText.isNotEmpty;
    final description = hasBeforeAfter
        ? '$detail\nFrom: $previousText\nTo: $nextText'
        : '$normalizedAction: $detail';
    await logEvent(
      category: HistoryEventCategory.avatar,
      type: 'avatar_change',
      title: 'Avatar updated',
      description: description,
      data: <String, dynamic>{
        'action': normalizedAction,
        'detail': detail,
        'previousValue': previousValue,
        'newValue': newValue,
        ...extra,
      },
    );
  }

  Future<void> logAvatarSkinPackageUnlocked({
    required String itemType,
    required String itemName,
    required String skinPackageId,
    double? amountSpent,
  }) async {
    final safeItemType = itemType.trim().isEmpty ? 'item' : itemType.trim();
    final safeName = itemName.trim().isEmpty ? 'Item' : itemName.trim();
    final title = safeItemType == 'skin_package'
        ? 'Avatar skin unlocked: $safeName'
        : 'Avatar item unlocked: $safeName';
    final detailParts = <String>[
      'Skin package: $skinPackageId',
      if (amountSpent != null) 'Cost: ${amountSpent.toStringAsFixed(2)} gold',
    ];
    await logEvent(
      category: HistoryEventCategory.avatar,
      type: 'avatar_item_unlocked',
      title: title,
      description: detailParts.join(' • '),
      data: <String, dynamic>{
        'action': 'unlock',
        'itemType': safeItemType,
        'itemName': safeName,
        'skinPackageId': skinPackageId,
        'amountSpent': amountSpent,
      },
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
      data: <String, dynamic>{'changedFields': changedFields, ...data},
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
      data: <String, dynamic>{'resetFields': resetFields, ...data},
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

  Future<void> logSessionEvent({required String action, String? email}) async {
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
    double? previousBalance,
    double? newBalance,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    final safeName = itemName.trim().isEmpty ? 'Item' : itemName.trim();
    final hasBalanceDelta = previousBalance != null && newBalance != null;
    final balanceText = hasBalanceDelta
        ? ' • Balance: ${previousBalance.toStringAsFixed(2)} -> ${newBalance.toStringAsFixed(2)}'
        : '';
    await logEvent(
      category: HistoryEventCategory.goldShop,
      type: 'shop_purchase',
      title: 'Shop purchase: $safeName',
      description: '-${amountSpent.toStringAsFixed(2)} gold$balanceText',
      data: <String, dynamic>{
        'itemName': safeName,
        'amountSpent': amountSpent,
        'previousBalance': previousBalance,
        'newBalance': newBalance,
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
