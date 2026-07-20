import 'package:cloud_firestore/cloud_firestore.dart';

import 'task_category.dart';

class FocusTask {
  const FocusTask({
    required this.id,
    required this.title,
    required this.description,
    required this.startAt,
    required this.endAt,
    required this.workTimeSeconds,
    required this.categoryId,
    this.focusModeDefaultEnabled = false,
    this.deadlineAt,
    required this.completed,
    this.completedAt,
    this.createdAt,
    this.updatedAt,
    this.sharedSessionId,
    this.sharedSessionInviteId,
    this.sharedSessionOriginalTaskId,
    this.sharedSessionOwnerUid,
    this.sharedSessionCanEdit = true,
  });

  final String id;
  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final int workTimeSeconds;
  final String categoryId;
  final bool focusModeDefaultEnabled;
  final DateTime? deadlineAt;
  int get workTimeMinutes => (workTimeSeconds / 60).ceil();
  final bool completed;
  final DateTime? completedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? sharedSessionId;
  final String? sharedSessionInviteId;
  final String? sharedSessionOriginalTaskId;
  final String? sharedSessionOwnerUid;
  final bool sharedSessionCanEdit;

  bool get isSharedSessionTask =>
      sharedSessionId != null ||
      sharedSessionInviteId != null ||
      sharedSessionOwnerUid != null;
  bool get canEditDetails => !isSharedSessionTask || sharedSessionCanEdit;

  FocusTask copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startAt,
    DateTime? endAt,
    int? workTimeSeconds,
    String? categoryId,
    bool? focusModeDefaultEnabled,
    DateTime? deadlineAt,
    bool? completed,
    DateTime? completedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? sharedSessionId,
    String? sharedSessionInviteId,
    String? sharedSessionOriginalTaskId,
    String? sharedSessionOwnerUid,
    bool? sharedSessionCanEdit,
  }) {
    return FocusTask(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      workTimeSeconds: workTimeSeconds ?? this.workTimeSeconds,
      categoryId: categoryId ?? this.categoryId,
      focusModeDefaultEnabled:
          focusModeDefaultEnabled ?? this.focusModeDefaultEnabled,
      deadlineAt: deadlineAt ?? this.deadlineAt,
      completed: completed ?? this.completed,
      completedAt: completedAt ?? this.completedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      sharedSessionId: sharedSessionId ?? this.sharedSessionId,
      sharedSessionInviteId:
          sharedSessionInviteId ?? this.sharedSessionInviteId,
      sharedSessionOriginalTaskId:
          sharedSessionOriginalTaskId ?? this.sharedSessionOriginalTaskId,
      sharedSessionOwnerUid:
          sharedSessionOwnerUid ?? this.sharedSessionOwnerUid,
      sharedSessionCanEdit: sharedSessionCanEdit ?? this.sharedSessionCanEdit,
    );
  }

  FocusTask withSharedSessionDetails({
    required String title,
    required String description,
    required DateTime startAt,
    required DateTime endAt,
    required int workTimeSeconds,
    required DateTime? deadlineAt,
    required bool focusModeDefaultEnabled,
    required bool canEdit,
  }) {
    return FocusTask(
      id: id,
      title: title,
      description: description,
      startAt: startAt,
      endAt: endAt,
      workTimeSeconds: workTimeSeconds,
      categoryId: categoryId,
      focusModeDefaultEnabled: focusModeDefaultEnabled,
      deadlineAt: deadlineAt,
      completed: completed,
      completedAt: completedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
      sharedSessionId: sharedSessionId,
      sharedSessionInviteId: sharedSessionInviteId,
      sharedSessionOriginalTaskId: sharedSessionOriginalTaskId,
      sharedSessionOwnerUid: sharedSessionOwnerUid,
      sharedSessionCanEdit: canEdit,
    );
  }

  factory FocusTask.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    return FocusTask.fromMap(id: doc.id, data: doc.data());
  }

  factory FocusTask.fromMap({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final startAt = _readTimestamp(data['startAt']) ?? DateTime.now();
    final endAt =
        _readTimestamp(data['endAt']) ??
        startAt.add(const Duration(minutes: 30));
    final seconds = data['workTimeSeconds'] is num
        ? (data['workTimeSeconds'] as num).toInt()
        : data['workTimeMinutes'] is num
        ? ((data['workTimeMinutes'] as num).toInt() * 60)
        : endAt.difference(startAt).inSeconds.clamp(1, 24 * 60 * 60);

    return FocusTask(
      id: id,
      title: (data['title'] as String?)?.trim() ?? '',
      description: (data['description'] as String?)?.trim() ?? '',
      startAt: startAt,
      endAt: endAt,
      workTimeSeconds: seconds,
      categoryId: ((data['categoryId'] as String?)?.trim().isNotEmpty ?? false)
          ? (data['categoryId'] as String).trim()
          : kDefaultCategoryId,
      focusModeDefaultEnabled: data['focusModeDefaultEnabled'] == true,
      deadlineAt: _readTimestamp(data['deadlineAt']),
      completed: data['completed'] == true,
      completedAt: _readTimestamp(data['completedAt']),
      createdAt: _readTimestamp(data['createdAt']),
      updatedAt: _readTimestamp(data['updatedAt']),
      sharedSessionId:
          ((data['sharedSessionId'] as String?)?.trim().isNotEmpty ?? false)
          ? (data['sharedSessionId'] as String).trim()
          : null,
      sharedSessionInviteId:
          ((data['sharedSessionInviteId'] as String?)?.trim().isNotEmpty ??
              false)
          ? (data['sharedSessionInviteId'] as String).trim()
          : null,
      sharedSessionOriginalTaskId:
          ((data['sharedSessionOriginalTaskId'] as String?)
                  ?.trim()
                  .isNotEmpty ??
              false)
          ? (data['sharedSessionOriginalTaskId'] as String).trim()
          : null,
      sharedSessionOwnerUid:
          ((data['sharedSessionOwnerUid'] as String?)?.trim().isNotEmpty ??
              false)
          ? (data['sharedSessionOwnerUid'] as String).trim()
          : null,
      sharedSessionCanEdit: data['sharedSessionCanEdit'] != false,
    );
  }

  static DateTime? _readTimestamp(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    return null;
  }
}

