import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/focus_task.dart';

void main() {
  group('FocusTask', () {
    final testTask = FocusTask(
      id: 'task-1',
      title: 'Test Task',
      description: 'A test task',
      startAt: DateTime(2025, 1, 15, 9, 0),
      endAt: DateTime(2025, 1, 15, 10, 0),
      workTimeSeconds: 1800,
      categoryId: 'cat-1',
      completed: false,
    );

    test('workTimeMinutes converts seconds to minutes correctly', () {
      expect(testTask.workTimeMinutes, 30);
    });

    test('workTimeMinutes rounds up partial minutes', () {
      final task = testTask.copyWith(workTimeSeconds: 1850); // 30.83 minutes
      expect(task.workTimeMinutes, 31);
    });

    test('copyWith preserves unchanged fields', () {
      final updated = testTask.copyWith(title: 'Updated Title');
      expect(updated.title, 'Updated Title');
      expect(updated.description, testTask.description);
      expect(updated.workTimeSeconds, testTask.workTimeSeconds);
    });

    test('copyWith allows overriding any field', () {
      final newStart = DateTime(2025, 1, 20, 14, 0);
      final updated = testTask.copyWith(
        startAt: newStart,
        completed: true,
        focusModeDefaultEnabled: true,
        deadlineAt: DateTime(2025, 1, 25),
      );
      expect(updated.startAt, newStart);
      expect(updated.completed, true);
      expect(updated.focusModeDefaultEnabled, true);
      expect(updated.deadlineAt, isNotNull);
      expect(updated.id, testTask.id); // unchanged
    });

    test('focus mode default is false unless saved on the task', () {
      expect(testTask.focusModeDefaultEnabled, false);

      final task = FocusTask.fromMap(
        id: 'focus-default-task',
        data: {
          'title': 'Focus default',
          'startAt': Timestamp.fromDate(DateTime(2026, 7, 14, 10)),
          'endAt': Timestamp.fromDate(DateTime(2026, 7, 14, 11)),
          'workTimeSeconds': 3600,
          'completed': false,
          'focusModeDefaultEnabled': true,
        },
      );

      expect(task.focusModeDefaultEnabled, true);
    });

    test('can construct task with optional fields', () {
      final minimalTask = FocusTask(
        id: 'task-2',
        title: 'Minimal',
        description: '',
        startAt: DateTime.now(),
        endAt: DateTime.now(),
        workTimeSeconds: 0,
        categoryId: 'cat-default',
        completed: false,
      );
      expect(minimalTask.deadlineAt, isNull);
      expect(minimalTask.completedAt, isNull);
    });

    test('fromMap reads shared session edit permission', () {
      final task = FocusTask.fromMap(
        id: 'shared-task',
        data: {
          'title': 'Shared focus',
          'description': 'Pair session',
          'startAt': Timestamp.fromDate(DateTime(2026, 7, 14, 10)),
          'endAt': Timestamp.fromDate(DateTime(2026, 7, 14, 11)),
          'workTimeSeconds': 3600,
          'categoryId': 'default',
          'completed': false,
          'sharedSessionInviteId': 'invite-1',
          'sharedSessionOwnerUid': 'sender-1',
          'sharedSessionCanEdit': false,
        },
      );

      expect(task.isSharedSessionTask, true);
      expect(task.canEditDetails, false);
      expect(task.sharedSessionInviteId, 'invite-1');
      expect(task.sharedSessionOwnerUid, 'sender-1');
    });

    test('owner marked shared session task can still edit details', () {
      final task = FocusTask.fromMap(
        id: 'owner-task',
        data: {
          'title': 'Shared focus',
          'startAt': Timestamp.fromDate(DateTime(2026, 7, 14, 10)),
          'endAt': Timestamp.fromDate(DateTime(2026, 7, 14, 11)),
          'workTimeSeconds': 3600,
          'completed': false,
          'sharedSessionOwnerUid': 'sender-1',
          'sharedSessionCanEdit': true,
        },
      );

      expect(task.isSharedSessionTask, true);
      expect(task.canEditDetails, true);
    });
  });
}
