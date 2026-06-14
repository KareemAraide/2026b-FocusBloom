import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/focus_task.dart';
import 'package:focusbloom/shared/utils/task_ordering.dart';

void main() {
  group('orderTasksForDisplay', () {
    final now = DateTime(2025, 1, 15, 10, 0);

    final uncompletedTask1 = FocusTask(
      id: 'uncompleted-1',
      title: 'First Task',
      description: '',
      startAt: now.add(Duration(hours: 1)),
      endAt: now.add(Duration(hours: 2)),
      workTimeSeconds: 3600,
      categoryId: 'cat-1',
      completed: false,
    );

    final uncompletedTask2 = FocusTask(
      id: 'uncompleted-2',
      title: 'Second Task',
      description: '',
      startAt: now.add(Duration(hours: 3)),
      endAt: now.add(Duration(hours: 4)),
      workTimeSeconds: 3600,
      categoryId: 'cat-1',
      completed: false,
    );

    final completedTask = FocusTask(
      id: 'completed-1',
      title: 'Completed Task',
      description: '',
      startAt: now,
      endAt: now.add(Duration(hours: 1)),
      workTimeSeconds: 3600,
      categoryId: 'cat-1',
      completed: true,
    );

    test('places uncompleted tasks before completed tasks', () {
      final mixed = [completedTask, uncompletedTask1];
      final ordered = orderTasksForDisplay(mixed);
      expect(ordered[0].completed, false);
      expect(ordered[1].completed, true);
    });

    test('sorts uncompleted tasks by startAt time', () {
      final unordered = [uncompletedTask2, uncompletedTask1];
      final ordered = orderTasksForDisplay(unordered);
      expect(ordered[0].id, 'uncompleted-1');
      expect(ordered[1].id, 'uncompleted-2');
    });

    test('returns empty list for empty input', () {
      expect(orderTasksForDisplay([]), isEmpty);
    });

    test('handles single task', () {
      expect(orderTasksForDisplay([uncompletedTask1]).length, 1);
    });

    test('preserves original list (creates new list)', () {
      final original = [uncompletedTask2, uncompletedTask1];
      final originalCopy = [...original];
      orderTasksForDisplay(original);
      expect(original, originalCopy); // original unchanged
    });
  });
}
