import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/focus_task_tile.dart';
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
  final TextEditingController _homeFeedCustomDaysController =
      TextEditingController();
  PageRoute<dynamic>? _subscribedRoute;
  late final Stream<List<FocusTask>> _allTasksStream;

  late HomeFeedFilter _selectedFilter;
  late int _customUpcomingDays;
  late HomeFeedFilter _loadedDefaultFilter;
  late int _loadedDefaultCustomUpcomingDays;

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
    _selectedFilter = settings.defaultHomeFeedFilter;
    _customUpcomingDays = settings.defaultHomeFeedCustomUpcomingDays;
    _loadedDefaultFilter = settings.defaultHomeFeedFilter;
    _loadedDefaultCustomUpcomingDays =
        settings.defaultHomeFeedCustomUpcomingDays;
    _homeFeedCustomDaysController.text = _customUpcomingDays.toString();
  }

  void _refreshHomeFeedDefaultsIfNeeded() {
    final settings = AppSettingsStore.instance.settings;
    if (_loadedDefaultFilter == settings.defaultHomeFeedFilter &&
        _loadedDefaultCustomUpcomingDays ==
            settings.defaultHomeFeedCustomUpcomingDays) {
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
    _homeFeedCustomDaysController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  int get _effectiveCustomUpcomingDays {
    return AppSettings.clampHomeFeedCustomUpcomingDays(
      int.tryParse(_homeFeedCustomDaysController.text.trim()) ??
          _customUpcomingDays,
    );
  }

  String get _homeFeedFilterSummary {
    if (_selectedFilter == HomeFeedFilter.custom) {
      return 'Next $_effectiveCustomUpcomingDays day(s)';
    }
    return _selectedFilter.label;
  }

  String _categoryNameFor(
    FocusTask task,
    Map<String, TaskCategory> categoriesById,
  ) {
    return categoriesById[task.categoryId]?.name ?? kDefaultCategoryName;
  }

  Future<void> _handleHomeFeedFilterSelected(HomeFeedFilter filter) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _selectHomeFeedFilter(filter);
  }

  Future<void> _selectHomeFeedFilter(HomeFeedFilter filter) async {
    if (!filter.usesCustomDays) {
      setState(() {
        _selectedFilter = filter;
      });
      return;
    }

    final days = await _askForCustomFeedDays();
    if (days == null || !mounted) return;
    setState(() {
      _selectedFilter = HomeFeedFilter.custom;
      _customUpcomingDays = days;
      _homeFeedCustomDaysController.text = days.toString();
    });
  }

  Future<int?> _askForCustomFeedDays() async {
    return showDialog<int>(
      context: context,
      builder: (context) =>
          _CustomFeedDaysDialog(initialDays: _effectiveCustomUpcomingDays),
    );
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
                        _feedControls(theme),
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

                        _feedControls(theme),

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

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _feedControls(theme),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 320,
                            child: feedTasks.isEmpty
                                ? Center(
                                    child: Text(
                                      'Nothing planned yet',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  )
                                : ListView.separated(
                                    controller: _todayTasksScrollController,
                                    itemCount: feedTasks.length,
                                    itemBuilder: (context, index) {
                                      final task = feedTasks[index];

                                      return FocusTaskTile(
                                        task: task,
                                        categoryName: _categoryNameFor(
                                          task,
                                          categoriesById,
                                        ),
                                        showStartDate: true,
                                        onTap: () => _openTaskActions(
                                          task,
                                          categoryName: _categoryNameFor(
                                            task,
                                            categoriesById,
                                          ),
                                        ),
                                        onToggleComplete: (value) =>
                                            _toggleComplete(task, value),
                                      );
                                    },
                                    separatorBuilder: (context, index) =>
                                        const SizedBox(height: 8),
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

  Widget _feedControls(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Up Next',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _homeFeedFilterSummary,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer.withValues(
                    alpha: 0.72,
                  ),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<HomeFeedFilter>(
              tooltip: 'Filter tasks',
              icon: const Icon(Icons.filter_list_rounded),
              initialValue: _selectedFilter,
              onSelected: (filter) {
                unawaited(_handleHomeFeedFilterSelected(filter));
              },
              itemBuilder: (context) => HomeFeedFilter.values
                  .map(
                    (filter) => PopupMenuItem<HomeFeedFilter>(
                      value: filter,
                      child: Text(filter.label),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ],
      ),
    );
  }

  List<FocusTask> _buildFilteredTasks(List<FocusTask> tasks) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final filtered = tasks.where((task) {
      if (task.completed) return false;

      switch (_selectedFilter) {
        case HomeFeedFilter.today:
          return _sameDay(task.startAt, today);
        case HomeFeedFilter.tomorrow:
          return _sameDay(task.startAt, today.add(const Duration(days: 1)));
        case HomeFeedFilter.week:
          return !task.startAt.isBefore(today) &&
              task.startAt.isBefore(today.add(const Duration(days: 7)));
        case HomeFeedFilter.custom:
          return !task.startAt.isBefore(today) &&
              task.startAt.isBefore(
                today.add(Duration(days: _effectiveCustomUpcomingDays)),
              );
        case HomeFeedFilter.all:
          return true;
      }
    }).toList();

    filtered.sort((a, b) => a.startAt.compareTo(b.startAt));
    return filtered;
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

class _CustomFeedDaysDialog extends StatefulWidget {
  const _CustomFeedDaysDialog({required this.initialDays});

  final int initialDays;

  @override
  State<_CustomFeedDaysDialog> createState() => _CustomFeedDaysDialogState();
}

class _CustomFeedDaysDialogState extends State<_CustomFeedDaysDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialDays.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Custom Feed Range'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Upcoming Days',
          hintText: 'Example: 5',
          border: OutlineInputBorder(),
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = int.tryParse(_controller.text.trim());
            if (parsed == null || parsed <= 0) return;
            Navigator.of(
              context,
            ).pop(AppSettings.clampHomeFeedCustomUpcomingDays(parsed));
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
