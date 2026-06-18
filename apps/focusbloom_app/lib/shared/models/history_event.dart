import 'package:cloud_firestore/cloud_firestore.dart';

enum HistoryEventCategory { tasks, goldShop, avatar, userSettings }

enum HistoryCategoryFilter { all, tasks, goldShop, avatar, userSettings }

extension HistoryEventCategoryX on HistoryEventCategory {
  String get firestoreValue => switch (this) {
    HistoryEventCategory.tasks => 'tasks',
    HistoryEventCategory.goldShop => 'gold_shop',
    HistoryEventCategory.avatar => 'avatar',
    HistoryEventCategory.userSettings => 'user_settings',
  };

  String get label => switch (this) {
    HistoryEventCategory.tasks => 'Tasks',
    HistoryEventCategory.goldShop => 'Gold & Shop',
    HistoryEventCategory.avatar => 'Avatar Activity',
    HistoryEventCategory.userSettings => 'User Settings',
  };

  static HistoryEventCategory fromFirestore(String? value) {
    return switch (value) {
      'tasks' => HistoryEventCategory.tasks,
      'gold_shop' => HistoryEventCategory.goldShop,
      'avatar' => HistoryEventCategory.avatar,
      'user_settings' => HistoryEventCategory.userSettings,
      _ => HistoryEventCategory.tasks,
    };
  }
}

extension HistoryCategoryFilterX on HistoryCategoryFilter {
  static const List<HistoryCategoryFilter> dropdownOrder =
      <HistoryCategoryFilter>[
        HistoryCategoryFilter.all,
        HistoryCategoryFilter.tasks,
        HistoryCategoryFilter.goldShop,
        HistoryCategoryFilter.avatar,
        HistoryCategoryFilter.userSettings,
      ];

  String get label => switch (this) {
    HistoryCategoryFilter.all => 'All',
    HistoryCategoryFilter.tasks => 'Tasks',
    HistoryCategoryFilter.goldShop => 'Gold & Shop',
    HistoryCategoryFilter.avatar => 'Avatar Activity',
    HistoryCategoryFilter.userSettings => 'User Settings',
  };

  HistoryEventCategory? get toCategoryOrNull => switch (this) {
    HistoryCategoryFilter.all => null,
    HistoryCategoryFilter.tasks => HistoryEventCategory.tasks,
    HistoryCategoryFilter.goldShop => HistoryEventCategory.goldShop,
    HistoryCategoryFilter.avatar => HistoryEventCategory.avatar,
    HistoryCategoryFilter.userSettings => HistoryEventCategory.userSettings,
  };
}

class HistoryEvent {
  const HistoryEvent({
    required this.id,
    required this.category,
    required this.categories,
    required this.type,
    required this.title,
    required this.description,
    required this.createdAt,
    required this.data,
  });

  final String id;
  final HistoryEventCategory category;
  final Set<HistoryEventCategory> categories;
  final String type;
  final String title;
  final String description;
  final DateTime createdAt;
  final Map<String, dynamic> data;

  factory HistoryEvent.fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final map = doc.data();
    final primary = HistoryEventCategoryX.fromFirestore(
      map['category'] as String?,
    );
    final categories = <HistoryEventCategory>{primary};
    final rawCategories = map['categories'];
    if (rawCategories is List) {
      for (final raw in rawCategories) {
        final value = raw is String ? raw.trim() : '';
        if (value.isEmpty) continue;
        categories.add(HistoryEventCategoryX.fromFirestore(value));
      }
    }
    return HistoryEvent(
      id: doc.id,
      category: primary,
      categories: categories,
      type: (map['type'] as String?)?.trim() ?? 'unknown',
      title: (map['title'] as String?)?.trim() ?? 'Activity',
      description: (map['description'] as String?)?.trim() ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      data: (map['data'] is Map<String, dynamic>)
          ? (map['data'] as Map<String, dynamic>)
          : const <String, dynamic>{},
    );
  }

  bool matchesSearch(String query) {
    final terms = query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    if (terms.isEmpty) return true;

    final haystack = <String>[
      title,
      description,
      type,
      category.label,
      for (final item in categories) item.label,
      _searchableValue(data),
    ].join(' ').toLowerCase();

    return terms.every(haystack.contains);
  }

  static String _searchableValue(Object? value) {
    if (value == null) return '';
    if (value is Map) {
      return value.entries
          .map((entry) => '${entry.key} ${_searchableValue(entry.value)}')
          .join(' ');
    }
    if (value is Iterable) {
      return value.map(_searchableValue).join(' ');
    }
    return value.toString();
  }
}