class TaskDraft {
  const TaskDraft({
    required this.title,
    required this.description,
    required this.startAt,
    required this.endAt,
    required this.workTimeSeconds,
    required this.categoryId,
    this.focusModeDefaultEnabled = false,
    this.deadlineAt,
    this.sharedFriendUids = const <String>[],
    this.pendingSharedFriendUids = const <String>[],
    this.sharedPartners = const <TaskDraftSharedPartner>[],
    this.sharedSessionInviteeCanEdit = false,
  });

  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final int workTimeSeconds;
  final String categoryId;
  final bool focusModeDefaultEnabled;
  final DateTime? deadlineAt;
  final List<String> sharedFriendUids;
  final List<String> pendingSharedFriendUids;
  final List<TaskDraftSharedPartner> sharedPartners;
  final bool sharedSessionInviteeCanEdit;
  int get workTimeMinutes => (workTimeSeconds / 60).ceil();
}

class TaskDraftSharedPartner {
  const TaskDraftSharedPartner({
    required this.uid,
    required this.email,
    this.displayName,
    this.status,
  });

  final String uid;
  final String email;
  final String? displayName;
  final String? status;

  String get displayLabel {
    final name = displayName?.trim();
    return name == null || name.isEmpty ? email : name;
  }

  bool get isHistoricalOnly {
    return status == 'declined' ||
        status == 'rejected' ||
        status == 'left' ||
        status == 'removed' ||
        status == 'deleted';
  }

  String? get statusLabel {
    return switch (status) {
      'pending' => 'Pending invite',
      'willResend' => 'Will resend',
      'willRemove' => 'Will remove',
      'declined' || 'rejected' => 'Declined',
      'left' => 'Left',
      'removed' => 'Removed',
      'deleted' => 'Task deleted',
      _ => null,
    };
  }
}
