import 'package:cloud_firestore/cloud_firestore.dart';

class FocusTask {
  const FocusTask({
    required this.id,
    required this.title,
    required this.description,
    required this.startAt,
    required this.endAt,
    required this.workTimeMinutes,
    required this.completed,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final int workTimeMinutes;
  final bool completed;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  FocusTask copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startAt,
    DateTime? endAt,
    int? workTimeMinutes,
    bool? completed,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return FocusTask(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      workTimeMinutes: workTimeMinutes ?? this.workTimeMinutes,
      completed: completed ?? this.completed,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory FocusTask.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final startAt = _readTimestamp(data['startAt']) ?? DateTime.now();
    final endAt =
        _readTimestamp(data['endAt']) ??
        startAt.add(const Duration(minutes: 30));
    final minutes = data['workTimeMinutes'] is num
        ? (data['workTimeMinutes'] as num).toInt()
        : endAt.difference(startAt).inMinutes.clamp(1, 24 * 60);

    return FocusTask(
      id: doc.id,
      title: (data['title'] as String?)?.trim() ?? '',
      description: (data['description'] as String?)?.trim() ?? '',
      startAt: startAt,
      endAt: endAt,
      workTimeMinutes: minutes,
      completed: data['completed'] == true,
      createdAt: _readTimestamp(data['createdAt']),
      updatedAt: _readTimestamp(data['updatedAt']),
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
    required this.workTimeMinutes,
  });

  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final int workTimeMinutes;
}
