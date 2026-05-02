import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../models/task_category.dart';
import '../../models/task_list_filter.dart';
import '../../utils/task_grouping.dart';
import 'focus_task_tile.dart';

class GroupedTaskListView extends StatelessWidget {
  const GroupedTaskListView({
    required this.tasks,
    required this.categoriesById,
    required this.filter,
    required this.onTaskTap,
    required this.onToggleComplete,
    this.onEdit,
    this.onDelete,
    this.emptyMessage = 'No tasks',
    this.controller,
    this.shrinkWrap = false,
    this.physics,
    this.padding,
    this.onOpenFilters,
    super.key,
  });

  final List<FocusTask> tasks;
  final Map<String, TaskCategory> categoriesById;
  final TaskListFilter filter;
  final ValueChanged<FocusTask> onTaskTap;
  final void Function(FocusTask task, bool value) onToggleComplete;
  final ValueChanged<FocusTask>? onEdit;
  final ValueChanged<FocusTask>? onDelete;
  final String emptyMessage;
  final ScrollController? controller;
  final bool shrinkWrap;
  final ScrollPhysics? physics;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onOpenFilters;

  String _filterSummaryText() {
    final completionText = switch (filter.completion) {
      CompletionFilter.all => 'All',
      CompletionFilter.completed => 'Completed only',
      CompletionFilter.uncompleted => 'Uncompleted only',
    };

    final activeCategoryCount = filter.categoryIds
        .where(categoriesById.containsKey)
        .length;

    final categoriesText = activeCategoryCount == 0
        ? 'All categories'
        : activeCategoryCount == 1
        ? '1 category'
        : '$activeCategoryCount categories';

    if (filter.completion == CompletionFilter.all && activeCategoryCount == 0) {
      return 'All tasks';
    }

    return '$completionText • $categoriesText';
  }

  Widget _buildFilterRow(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _filterSummaryText();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: onOpenFilters,
            icon: const Icon(Icons.filter_alt_outlined, size: 18),
            label: const Text('Filter'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, TaskSection section) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final stats = _categoryProgress(section);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.category_rounded,
                  size: 18,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  section.categoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${stats.percent}% (${stats.completed}/${stats.total})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ],
      ),
    );
  }

  _CategoryProgress _categoryProgress(TaskSection section) {
    final total = tasks
        .where((task) => _resolvedCategoryId(task) == section.categoryId)
        .length;
    final completed = tasks
        .where(
          (task) =>
              _resolvedCategoryId(task) == section.categoryId && task.completed,
        )
        .length;
    final percent = total == 0 ? 0 : ((completed / total) * 100).round();
    return _CategoryProgress(
      total: total,
      completed: completed,
      percent: percent,
    );
  }

  String _resolvedCategoryId(FocusTask task) {
    return categoriesById.containsKey(task.categoryId)
        ? task.categoryId
        : kDefaultCategoryId;
  }

  @override
  Widget build(BuildContext context) {
    final sections = buildTaskSections(
      tasks: tasks,
      categoriesById: categoriesById,
      filter: filter,
    );

    if (sections.isEmpty) {
      return ListView(
        controller: controller,
        shrinkWrap: shrinkWrap,
        physics: physics,
        padding: padding,
        children: [
          if (onOpenFilters != null) _buildFilterRow(context),
          ListTile(
            dense: true,
            leading: const Icon(Icons.event_note_outlined),
            title: Text(emptyMessage),
          ),
        ],
      );
    }

    final widgets = <Widget>[];
    if (onOpenFilters != null) {
      widgets.add(_buildFilterRow(context));
    }
    for (final section in sections) {
      widgets.add(_buildSectionHeader(context, section));
      for (final task in section.tasks) {
        widgets.add(
          FocusTaskTile(
            key: ValueKey(task.id),
            task: task,
            categoryName: section.categoryName,
            onTap: () => onTaskTap(task),
            onToggleComplete: (value) => onToggleComplete(task, value),
            onEdit: onEdit == null ? null : () => onEdit!(task),
            onDelete: onDelete == null ? null : () => onDelete!(task),
          ),
        );
      }
      widgets.add(const SizedBox(height: 6));
    }

    return ListView(
      controller: controller,
      shrinkWrap: shrinkWrap,
      physics: physics,
      padding: padding,
      children: widgets,
    );
  }
}

class _CategoryProgress {
  const _CategoryProgress({
    required this.total,
    required this.completed,
    required this.percent,
  });

  final int total;
  final int completed;
  final int percent;
}
