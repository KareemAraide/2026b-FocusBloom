import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/history_event.dart';

void main() {
  group('HistoryEventCategory extensions', () {
    test('firestoreValue encodes all categories', () {
      expect(HistoryEventCategory.tasks.firestoreValue, 'tasks');
      expect(HistoryEventCategory.goldShop.firestoreValue, 'gold_shop');
      expect(HistoryEventCategory.avatar.firestoreValue, 'avatar');
      expect(HistoryEventCategory.userSettings.firestoreValue, 'user_settings');
    });

    test('label displays all categories', () {
      expect(HistoryEventCategory.tasks.label, 'Tasks');
      expect(HistoryEventCategory.goldShop.label, 'Gold & Shop');
      expect(HistoryEventCategory.avatar.label, 'Avatar Activity');
      expect(HistoryEventCategory.userSettings.label, 'User Settings');
    });

    test('fromFirestore decodes correctly', () {
      expect(
        HistoryEventCategoryX.fromFirestore('tasks'),
        HistoryEventCategory.tasks,
      );
      expect(
        HistoryEventCategoryX.fromFirestore('gold_shop'),
        HistoryEventCategory.goldShop,
      );
      expect(
        HistoryEventCategoryX.fromFirestore('avatar'),
        HistoryEventCategory.avatar,
      );
      expect(
        HistoryEventCategoryX.fromFirestore('user_settings'),
        HistoryEventCategory.userSettings,
      );
    });

    test('fromFirestore defaults to tasks for unknown values', () {
      expect(
        HistoryEventCategoryX.fromFirestore('unknown'),
        HistoryEventCategory.tasks,
      );
      expect(
        HistoryEventCategoryX.fromFirestore(null),
        HistoryEventCategory.tasks,
      );
    });
  });

  group('HistoryCategoryFilter extensions', () {
    test('dropdownOrder has correct order', () {
      expect(HistoryCategoryFilterX.dropdownOrder.length, 5);
      expect(
        HistoryCategoryFilterX.dropdownOrder[0],
        HistoryCategoryFilter.all,
      );
      expect(
        HistoryCategoryFilterX.dropdownOrder[1],
        HistoryCategoryFilter.tasks,
      );
      expect(
        HistoryCategoryFilterX.dropdownOrder[4],
        HistoryCategoryFilter.userSettings,
      );
    });

    test('label displays all filters', () {
      expect(HistoryCategoryFilter.all.label, 'All');
      expect(HistoryCategoryFilter.tasks.label, 'Tasks');
      expect(HistoryCategoryFilter.goldShop.label, 'Gold & Shop');
      expect(HistoryCategoryFilter.avatar.label, 'Avatar Activity');
      expect(HistoryCategoryFilter.userSettings.label, 'User Settings');
    });

    test('toCategoryOrNull returns null for "all"', () {
      expect(HistoryCategoryFilter.all.toCategoryOrNull, isNull);
    });

    test('toCategoryOrNull maps filters to categories', () {
      expect(
        HistoryCategoryFilter.tasks.toCategoryOrNull,
        HistoryEventCategory.tasks,
      );
      expect(
        HistoryCategoryFilter.goldShop.toCategoryOrNull,
        HistoryEventCategory.goldShop,
      );
      expect(
        HistoryCategoryFilter.avatar.toCategoryOrNull,
        HistoryEventCategory.avatar,
      );
      expect(
        HistoryCategoryFilter.userSettings.toCategoryOrNull,
        HistoryEventCategory.userSettings,
      );
    });
  });

  group('HistoryEvent', () {
    test('creates event with all fields', () {
      final createdAt = DateTime(2025, 1, 15, 10);
      final event = HistoryEvent(
        id: 'event-1',
        category: HistoryEventCategory.tasks,
        categories: {HistoryEventCategory.tasks},
        type: 'task_completed',
        title: 'Task Completed',
        description: 'Completed important task',
        createdAt: createdAt,
        data: {'taskId': 'task-1'},
      );
      expect(event.id, 'event-1');
      expect(event.category, HistoryEventCategory.tasks);
      expect(event.type, 'task_completed');
      expect(event.createdAt, createdAt);
    });

    test('handles multiple categories', () {
      final event = HistoryEvent(
        id: 'event-2',
        category: HistoryEventCategory.goldShop,
        categories: {HistoryEventCategory.goldShop, HistoryEventCategory.tasks},
        type: 'reward_earned',
        title: 'Reward Earned',
        description: 'Earned gold for task',
        createdAt: DateTime(2025, 1, 15, 11),
        data: {},
      );
      expect(event.categories.length, 2);
      expect(event.categories.contains(HistoryEventCategory.goldShop), true);
      expect(event.categories.contains(HistoryEventCategory.tasks), true);
    });

    test('stores custom data', () {
      const testData = {'amount': 100, 'type': 'reward'};
      final event = HistoryEvent(
        id: 'event-3',
        category: HistoryEventCategory.avatar,
        categories: {HistoryEventCategory.avatar},
        type: 'avatar_changed',
        title: 'Avatar Changed',
        description: 'Changed to Orion',
        createdAt: DateTime(2025, 1, 15, 12),
        data: testData,
      );
      expect(event.data['amount'], 100);
      expect(event.data['type'], 'reward');
    });

    test(
      'matches search query across title, description, type, and category',
      () {
        final event = HistoryEvent(
          id: 'event-4',
          category: HistoryEventCategory.goldShop,
          categories: {
            HistoryEventCategory.goldShop,
            HistoryEventCategory.tasks,
          },
          type: 'timer_reward',
          title: 'Timer reward: Biology notes',
          description: 'Gold earned after focus session',
          createdAt: DateTime(2025, 1, 15, 13),
          data: const {},
        );

        expect(event.matchesSearch('biology'), true);
        expect(event.matchesSearch('focus session'), true);
        expect(event.matchesSearch('timer_reward'), true);
        expect(event.matchesSearch('gold shop'), true);
        expect(event.matchesSearch('missing'), false);
      },
    );

    test('matches search query across stored data values', () {
      final event = HistoryEvent(
        id: 'event-5',
        category: HistoryEventCategory.tasks,
        categories: {HistoryEventCategory.tasks},
        type: 'task_updated',
        title: 'Task updated',
        description: 'Changed: title',
        createdAt: DateTime(2025, 1, 15, 14),
        data: const {
          'taskTitle': 'Linear algebra homework',
          'changedFields': ['deadline', 'category'],
        },
      );

      expect(event.matchesSearch('linear algebra'), true);
      expect(event.matchesSearch('deadline'), true);
      expect(event.matchesSearch('chemistry'), false);
    });
  });
}
