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
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../calendar/presentation/task_editor_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  final ScrollController _todayTasksScrollController = ScrollController();
  PageRoute<dynamic>? _subscribedRoute;
  late final Stream<List<FocusTask>> _allTasksStream;

  late bool _homeFeedShowAllTasks;
  late int _homeFeedUpcomingDays;
  late bool _showCompletedToday;

  @override
  void initState() {
    super.initState();
    _allTasksStream = TaskService.instance.watchAllTasksOrdered();
    _loadHomeFeedDefaults();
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

  void _loadHomeFeedDefaults() {
    final settings = AppSettingsStore.instance.settings;
    _homeFeedShowAllTasks = settings.defaultHomeFeedShowAllTasks;
    _homeFeedUpcomingDays = settings.defaultHomeFeedUpcomingDays;
    _showCompletedToday = settings.defaultHomeFeedShowCompletedToday;
  }

  void _refreshHomeFeedDefaultsIfNeeded() {
    final settings = AppSettingsStore.instance.settings;
    if (_homeFeedShowAllTasks == settings.defaultHomeFeedShowAllTasks &&
        _homeFeedUpcomingDays == settings.defaultHomeFeedUpcomingDays &&
        _showCompletedToday == settings.defaultHomeFeedShowCompletedToday) {
      return;
    }
    setState(() {
      _loadHomeFeedDefaults();
    });
  }

  @override
  void didPush() {
    _refreshHomeFeedDefaultsIfNeeded();
  }

  @override
  void didPopNext() {
    _refreshHomeFeedDefaultsIfNeeded();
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
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pushNamed(AppRoutes.aiPlanner);
                      },
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Plan with AI'),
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
                  stream: _allTasksStream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _feedHeader(theme),
                          const SizedBox(height: 10),
                          Text(
                            'Could not load home feed tasks.',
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
                          _feedHeader(theme),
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
                        final feedTasks = _buildUncompletedFeedTasks(
                          tasks: tasks,
                        );
                        final completedToday = _buildCompletedToday(
                          tasks: tasks,
                        );

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _feedHeader(theme),
                            const SizedBox(height: 8),
                            Text(
                              _scopeSummary(feedTasks.length),
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: _showCompletedToday ? 260 : 320,
                              child: feedTasks.isEmpty
                                  ? Center(
                                      child: Text(
                                        'No unfinished tasks in this scope.',
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                    )
                                  : GroupedTaskListView(
                                      controller: _todayTasksScrollController,
                                      tasks: feedTasks,
                                      categoriesById: categoriesById,
                                      filter: const TaskListFilter(
                                        completion:
                                            CompletionFilter.uncompleted,
                                      ),
                                      emptyMessage:
                                          'No unfinished tasks in this scope.',
                                      onTaskTap: (task) => _openTaskActions(
                                        task,
                                        categoryName:
                                            categoriesById[task.categoryId]
                                                ?.name,
                                      ),
                                      showTaskDate: true,
                                      onToggleComplete: _toggleComplete,
                                      onEdit: _openEditTask,
                                      onDelete: _deleteTask,
                                    ),
                            ),
                            if (_showCompletedToday) ...[
                              const SizedBox(height: 12),
                              Text(
                                'Completed Today',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 120,
                                child: completedToday.isEmpty
                                    ? Text(
                                        'No completed tasks today.',
                                        style: theme.textTheme.bodySmall,
                                      )
                                    : GroupedTaskListView(
                                        tasks: completedToday,
                                        categoriesById: categoriesById,
                                        filter: const TaskListFilter(
                                          completion:
                                              CompletionFilter.completed,
                                        ),
                                        shrinkWrap: true,
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        onTaskTap: (task) => _openTaskActions(
                                          task,
                                          categoryName:
                                              categoriesById[task.categoryId]
                                                  ?.name,
                                        ),
                                        onToggleComplete: _toggleComplete,
                                        onEdit: _openEditTask,
                                        onDelete: _deleteTask,
                                      ),
                              ),
                            ],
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

  Widget _feedHeader(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        'Task Feed',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }

  List<FocusTask> _buildUncompletedFeedTasks({required List<FocusTask> tasks}) {
    final filtered = tasks
        .where((task) => !task.completed && _passesScope(task))
        .toList(growable: false);

    final now = DateTime.now();
    filtered.sort((a, b) {
      final aPriority = _statusFor(a, now).priority;
      final bPriority = _statusFor(b, now).priority;
      if (aPriority != bPriority) return aPriority.compareTo(bPriority);
      return a.startAt.compareTo(b.startAt);
    });

    return filtered;
  }

  bool _passesScope(FocusTask task) {
    if (_homeFeedShowAllTasks) return true;
    final now = DateTime.now();
    if (!task.startAt.isAfter(now)) return true;
    final startOfToday = DateTime(now.year, now.month, now.day);
    final endExclusive = startOfToday.add(
      Duration(days: _homeFeedUpcomingDays),
    );
    return task.startAt.isBefore(endExclusive);
  }

  List<FocusTask> _buildCompletedToday({required List<FocusTask> tasks}) {
    final today = DateTime.now();
    final list = tasks
        .where((task) => task.completed && _sameDay(task.startAt, today))
        .toList(growable: false);
    list.sort((a, b) => b.startAt.compareTo(a.startAt));
    return list;
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  _FeedTaskStatus _statusFor(FocusTask task, DateTime now) {
    if (task.completed) return _FeedTaskStatus.completed;
    if (task.startAt.isBefore(now)) {
      final hasEnded = task.endAt.isBefore(now);
      return hasEnded ? _FeedTaskStatus.missed : _FeedTaskStatus.startingNow;
    }
    return _FeedTaskStatus.upcoming;
  }

  String _scopeSummary(int count) {
    if (_homeFeedShowAllTasks) {
      return '$count unfinished tasks • All tasks';
    }
    return '$count unfinished tasks • Next $_homeFeedUpcomingDays day(s)';
  }
}

enum _FeedTaskStatus {
  missed(0),
  startingNow(1),
  upcoming(2),
  completed(3);

  const _FeedTaskStatus(this.priority);
  final int priority;
}
