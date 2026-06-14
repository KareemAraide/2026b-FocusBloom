import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/task_list_filter.dart';

void main() {
  group('TaskListFilter', () {
    test('creates filter with default values', () {
      final filter = TaskListFilter();
      expect(filter.completion, CompletionFilter.all);
      expect(filter.categoryIds, isEmpty);
    });

    test('creates filter with custom values', () {
      final catIds = {'cat-1', 'cat-2'};
      final filter = TaskListFilter(
        completion: CompletionFilter.completed,
        categoryIds: catIds,
      );
      expect(filter.completion, CompletionFilter.completed);
      expect(filter.categoryIds, catIds);
    });

    test('copyWith preserves unchanged fields', () {
      final original = TaskListFilter(
        completion: CompletionFilter.uncompleted,
        categoryIds: {'cat-1'},
      );
      final updated = original.copyWith(completion: CompletionFilter.all);
      expect(updated.completion, CompletionFilter.all);
      expect(updated.categoryIds, {'cat-1'});
    });

    test('copyWith overrides categoryIds', () {
      final original = TaskListFilter(categoryIds: {'cat-1'});
      final updated = original.copyWith(categoryIds: {'cat-2', 'cat-3'});
      expect(updated.categoryIds, {'cat-2', 'cat-3'});
    });

    test('CompletionFilter.all label is correct', () {
      expect(CompletionFilter.all.label, 'All');
    });

    test('CompletionFilter.completed label is correct', () {
      expect(CompletionFilter.completed.label, 'Completed');
    });

    test('CompletionFilter.uncompleted label is correct', () {
      expect(CompletionFilter.uncompleted.label, 'Uncompleted');
    });

    test('dropdownOrder contains all completion filters', () {
      expect(CompletionFilterX.dropdownOrder.length, 3);
      expect(CompletionFilterX.dropdownOrder[0], CompletionFilter.all);
    });
  });
}
