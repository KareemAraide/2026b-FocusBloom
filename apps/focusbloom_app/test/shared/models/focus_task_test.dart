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
        deadlineAt: DateTime(2025, 1, 25),
      );
      expect(updated.startAt, newStart);
      expect(updated.completed, true);
      expect(updated.deadlineAt, isNotNull);
      expect(updated.id, testTask.id); // unchanged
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
  });
}
