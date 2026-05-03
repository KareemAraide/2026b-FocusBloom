import 'history_event.dart';

class HistoryListFilter {
  const HistoryListFilter({
    this.category = HistoryCategoryFilter.all,
    this.from,
    this.to,
  });

  final HistoryCategoryFilter category;
  final DateTime? from;
  final DateTime? to;

  bool get isDefault =>
      category == HistoryCategoryFilter.all && from == null && to == null;

  HistoryListFilter copyWith({
    HistoryCategoryFilter? category,
    DateTime? from,
    DateTime? to,
    bool clearFrom = false,
    bool clearTo = false,
  }) {
    return HistoryListFilter(
      category: category ?? this.category,
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
    );
  }
}
