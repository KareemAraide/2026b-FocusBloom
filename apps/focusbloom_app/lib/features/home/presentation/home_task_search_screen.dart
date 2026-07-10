import 'package:flutter/material.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/utils/task_title_formatter.dart';
import 'home_task_display.dart';
import 'widgets/home_task_card.dart';

class HomeTaskSearchScreen extends StatefulWidget {
  const HomeTaskSearchScreen({required this.categoryNameFor, super.key});

  final String Function(FocusTask, Map<String, TaskCategory>) categoryNameFor;

  @override
  State<HomeTaskSearchScreen> createState() => _HomeTaskSearchScreenState();
}

class _HomeTaskSearchScreenState extends State<HomeTaskSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_handleSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_handleSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _handleSearchChanged() {
    final next = _searchController.text;
    if (next == _query) return;
    setState(() {
      _query = next;
    });
  }

  List<FocusTask> _filterTasks(List<FocusTask> tasks) {
    final normalizedQuery = _query.trim().toLowerCase();
    final sorted = HomeTaskDisplay.sortByDueTime(
      tasks.where((task) => !task.completed),
    );
    if (normalizedQuery.isEmpty) return sorted;
    return sorted
        .where((task) {
          return formatTaskTitle(
            task.title,
          ).toLowerCase().contains(normalizedQuery);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Search Tasks'), centerTitle: true),
      body: DecoratedBox(
        decoration: BoxDecoration(color: colorScheme.surface),
        child: SafeArea(
          child: StreamBuilder<List<FocusTask>>(
            stream: TaskService.instance.watchAllTasksOrdered(),
            builder: (context, snapshot) {
              final tasks = snapshot.data ?? const <FocusTask>[];
              final activeTasks = tasks
                  .where((task) => !task.completed)
                  .toList(growable: false);
              final filteredTasks = _filterTasks(tasks);

              return StreamBuilder<List<TaskCategory>>(
                stream: CategoryService.instance.watchCategories(),
                builder: (context, categorySnapshot) {
                  final categories =
                      categorySnapshot.data ?? const <TaskCategory>[];
                  final categoriesById = {
                    for (final category in categories) category.id: category,
                  };

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
                    children: [
                      _SearchField(controller: _searchController),
                      const SizedBox(height: 18),
                      Text(
                        'ACTIVE TASKS',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _SearchTaskPanel(
                        tasks: filteredTasks,
                        hasAnyTasks: activeTasks.isNotEmpty,
                        loading:
                            snapshot.connectionState == ConnectionState.waiting,
                        hasError: snapshot.hasError,
                        categoriesById: categoriesById,
                        categoryNameFor: widget.categoryNameFor,
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search by task title',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: controller.clear,
              ),
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
    );
  }
}

class _SearchTaskPanel extends StatelessWidget {
  const _SearchTaskPanel({
    required this.tasks,
    required this.hasAnyTasks,
    required this.loading,
    required this.hasError,
    required this.categoriesById,
    required this.categoryNameFor,
  });

  final List<FocusTask> tasks;
  final bool hasAnyTasks;
  final bool loading;
  final bool hasError;
  final Map<String, TaskCategory> categoriesById;
  final String Function(FocusTask, Map<String, TaskCategory>) categoryNameFor;

  String _formatTime(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    final suffix = value.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $suffix';
  }

  String _formatDate(DateTime value) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[value.month - 1]} ${value.day}';
  }

  String _formatDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final hours = safe ~/ 3600;
    final minutes = ((safe % 3600) / 60).round();
    if (hours > 0 && minutes > 0) return '${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h';
    return '${minutes.clamp(1, 59)} min';
  }

  String _dueText(FocusTask task) {
    final due = task.deadlineAt;
    if (due == null) return 'No deadline';
    return 'Due ${_formatDate(due)} ${_formatTime(due)}';
  }

  bool _isOverdue(FocusTask task) {
    final due = task.deadlineAt;
    if (due == null || task.completed) return false;
    return due.isBefore(DateTime.now());
  }

  Future<void> _showTaskDetails(
    BuildContext context,
    FocusTask task,
    String categoryName,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final effectiveCategory = categoryName.trim();
    final dueColor = _isOverdue(task)
        ? colorScheme.error
        : colorScheme.onSurfaceVariant;

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatTaskTitle(task.title),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${_formatDuration(task.workTimeSeconds)} - ',
                      ),
                      TextSpan(
                        text: _dueText(task),
                        style: TextStyle(color: dueColor),
                      ),
                    ],
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (effectiveCategory.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    effectiveCategory,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (task.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    task.description.trim(),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Builder(
        builder: (context) {
          if (loading) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (hasError) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Text(
                'Could not load tasks.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }
          if (tasks.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                hasAnyTasks ? 'No matching tasks' : 'No tasks yet',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }

          return Column(
            children: [
              for (final entry in tasks.indexed) ...[
                HomeTaskCard(
                  task: entry.$2,
                  selectedFilter: HomeFeedFilter.all,
                  categoryName: categoryNameFor(entry.$2, categoriesById),
                  onTap: () => _showTaskDetails(
                    context,
                    entry.$2,
                    categoryNameFor(entry.$2, categoriesById),
                  ),
                  showCompletionControl: false,
                  onToggleComplete: (_) {},
                ),
                if (entry.$1 != tasks.length - 1)
                  Divider(height: 1, color: colorScheme.outlineVariant),
              ],
            ],
          );
        },
      ),
    );
  }
}
