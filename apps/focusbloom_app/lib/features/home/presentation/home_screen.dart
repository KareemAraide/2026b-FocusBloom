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
  String _selectedFilter = 'Today';
  bool _showAllTasks = false;
  bool _showMoreVisible = false;

  @override
  void initState() {
    super.initState();
    _allTasksStream = TaskService.instance.watchAllTasksOrdered();
    _loadHomeFeedDefaults();
    CategoryService.instance.ensureDefaultCategory();
    _todayTasksScrollController.addListener(() {
  if (!_todayTasksScrollController.hasClients) return;

  final max =
      _todayTasksScrollController.position.maxScrollExtent;

  final current =
      _todayTasksScrollController.position.pixels;

  if (current >= max - 20) {
    if (!_showMoreVisible) {
      setState(() {
        _showMoreVisible = true;
      });
    }
  }
});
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

  String _taskDateLabel(DateTime date) {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final taskDay = DateTime(date.year, date.month, date.day);

    if (taskDay == today) {
      return 'Today';
    }

    if (taskDay == today.add(const Duration(days: 1))) {
      return 'Tomorrow';
    }

    return '${date.day}/${date.month}';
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
            const Center(child: HomeAvatar(size: 100)),
            const SizedBox(height: 12),
            Text(
              'Welcome back',
              key: const Key('home_screen_title'),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    Navigator.of(context).pushNamed(AppRoutes.timer);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.timer_outlined, size: 52),
                  ),
                ),

                Container(
                  width: 1,
                  height: 60,
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  color: Colors.grey,
                ),

                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    Navigator.of(context).pushNamed(AppRoutes.aiPlanner);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.auto_awesome, size: 52),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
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
                        const SizedBox(height: 24),

                        _feedHeader(theme),

                        const SizedBox(height: 20),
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
                      final feedTasks = _buildFilteredTasks(tasks);
                      final previewTasks = _showAllTasks
                          ? feedTasks
                          : (feedTasks.length > 3
                                ? feedTasks.take(3).toList()
                                : feedTasks);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _feedHeader(theme),

                          SizedBox(
                            height: _showCompletedToday ? 260 : 320,
                            child: feedTasks.isEmpty
                                ? Center(
                                    child: Text(
                                      'Nothing planned yet',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  )
                                : ListView.separated(
                                    itemCount: previewTasks.length,

                                    itemBuilder: (context, index) {
                                      final task = previewTasks[index];

                                      return Card(
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 8,
                                              ),

                                          title: Text(
                                            task.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),

                                          subtitle: Text(
                                            _taskDateLabel(task.startAt),
                                          ),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),

                                          onTap: () => _openTaskActions(task),
                                        ),
                                      );
                                    },
                                    controller: _todayTasksScrollController,

                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                  ),
                          ),

                          if (feedTasks.length > 3 && _showMoreVisible)
                            Center(
                              child: TextButton(
                                onPressed: () {
                                  setState(() {
                                    _showAllTasks = !_showAllTasks;
                                  });
                                },
                                child: Text(
                                  _showAllTasks ? 'Show Less' : 'Show More',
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
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _feedHeader(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            'Up Next',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),

          Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<String>(
              icon: const Icon(Icons.filter_list_rounded),

              onSelected: (value) {
                setState(() {
                  _selectedFilter = value;
                   _showAllTasks = false;
                   _showMoreVisible = false;
                });
              },

              itemBuilder: (context) => [
                const PopupMenuItem(value: 'Today', child: Text('Today')),

                const PopupMenuItem(value: 'Tomorrow', child: Text('Tomorrow')),

                const PopupMenuItem(value: 'Week', child: Text('This Week')),

                const PopupMenuItem(value: 'All', child: Text('All')),
              ],
            ),
          ),
        ],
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

  List<FocusTask> _buildFilteredTasks(List<FocusTask> tasks) {
    final now = DateTime.now();

    switch (_selectedFilter) {
      case 'Today':
        return tasks.where((task) {
          return !task.completed &&
              task.startAt.year == now.year &&
              task.startAt.month == now.month &&
              task.startAt.day == now.day;
        }).toList();

      case 'Tomorrow':
        final tomorrow = now.add(const Duration(days: 1));

        return tasks.where((task) {
          return !task.completed &&
              task.startAt.year == tomorrow.year &&
              task.startAt.month == tomorrow.month &&
              task.startAt.day == tomorrow.day;
        }).toList();

      case 'Week':
        final weekEnd = now.add(const Duration(days: 7));

        return tasks.where((task) {
          return !task.completed && task.startAt.isBefore(weekEnd);
        }).toList();

      case 'All':
      default:
        return tasks.where((task) => !task.completed).toList();
    }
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
