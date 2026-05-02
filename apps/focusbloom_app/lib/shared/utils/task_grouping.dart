import '../models/focus_task.dart';
import '../models/task_category.dart';
import '../models/task_list_filter.dart';
import 'task_ordering.dart';

class TaskSection {
  const TaskSection({
    required this.categoryId,
    required this.categoryName,
    required this.tasks,
  });

  final String categoryId;
  final String categoryName;
  final List<FocusTask> tasks;
}

List<TaskSection> buildTaskSections({
  required List<FocusTask> tasks,
  required Map<String, TaskCategory> categoriesById,
  required TaskListFilter filter,
}) {
  final filtered = tasks.where((task) {
    if (filter.completion == CompletionFilter.completed && !task.completed) {
      return false;
    }
    if (filter.completion == CompletionFilter.uncompleted && task.completed) {
      return false;
    }
    if (filter.categoryIds.isNotEmpty &&
        !filter.categoryIds.contains(task.categoryId)) {
      return false;
    }
    return true;
  }).toList(growable: false);

  final grouped = <String, List<FocusTask>>{};
  for (final task in filtered) {
    final categoryId = categoriesById.containsKey(task.categoryId)
        ? task.categoryId
        : kDefaultCategoryId;
    grouped.putIfAbsent(categoryId, () => <FocusTask>[]).add(task);
  }

  final sectionIds = grouped.keys.toList(growable: false)..sort((a, b) {
    if (a == kDefaultCategoryId && b != kDefaultCategoryId) return -1;
    if (a != kDefaultCategoryId && b == kDefaultCategoryId) return 1;
    final aName = categoriesById[a]?.name.toLowerCase() ?? a.toLowerCase();
    final bName = categoriesById[b]?.name.toLowerCase() ?? b.toLowerCase();
    return aName.compareTo(bName);
  });

  return sectionIds.map((id) {
    final sectionTasks = orderTasksForDisplay(grouped[id]!);
    final categoryName = categoriesById[id]?.name ?? kDefaultCategoryName;
    return TaskSection(categoryId: id, categoryName: categoryName, tasks: sectionTasks);
  }).toList(growable: false);
}

