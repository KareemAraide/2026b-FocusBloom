enum CompletionFilter { all, completed, uncompleted }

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

