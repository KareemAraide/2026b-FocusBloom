import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/task_category.dart';

void main() {
  group('TaskCategory', () {
    test('creates category with required fields', () {
      final category = TaskCategory(
        id: 'work',
        name: 'Work',
      );
      expect(category.id, 'work');
      expect(category.name, 'Work');
      expect(category.createdAt, isNull);
      expect(category.updatedAt, isNull);
    });

    test('isDefault returns true for general category', () {
      final category = TaskCategory(
        id: 'general',
        name: 'General',
      );
      expect(category.isDefault, true);
    });

    test('isDefault returns false for non-general categories', () {
      final category = TaskCategory(
        id: 'work',
        name: 'Work',
      );
      expect(category.isDefault, false);
    });

    test('creates category with timestamps', () {
      final now = DateTime.now();
      final category = TaskCategory(
        id: 'personal',
        name: 'Personal',
        createdAt: now,
        updatedAt: now,
      );
      expect(category.createdAt, now);
      expect(category.updatedAt, now);
    });

    test('handles category with special characters in name', () {
      final category = TaskCategory(
        id: 'special',
        name: 'Work & Side Projects',
      );
      expect(category.name, 'Work & Side Projects');
    });

    test('default category constants are defined', () {
      expect(kDefaultCategoryId, 'general');
      expect(kDefaultCategoryName, 'General');
    });
  });
}
