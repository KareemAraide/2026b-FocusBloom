import 'package:flutter/material.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/task_list_filter.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/grouped_task_list_view.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/presentation/widgets/task_timer_action_sheet.dart';
import '../../../shared/presentation/widgets/task_filters_sheet.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../calendar/presentation/day_task_list_screen.dart';
import '../../calendar/presentation/task_editor_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  final ScrollController _todayTasksScrollController = ScrollController();
  TaskListFilter _filter = AppSettingsStore.instance.settings.defaultTaskFilter;
  PageRoute<dynamic>? _subscribedRoute;
  late final DateTime _today;
  late final Stream<List<FocusTask>> _todayTasksStream;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _todayTasksStream = TaskService.instance.watchTasksForDay(_today);
    CategoryService.instance.ensureDefaultCategory();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  bool get _isFilterDefault =>
      _filter.completion ==
          AppSettingsStore.instance.settings.defaultTaskFilter.completion &&
      _filter.categoryIds.length ==
          AppSettingsStore
              .instance
              .settings
              .defaultTaskFilter
              .categoryIds
              .length &&
      _filter.categoryIds.containsAll(
        AppSettingsStore.instance.settings.defaultTaskFilter.categoryIds,
      );

  void _resetFilterIfNeeded() {
    if (_isFilterDefault || !mounted) return;
    setState(() {
      _filter = AppSettingsStore.instance.settings.defaultTaskFilter;
    });
  }

  @override
  void didPush() {
    _resetFilterIfNeeded();
  }

  @override
  void didPopNext() {
    _resetFilterIfNeeded();
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _todayTasksScrollController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openCreateTodayTask() async {
    final now = DateTime.now();
    final draft = await showTaskEditorDialog(
      context: context,
      initialStartAt: now,
    );
    if (draft == null) return;
    try {
      await TaskService.instance.createTask(draft);
      if (!mounted) return;
      _showMessage('Task created.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not create task.');
    }
  }

  Future<FocusTask?> _openEditTask(FocusTask task) async {
    final draft = await showTaskEditorDialog(
      context: context,
      initialStartAt: task.startAt,
      initialDraft: TaskDraft(
        title: task.title,
        description: task.description,
        startAt: task.startAt,
        endAt: task.endAt,
        workTimeSeconds: task.workTimeSeconds,
        categoryId: task.categoryId,
        deadlineAt: task.deadlineAt,
      ),
    );
    if (draft == null) return null;
    try {
      await TaskService.instance.updateTask(taskId: task.id, draft: draft);
      if (!mounted) return null;
      _showMessage('Task updated.');
      return TaskService.instance.getTaskById(task.id);
    } catch (_) {
      if (!mounted) return null;
      _showMessage('Could not update task.');
      return null;
    }
  }

  Future<void> _toggleComplete(FocusTask task, bool value) async {
    try {
      await TaskService.instance.setCompleted(
        taskId: task.id,
        completed: value,
      );
      if (value) {
        AvatarStateStore.instance.celebrate();
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not update completion state.');
    }
  }

  Future<void> _deleteTask(FocusTask task) async {
    try {
      await TaskService.instance.deleteTask(task.id);
      if (!mounted) return;
      _showMessage('Task deleted.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not delete task.');
    }
  }

  Future<void> _openTaskActions(FocusTask task, {String? categoryName}) async {
    FocusModeSettingsDraft? selectedFocusDraft;
    final action = await showTaskTimerActionSheet(
      context: context,
      task: task,
      onToggleComplete: (value) => _toggleComplete(task, value),
      onEdit: (latestTask) => _openEditTask(latestTask),
      onStartTimerConfigured: (draft) {
        selectedFocusDraft = draft;
      },
      categoryName: categoryName,
    );
    if (action == null) return;
    if (action == TaskActionResult.delete) {
      await _deleteTask(task);
      return;
    }

    try {
      final latestTask = await TaskService.instance.getTaskById(task.id);
      if (latestTask == null) {
        if (!mounted) return;
        _showMessage('This task no longer exists.');
        return;
      }
      if (latestTask.completed) {
        if (!mounted) return;
        _showMessage('This task is already completed.');
        return;
      }
      if (latestTask.workTimeSeconds <= 0) {
        if (!mounted) return;
        _showMessage('Task work time must be greater than 0.');
        return;
      }
      final draft = selectedFocusDraft;
      if (draft != null) {
        final store = FocusModeStore.instance;
        store.setEnabled(draft.enabled);
        store.setStrictMode(draft.strictMode);
        store.setUseDoNotDisturb(draft.useDoNotDisturb);
        store.setTargetRingerMode(draft.targetRingerMode);
        store.setBlockedApps(draft.blockedApps);
      }
      if (!mounted) return;
      await Navigator.of(context).pushNamed(
        AppRoutes.timer,
        arguments: TimerLaunchRequest(
          taskId: latestTask.id,
          taskTitle: latestTask.title,
          totalSeconds: latestTask.workTimeSeconds,
          startImmediately: true,
          focusModeEnabled: draft?.enabled ?? FocusModeStore.instance.enabled,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not start timer from this task.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void openTodayTasks() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DayTaskListScreen(selectedDate: _today),
        ),
      );
    }

    return AppScaffold(
      title: 'FocusBloom',
      currentRoute: AppRoutes.home,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: HomeAvatar(size: 128)),
            const SizedBox(height: 12),
            Text(
              'Welcome back',
              key: const Key('home_screen_title'),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Quick Actions', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pushNamed(AppRoutes.timer);
                      },
                      icon: const Icon(Icons.play_circle_outline),
                      label: const Text('Start Focus Timer'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _openCreateTodayTask,
                      icon: const Icon(Icons.playlist_add_rounded),
                      label: const Text('Create Today Task'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: StreamBuilder<List<FocusTask>>(
                  stream: _todayTasksStream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _todayHeader(theme, openTodayTasks),
                          const SizedBox(height: 10),
                          Text(
                            'Could not load today\'s tasks.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                      );
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _todayHeader(theme, openTodayTasks),
                          const SizedBox(height: 10),
                          const Center(child: CircularProgressIndicator()),
                        ],
                      );
                    }

                    final tasks = snapshot.data ?? const <FocusTask>[];
                    return StreamBuilder<List<TaskCategory>>(
                      stream: CategoryService.instance.watchCategories(),
                      builder: (context, categorySnapshot) {
                        final categories =
                            categorySnapshot.data ?? const <TaskCategory>[];
                        final categoriesById = {
                          for (final category in categories)
                            category.id: category,
                        };

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _todayHeader(theme, openTodayTasks),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 320,
                              child: Scrollbar(
                                controller: _todayTasksScrollController,
                                thumbVisibility: true,
                                child: GroupedTaskListView(
                                  controller: _todayTasksScrollController,
                                  tasks: tasks,
                                  categoriesById: categoriesById,
                                  filter: _filter,
                                  emptyMessage: 'No tasks for today',
                                  onOpenFilters: () async {
                                    final next = await showTaskFiltersSheet(
                                      context: context,
                                      current: _filter,
                                      defaults: AppSettingsStore
                                          .instance
                                          .settings
                                          .defaultTaskFilter,
                                      categories: categories,
                                    );
                                    if (next == null || !mounted) return;
                                    setState(() {
                                      _filter = next;
                                    });
                                  },
                                  onTaskTap: (task) => _openTaskActions(
                                    task,
                                    categoryName:
                                        categoriesById[task.categoryId]?.name,
                                  ),
                                  onToggleComplete: _toggleComplete,
                                  onEdit: _openEditTask,
                                  onDelete: _deleteTask,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _todayHeader(ThemeData theme, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Text(
                    'Today\'s Tasks',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.open_in_new_rounded, size: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
