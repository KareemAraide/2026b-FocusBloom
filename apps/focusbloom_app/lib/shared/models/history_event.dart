import 'package:cloud_firestore/cloud_firestore.dart';

enum HistoryEventCategory { tasks, goldShop, avatar }

enum HistoryCategoryFilter { all, tasks, goldShop, avatar }

extension HistoryEventCategoryX on HistoryEventCategory {
  String get firestoreValue => switch (this) {
    HistoryEventCategory.tasks => 'tasks',
    HistoryEventCategory.goldShop => 'gold_shop',
    HistoryEventCategory.avatar => 'avatar',
  };

  String get label => switch (this) {
    HistoryEventCategory.tasks => 'Tasks',
    HistoryEventCategory.goldShop => 'Gold & Shop',
    HistoryEventCategory.avatar => 'Avatar Activity',
  };

  static HistoryEventCategory fromFirestore(String? value) {
    return switch (value) {
      'tasks' => HistoryEventCategory.tasks,
      'gold_shop' => HistoryEventCategory.goldShop,
      'avatar' => HistoryEventCategory.avatar,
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
      ];

  String get label => switch (this) {
    HistoryCategoryFilter.all => 'All',
    HistoryCategoryFilter.tasks => 'Tasks',
    HistoryCategoryFilter.goldShop => 'Gold & Shop',
    HistoryCategoryFilter.avatar => 'Avatar Activity',
  };

  HistoryEventCategory? get toCategoryOrNull => switch (this) {
    HistoryCategoryFilter.all => null,
    HistoryCategoryFilter.tasks => HistoryEventCategory.tasks,
    HistoryCategoryFilter.goldShop => HistoryEventCategory.goldShop,
    HistoryCategoryFilter.avatar => HistoryEventCategory.avatar,
  };
}

class HistoryEvent {
  const HistoryEvent({
    required this.id,
    required this.category,
    required this.type,
    required this.title,
    required this.description,
    required this.createdAt,
    required this.data,
  });

  final String id;
  final HistoryEventCategory category;
  final String type;
  final String title;
  final String description;
  final DateTime createdAt;
  final Map<String, dynamic> data;

  factory HistoryEvent.fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final map = doc.data();
    return HistoryEvent(
      id: doc.id,
      category: HistoryEventCategoryX.fromFirestore(map['category'] as String?),
      type: (map['type'] as String?)?.trim() ?? 'unknown',
      title: (map['title'] as String?)?.trim() ?? 'Activity',
      description: (map['description'] as String?)?.trim() ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      data: (map['data'] is Map<String, dynamic>)
          ? (map['data'] as Map<String, dynamic>)
          : const <String, dynamic>{},
    );
  }
}
