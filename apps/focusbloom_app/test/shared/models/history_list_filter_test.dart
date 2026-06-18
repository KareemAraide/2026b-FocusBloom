import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/shared/models/history_list_filter.dart';
import 'package:focusbloom/shared/models/history_event.dart';

void main() {
  group('HistoryListFilter', () {
    test('creates filter with default values', () {
      final filter = HistoryListFilter();
      expect(filter.category, HistoryCategoryFilter.all);
      expect(filter.from, isNull);
      expect(filter.to, isNull);
      expect(filter.searchQuery, '');
      expect(filter.normalizedSearchQuery, '');
    });

    test('isDefault returns true for default filter', () {
      expect(HistoryListFilter().isDefault, true);
    });

    test('isDefault returns false when category is specified', () {
      final filter = HistoryListFilter(category: HistoryCategoryFilter.tasks);
      expect(filter.isDefault, false);
    });

    test('isDefault returns false when from date is specified', () {
      final from = DateTime(2025, 1, 1);
      final filter = HistoryListFilter(from: from);
      expect(filter.isDefault, false);
    });

    test('isDefault returns false when to date is specified', () {
      final to = DateTime(2025, 1, 31);
      final filter = HistoryListFilter(to: to);
      expect(filter.isDefault, false);
    });

    test('isDefault returns false when search query is specified', () {
      final filter = HistoryListFilter(searchQuery: 'task');
      expect(filter.isDefault, false);
    });

    test('normalizedSearchQuery trims and lowercases query', () {
      final filter = HistoryListFilter(searchQuery: '  Gold Reward  ');
      expect(filter.normalizedSearchQuery, 'gold reward');
    });

    test('copyWith preserves unchanged fields', () {
      final from = DateTime(2025, 1, 1);
      final to = DateTime(2025, 1, 31);
      final original = HistoryListFilter(
        category: HistoryCategoryFilter.tasks,
        from: from,
        to: to,
        searchQuery: 'reward',
      );
      final updated = original.copyWith(category: HistoryCategoryFilter.avatar);
      expect(updated.category, HistoryCategoryFilter.avatar);
      expect(updated.from, from);
      expect(updated.to, to);
      expect(updated.searchQuery, 'reward');
    });

    test('copyWith clears dates when clearFrom=true', () {
      final original = HistoryListFilter(from: DateTime.now());
      final updated = original.copyWith(clearFrom: true);
      expect(updated.from, isNull);
    });

    test('copyWith clears dates when clearTo=true', () {
      final original = HistoryListFilter(to: DateTime.now());
      final updated = original.copyWith(clearTo: true);
      expect(updated.to, isNull);
    });

    test('copyWith can clear and set in same call', () {
      final original = HistoryListFilter(
        from: DateTime(2025, 1, 1),
        to: DateTime(2025, 1, 31),
      );
      final newFrom = DateTime(2025, 2, 1);
      final updated = original.copyWith(from: newFrom, clearTo: true);
      expect(updated.from, newFrom);
      expect(updated.to, isNull);
    });

    test('copyWith updates and clears search query', () {
      final original = HistoryListFilter(searchQuery: 'avatar');
      final updated = original.copyWith(searchQuery: 'gold');
      expect(updated.searchQuery, 'gold');

      final cleared = updated.copyWith(clearSearch: true);
      expect(cleared.searchQuery, '');
    });
  });
}
