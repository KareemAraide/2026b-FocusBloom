import 'package:flutter/material.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/screens/task_editor_screen.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../../shared/utils/task_title_formatter.dart';
import '../../shared_sessions/models/shared_session_lobby_request.dart';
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

  Future<void> _openEditTask(BuildContext context, FocusTask task) async {
    final latestTask = await TaskService.instance.getTaskById(task.id) ?? task;
    if (!context.mounted) return;
    await showTaskEditorScreen(
      context: context,
      initialStartAt: latestTask.startAt,
      canEdit: latestTask.canEditDetails,
      initialDraft: TaskDraft(
        title: latestTask.title,
        description: latestTask.description,
        startAt: latestTask.startAt,
        endAt: latestTask.endAt,
        workTimeSeconds: latestTask.workTimeSeconds,
        categoryId: latestTask.categoryId,
        deadlineAt: latestTask.deadlineAt,
      ),
      onStartFocus: latestTask.completed
          ? null
          : () {
              _openFocusForTask(context, latestTask);
            },
      onDelete: () async {
        try {
          await TaskService.instance.deleteTask(latestTask.id);
          if (!context.mounted) return true;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Task deleted.')));
          return true;
        } catch (_) {
          if (!context.mounted) return false;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not delete task.')),
          );
          return false;
        }
      },
      onSave: (draft) async {
        try {
          await TaskService.instance.updateTask(
            taskId: latestTask.id,
            draft: draft,
          );
          if (!context.mounted) return true;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Task updated.')));
          return true;
        } catch (_) {
          if (!context.mounted) return false;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not update task.')),
          );
          return false;
        }
      },
    );
  }

  void _openFocusForTask(BuildContext context, FocusTask task) {
    if (task.isSharedSessionTask) {
      Navigator.of(context).pushNamed(
        AppRoutes.sharedSessionLobby,
        arguments: SharedSessionLobbyRequest(taskId: task.id),
      );
      return;
    }
    Navigator.of(context).pushNamed(
      AppRoutes.timer,
      arguments: TimerLaunchRequest(
        taskId: task.id,
        taskTitle: task.title,
        totalSeconds: task.workTimeSeconds,
        startImmediately: true,
        focusModeEnabled: FocusModeStore.instance.enabled,
      ),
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
                  onTap: () => _openEditTask(context, entry.$2),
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
