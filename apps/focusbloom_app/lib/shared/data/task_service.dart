import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'category_service.dart';
import 'history_service.dart';
import 'task_notification_service.dart';
import '../models/focus_task.dart';
import '../state/app_connectivity_store.dart';

class TaskService {
  TaskService._();

  static final TaskService instance = TaskService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _sharedSessionInvites =>
      FirebaseFirestore.instance.collection('sharedSessionInvites');

  CollectionReference<Map<String, dynamic>> get _sharedSessions =>
      FirebaseFirestore.instance.collection('sharedSessions');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> _tasksForUser(String uid) {
    return _users.doc(uid).collection('tasks');
  }

  Stream<List<FocusTask>> watchTasksForDay(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));

    return watchAllTasksOrdered().map((tasks) {
      return tasks
          .where(
            (task) =>
                !task.startAt.isBefore(start) && task.startAt.isBefore(end),
          )
          .toList(growable: false);
    });
  }

  Stream<List<FocusTask>> _watchRawAllTasksOrdered(String uid) {
    return _tasksForUser(uid)
        .orderBy('startAt')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(FocusTask.fromDoc).toList(growable: false),
        );
  }

  Stream<List<FocusTask>> watchAllTasksOrdered() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<FocusTask>>.value(const <FocusTask>[]);
    }
    return _combineTasksWithSharedSessionUpdates(
      uid: uid,
      tasks: _watchRawAllTasksOrdered(uid),
    );
  }

  Future<FocusTask?> getTaskById(String taskId) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final snapshot = await _tasksForUser(uid).doc(taskId).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    final task = FocusTask.fromMap(id: snapshot.id, data: data);
    return _applyLatestSharedSessionUpdate(uid: uid, task: task);
  }

  Stream<Map<DateTime, int>> watchTaskCountsForRange(
    DateTime start,
    DateTime endExclusive,
  ) {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<Map<DateTime, int>>.value(const <DateTime, int>{});
    }

    return watchAllTasksOrdered().map((tasks) {
      final counts = <DateTime, int>{};
      for (final task in tasks) {
        if (task.startAt.isBefore(start) ||
            !task.startAt.isBefore(endExclusive)) {
          continue;
        }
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

  Future<String> createTask(TaskDraft draft) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    await CategoryService.instance.ensureDefaultCategory();
    final resolvedCategoryId = await CategoryService.instance
        .ensureCategoryForTask(preferredId: draft.categoryId);
    final now = FieldValue.serverTimestamp();
    final createdRef = await _tasksForUser(uid).add({
      'title': draft.title.trim(),
      'description': draft.description.trim(),
      'startAt': Timestamp.fromDate(draft.startAt),
      'endAt': Timestamp.fromDate(draft.endAt),
      'workTimeSeconds': draft.workTimeSeconds,
      'workTimeMinutes': draft.workTimeMinutes,
      'categoryId': resolvedCategoryId,
      'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
      'deadlineAt': draft.deadlineAt == null
          ? null
          : Timestamp.fromDate(draft.deadlineAt!),
      'completed': false,
      'completedAt': null,
      'createdAt': now,
      'updatedAt': now,
    });
    await HistoryService.instance.logTaskCreated(
      taskId: createdRef.id,
      draft: draft,
    );
    unawaited(TaskNotificationService.instance.resyncForCurrentUser());
    return createdRef.id;
  }

  Future<void> updateTask({
    required String taskId,
    required TaskDraft draft,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final beforeTask = await getTaskById(taskId);
    if (beforeTask?.canEditDetails == false) {
      throw StateError('This shared session cannot be edited.');
    }
    final resolvedCategoryId = await CategoryService.instance
        .ensureCategoryForTask(preferredId: draft.categoryId);
    await _tasksForUser(uid).doc(taskId).set({
      'title': draft.title.trim(),
      'description': draft.description.trim(),
      'startAt': Timestamp.fromDate(draft.startAt),
      'endAt': Timestamp.fromDate(draft.endAt),
      'workTimeSeconds': draft.workTimeSeconds,
      'workTimeMinutes': draft.workTimeMinutes,
      'categoryId': resolvedCategoryId,
      'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
      'canInviteeEdit': draft.sharedSessionInviteeCanEdit,
      'deadlineAt': draft.deadlineAt == null
          ? null
          : Timestamp.fromDate(draft.deadlineAt!),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    try {
      await _syncSharedSessionInviteDetails(
        uid: uid,
        taskId: taskId,
        beforeTask: beforeTask,
        draft: draft,
        resolvedCategoryId: resolvedCategoryId,
      );
    } catch (_) {
      // The task itself was saved. Shared-session metadata will recover through
      // the invite sync path or the next successful edit.
    }

    final changedFields = _changedFields(beforeTask, draft, resolvedCategoryId);
    await HistoryService.instance.logTaskUpdated(
      taskId: taskId,
      taskTitle: draft.title.trim(),
      changedFields: changedFields,
    );
    unawaited(TaskNotificationService.instance.resyncForCurrentUser());
  }

  Future<void> deleteTask(String taskId) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final existingTask = AppConnectivityStore.instance.isOffline
        ? null
        : await getTaskById(taskId);
    if (existingTask != null) {
      await _markSharedSessionTaskDeleted(uid: uid, task: existingTask);
    }
    await _tasksForUser(uid).doc(taskId).delete();
    await HistoryService.instance.logTaskDeleted(
      taskId: taskId,
      taskTitle: existingTask?.title.trim().isNotEmpty == true
          ? existingTask!.title.trim()
          : 'Untitled task',
    );
    unawaited(TaskNotificationService.instance.resyncForCurrentUser());
  }

  Future<void> _markSharedSessionTaskDeleted({
    required String uid,
    required FocusTask task,
  }) async {
    final sharedSessionId = task.sharedSessionId;
    if (sharedSessionId == null || sharedSessionId.isEmpty) return;
    final sessionRef = _sharedSessions.doc(sharedSessionId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(sessionRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;
      final ownerUid = (data['ownerUid'] as String?)?.trim() ?? '';
      final now = FieldValue.serverTimestamp();
      transaction.set(sessionRef, {
        if (ownerUid == uid) ...{
          'status': 'canceled',
          'canceledAt': now,
          'canceledByUid': uid,
        },
        'activeMemberIds': FieldValue.arrayRemove(<String>[uid]),
        'activeParticipantUids': FieldValue.arrayRemove(<String>[uid]),
        'members': {
          uid: {
            'uid': uid,
            'status': 'left',
            'taskStatus': 'deleted',
            'taskId': task.id,
            'deletedAt': now,
            'updatedAt': now,
          },
        },
        'updatedAt': now,
      }, SetOptions(merge: true));
    });
  }

  Future<void> setCompleted({
    required String taskId,
    required bool completed,
    double? actualFocusMinutes,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    final existingTask = await getTaskById(taskId);
    final patch = <String, dynamic>{
      'completed': completed,
      'completedAt': completed ? FieldValue.serverTimestamp() : null,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (actualFocusMinutes != null) {
      patch['actualFocusMinutes'] = FieldValue.increment(actualFocusMinutes);
    }
    await _tasksForUser(uid).doc(taskId).set(patch, SetOptions(merge: true));
    final shouldLogCompletionStateChange = existingTask?.completed != completed;
    if (shouldLogCompletionStateChange) {
      await HistoryService.instance.logTaskCompletionChanged(
        taskId: taskId,
        taskTitle: existingTask?.title.trim().isNotEmpty == true
            ? existingTask!.title.trim()
            : 'Untitled task',
        completed: completed,
      );
    }
    unawaited(TaskNotificationService.instance.resyncForCurrentUser());
  }

  List<String> _changedFields(
    FocusTask? previous,
    TaskDraft next,
    String resolvedCategoryId,
  ) {
    if (previous == null) {
      return const <String>['details'];
    }
    final fields = <String>[];
    if (previous.title.trim() != next.title.trim()) fields.add('title');
    if (previous.description.trim() != next.description.trim()) {
      fields.add('description');
    }
    if (previous.startAt != next.startAt) fields.add('start time');
    if (previous.endAt != next.endAt) fields.add('end time');
    if (previous.workTimeSeconds != next.workTimeSeconds) {
      fields.add('work time');
    }
    if (previous.categoryId != resolvedCategoryId) fields.add('category');
    if (previous.focusModeDefaultEnabled != next.focusModeDefaultEnabled) {
      fields.add('focus mode default');
    }
    if (previous.deadlineAt != next.deadlineAt) fields.add('deadline');
    return fields;
  }

  Stream<Map<String, Map<String, dynamic>>> _watchSharedSessionUpdates(
    String uid,
  ) {
    late final StreamController<Map<String, Map<String, dynamic>>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sessionSub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? inviteSub;
    var sessionUpdates = const <String, Map<String, dynamic>>{};
    var inviteUpdates = const <String, Map<String, dynamic>>{};

    void emit() {
      if (controller.isClosed) return;
      controller.add(<String, Map<String, dynamic>>{
        ...inviteUpdates,
        ...sessionUpdates,
      });
    }

    controller = StreamController<Map<String, Map<String, dynamic>>>(
      onListen: () {
        sessionSub = _sharedSessions
            .where('memberIds', arrayContains: uid)
            .snapshots()
            .listen((snapshot) {
              final updates = <String, Map<String, dynamic>>{};
              for (final doc in snapshot.docs) {
                final data = doc.data();
                updates['session:${doc.id}'] = data;
                final ownerUid = (data['ownerUid'] as String?)?.trim() ?? '';
                final ownerTaskId =
                    (data['ownerTaskId'] as String?)?.trim() ?? '';
                if (ownerUid == uid && ownerTaskId.isNotEmpty) {
                  updates['owner:$ownerTaskId'] = data;
                }
                final member = _readSessionMember(data['members'], uid);
                final memberTaskId =
                    (member?['taskId'] as String?)?.trim() ?? '';
                if (memberTaskId.isNotEmpty) {
                  updates['task:$memberTaskId'] = data;
                }
              }
              sessionUpdates = updates;
              emit();
            }, onError: controller.addError);
        inviteSub = _sharedSessionInvites
            .where('participantIds', arrayContains: uid)
            .snapshots()
            .listen((snapshot) {
              final updates = <String, Map<String, dynamic>>{};
              for (final doc in snapshot.docs) {
                final data = doc.data();
                if (data['status'] != 'accepted') continue;
                final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
                final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
                if (senderUid == uid && ownerTaskId.isNotEmpty) {
                  updates['owner:$ownerTaskId'] = data;
                }
                final receiverUid =
                    (data['receiverUid'] as String?)?.trim() ?? '';
                final receiverTaskId =
                    (data['receiverTaskId'] as String?)?.trim() ?? '';
                if (receiverUid != uid || receiverTaskId.isEmpty) continue;
                updates[doc.id] = data;
              }
              inviteUpdates = updates;
              emit();
            }, onError: controller.addError);
      },
      onCancel: () async {
        await sessionSub?.cancel();
        await inviteSub?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<List<FocusTask>> _combineTasksWithSharedSessionUpdates({
    required String uid,
    required Stream<List<FocusTask>> tasks,
  }) {
    late final StreamController<List<FocusTask>> controller;
    StreamSubscription<List<FocusTask>>? taskSub;
    StreamSubscription<Map<String, Map<String, dynamic>>>? updateSub;
    List<FocusTask>? latestTasks;
    var latestUpdates = const <String, Map<String, dynamic>>{};

    void emit() {
      final currentTasks = latestTasks;
      if (currentTasks == null || controller.isClosed) return;
      final merged =
          currentTasks
              .map((task) => _applySharedSessionUpdate(task, latestUpdates))
              .toList(growable: false)
            ..sort((a, b) => a.startAt.compareTo(b.startAt));
      controller.add(merged);
    }

    controller = StreamController<List<FocusTask>>(
      onListen: () {
        taskSub = tasks.listen((value) {
          latestTasks = value;
          emit();
        }, onError: controller.addError);
        updateSub = _watchSharedSessionUpdates(uid).listen(
          (value) {
            latestUpdates = value;
            emit();
          },
          onError: (_) {
            latestUpdates = const <String, Map<String, dynamic>>{};
            emit();
          },
        );
      },
      onCancel: () async {
        await taskSub?.cancel();
        await updateSub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<FocusTask> _applyLatestSharedSessionUpdate({
    required String uid,
    required FocusTask task,
  }) async {
    final sharedSessionId = task.sharedSessionId;
    if (sharedSessionId != null && sharedSessionId.isNotEmpty) {
      final DocumentSnapshot<Map<String, dynamic>> snapshot;
      try {
        snapshot = await _sharedSessions.doc(sharedSessionId).get();
      } on FirebaseException {
        return task;
      }
      final data = snapshot.data();
      if (snapshot.exists && data != null) {
        return _applySharedSessionUpdate(task, {
          'session:$sharedSessionId': data,
        });
      }
    }
    final inviteId = task.sharedSessionInviteId;
    if (inviteId == null || inviteId.isEmpty) return task;
    final snapshot = await _sharedSessionInvites.doc(inviteId).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return task;
    if (data['status'] != 'accepted') return task;
    if (data['receiverUid'] != uid) return task;
    return _applySharedSessionUpdate(task, {inviteId: data});
  }

  FocusTask _applySharedSessionUpdate(
    FocusTask task,
    Map<String, Map<String, dynamic>> updatesByInviteId,
  ) {
    final inviteId = task.sharedSessionInviteId;
    final sharedSessionId = task.sharedSessionId;
    final data = sharedSessionId != null && sharedSessionId.isNotEmpty
        ? updatesByInviteId['session:$sharedSessionId'] ??
              updatesByInviteId['task:${task.id}'] ??
              updatesByInviteId['owner:${task.id}']
        : inviteId == null || inviteId.isEmpty
        ? updatesByInviteId['owner:${task.id}'] ??
              updatesByInviteId['task:${task.id}']
        : updatesByInviteId[inviteId] ??
              updatesByInviteId['task:${task.id}'] ??
              updatesByInviteId['owner:${task.id}'];
    if (data == null) return task;

    final startAt =
        (data['startAt'] as Timestamp?)?.toDate() ??
        (data['scheduledStartAt'] as Timestamp?)?.toDate();
    final endAt =
        (data['endAt'] as Timestamp?)?.toDate() ??
        (data['scheduledEndAt'] as Timestamp?)?.toDate();
    if (startAt == null || endAt == null) return task;

    final resolvedSharedSessionId =
        ((data['sharedSessionId'] as String?)?.trim().isNotEmpty ?? false)
        ? (data['sharedSessionId'] as String).trim()
        : task.sharedSessionId;

    return task
        .withSharedSessionDetails(
          title: _readSharedTitle(data, fallback: task.title),
          description:
              (data['description'] as String?)?.trim() ??
              (data['taskDescription'] as String?)?.trim() ??
              '',
          startAt: startAt,
          endAt: endAt,
          workTimeSeconds: data['workTimeSeconds'] is num
              ? (data['workTimeSeconds'] as num).toInt()
              : task.workTimeSeconds,
          deadlineAt: (data['deadlineAt'] as Timestamp?)?.toDate(),
          focusModeDefaultEnabled: _readSharedFocusModeDefault(
            task: task,
            data: data,
          ),
          canEdit: task.sharedSessionInviteId == null
              ? true
              : data['canInviteeEdit'] == true,
        )
        .copyWith(sharedSessionId: resolvedSharedSessionId);
  }

  String _readSharedTitle(
    Map<String, dynamic> data, {
    required String fallback,
  }) {
    final title = (data['title'] as String?)?.trim();
    if (title != null && title.isNotEmpty) return title;
    final taskTitle = (data['taskTitle'] as String?)?.trim();
    if (taskTitle != null && taskTitle.isNotEmpty) return taskTitle;
    return fallback;
  }

  bool _readSharedFocusModeDefault({
    required FocusTask task,
    required Map<String, dynamic> data,
  }) {
    if (data['focusModeDefaultEnabled'] is! bool) {
      return task.focusModeDefaultEnabled;
    }
    final sharedUpdatedAt =
        _readTimestamp(data['sharedTaskUpdatedAt']) ??
        _readTimestamp(data['updatedAt']);
    final taskUpdatedAt = task.updatedAt;
    if (taskUpdatedAt != null &&
        sharedUpdatedAt != null &&
        taskUpdatedAt.isAfter(sharedUpdatedAt)) {
      return task.focusModeDefaultEnabled;
    }
    return data['focusModeDefaultEnabled'] == true;
  }

  DateTime? _readTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return null;
  }

  Map<String, dynamic>? _readSessionMember(dynamic value, String uid) {
    if (value is! Map) return null;
    final member = value[uid];
    if (member is! Map) return null;
    return Map<String, dynamic>.from(member);
  }

  Future<void> _syncSharedSessionInviteDetails({
    required String uid,
    required String taskId,
    required FocusTask? beforeTask,
    required TaskDraft draft,
    required String resolvedCategoryId,
  }) async {
    if (beforeTask == null) return;

    final payload = <String, dynamic>{
      'taskTitle': draft.title.trim(),
      'taskDescription': draft.description.trim(),
      'scheduledStartAt': Timestamp.fromDate(draft.startAt),
      'scheduledEndAt': Timestamp.fromDate(draft.endAt),
      'workTimeSeconds': draft.workTimeSeconds,
      'workTimeMinutes': draft.workTimeMinutes,
      'categoryId': resolvedCategoryId,
      'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
      'deadlineAt': draft.deadlineAt == null
          ? null
          : Timestamp.fromDate(draft.deadlineAt!),
      'sharedTaskUpdatedAt': FieldValue.serverTimestamp(),
      'sharedTaskUpdatedByUid': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    final batch = FirebaseFirestore.instance.batch();
    var hasWrites = false;
    final sharedSessionId = beforeTask.sharedSessionId;
    if (sharedSessionId != null && sharedSessionId.isNotEmpty) {
      batch.set(_sharedSessions.doc(sharedSessionId), {
        'title': draft.title.trim(),
        'description': draft.description.trim(),
        'startAt': Timestamp.fromDate(draft.startAt),
        'endAt': Timestamp.fromDate(draft.endAt),
        'workTimeSeconds': draft.workTimeSeconds,
        'workTimeMinutes': draft.workTimeMinutes,
        'categoryId': resolvedCategoryId,
        'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
        'deadlineAt': draft.deadlineAt == null
            ? null
            : Timestamp.fromDate(draft.deadlineAt!),
        'canInviteeEdit': draft.sharedSessionInviteeCanEdit,
        'sharedTaskUpdatedAt': FieldValue.serverTimestamp(),
        'sharedTaskUpdatedByUid': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      hasWrites = true;
    }

    final ownerSnapshot = await _sharedSessionInvites
        .where('participantIds', arrayContains: uid)
        .get();
    for (final doc in ownerSnapshot.docs) {
      final data = doc.data();
      final status = data['status'] as String?;
      if (status == 'rejected' || status == 'canceled') continue;
      if (data['senderUid'] != uid || data['taskId'] != taskId) continue;
      batch.set(doc.reference, payload, SetOptions(merge: true));
      hasWrites = true;
    }
    if (hasWrites) {
      batch.set(_tasksForUser(uid).doc(taskId), {
        'sharedSessionOwnerUid': uid,
        'sharedSessionCanEdit': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } else if (beforeTask.sharedSessionCanEdit &&
        beforeTask.sharedSessionInviteId != null) {
      batch.set(
        _sharedSessionInvites.doc(beforeTask.sharedSessionInviteId),
        payload,
        SetOptions(merge: true),
      );
      hasWrites = true;
    }

    if (hasWrites) {
      await batch.commit();
    }
  }
}
