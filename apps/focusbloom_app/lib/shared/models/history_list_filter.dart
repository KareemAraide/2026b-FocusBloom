import 'history_event.dart';

class HistoryListFilter {
  const HistoryListFilter({
    this.category = HistoryCategoryFilter.all,
    this.from,
    this.to,
    this.searchQuery = '',
  });

  final HistoryCategoryFilter category;
  final DateTime? from;
  final DateTime? to;
  final String searchQuery;

  String get normalizedSearchQuery => searchQuery.trim().toLowerCase();

  bool get isDefault =>
      category == HistoryCategoryFilter.all &&
      from == null &&
      to == null &&
      normalizedSearchQuery.isEmpty;

  HistoryListFilter copyWith({
    HistoryCategoryFilter? category,
    DateTime? from,
    DateTime? to,
    String? searchQuery,
    bool clearFrom = false,
    bool clearTo = false,
    bool clearSearch = false,
  }) {
    return HistoryListFilter(
      category: category ?? this.category,
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
      searchQuery: clearSearch ? '' : (searchQuery ?? this.searchQuery),
    );
  }
}
