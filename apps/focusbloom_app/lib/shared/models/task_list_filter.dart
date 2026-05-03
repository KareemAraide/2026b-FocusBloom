enum CompletionFilter { all, completed, uncompleted }

extension CompletionFilterX on CompletionFilter {
  static const List<CompletionFilter> dropdownOrder = <CompletionFilter>[
    CompletionFilter.all,
    CompletionFilter.uncompleted,
    CompletionFilter.completed,
  ];

  String get label => switch (this) {
    CompletionFilter.all => 'All',
    CompletionFilter.uncompleted => 'Uncompleted',
    CompletionFilter.completed => 'Completed',
  };
}

class TaskListFilter {
  const TaskListFilter({
    this.completion = CompletionFilter.all,
    this.categoryIds = const <String>{},
  });

  final CompletionFilter completion;
  final Set<String> categoryIds;

  TaskListFilter copyWith({
    CompletionFilter? completion,
    Set<String>? categoryIds,
  }) {
    return TaskListFilter(
      completion: completion ?? this.completion,
      categoryIds: categoryIds ?? this.categoryIds,
    );
  }
}
