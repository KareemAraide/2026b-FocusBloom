import 'package:flutter/foundation.dart';

import '../../../shared/models/focus_task.dart';

@immutable
class AiPlanDraftItem {
  const AiPlanDraftItem({
    required this.id,
    required this.title,
    required this.description,
    required this.startAt,
    required this.endAt,
    required this.workTimeSeconds,
    required this.categoryId,
    this.deadlineAt,
  });

  final String id;
  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final int workTimeSeconds;
  final String categoryId;
  final DateTime? deadlineAt;

  TaskDraft toTaskDraft() {
    return TaskDraft(
      title: title,
      description: description,
      startAt: startAt,
      endAt: endAt,
      workTimeSeconds: workTimeSeconds,
      categoryId: categoryId,
      deadlineAt: deadlineAt,
    );
  }

  AiPlanDraftItem copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startAt,
    DateTime? endAt,
    int? workTimeSeconds,
    String? categoryId,
    DateTime? deadlineAt,
  }) {
    return AiPlanDraftItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      workTimeSeconds: workTimeSeconds ?? this.workTimeSeconds,
      categoryId: categoryId ?? this.categoryId,
      deadlineAt: deadlineAt ?? this.deadlineAt,
    );
  }

  static AiPlanDraftItem fromTaskDraft({
    required String id,
    required TaskDraft draft,
  }) {
    return AiPlanDraftItem(
      id: id,
      title: draft.title,
      description: draft.description,
      startAt: draft.startAt,
      endAt: draft.endAt,
      workTimeSeconds: draft.workTimeSeconds,
      categoryId: draft.categoryId,
      deadlineAt: draft.deadlineAt,
    );
  }
}
