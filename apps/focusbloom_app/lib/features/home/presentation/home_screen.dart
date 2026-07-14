import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/presentation/widgets/task_timer_action_sheet.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../calendar/presentation/task_editor_dialog.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../data/daily_focus_streak_service.dart';
import 'home_task_display.dart';
import 'home_task_search_screen.dart';
import 'widgets/home_create_task_sheet.dart';
import 'widgets/home_create_task_fab.dart';
import 'widgets/home_start_focus_button.dart';
import 'widgets/home_task_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  static const int _taskLoadBatchSize = 4;

  final ScrollController _homeScrollController = ScrollController();
  final TextEditingController _homeFeedCustomDaysController =
      TextEditingController();
  PageRoute<dynamic>? _subscribedRoute;
  late final Stream<List<FocusTask>> _allTasksStream;
  late final Stream<int> _dailyFocusStreakStream;

  late HomeFeedFilter _selectedFilter;
  late int _customUpcomingDays;
  late HomeFeedFilter _loadedDefaultFilter;
  late int _loadedDefaultCustomUpcomingDays;
  int _visibleTaskLimit = _taskLoadBatchSize;
  int _visibleTaskCount = 0;
  bool _loadingMoreTasks = false;

  @override
  void initState() {
    super.initState();
    _homeScrollController.addListener(_handleHomeScroll);
    _allTasksStream = TaskService.instance.watchAllTasksOrdered();
    _dailyFocusStreakStream = DailyFocusStreakService.instance
        .watchCurrentStreak();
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
      _visibleTaskLimit = _taskLoadBatchSize;
    });
  }

  @override
  void didPush() {
    _refreshHomeFeedDefaultsIfNeeded();
    _resetVisibleTaskLimit();
  }

  @override
  void didPopNext() {
    _refreshHomeFeedDefaultsIfNeeded();
    _resetVisibleTaskLimit();
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _homeScrollController.dispose();
    _homeFeedCustomDaysController.dispose();
    super.dispose();
  }

  void _resetVisibleTaskLimit() {
    if (_visibleTaskLimit == _taskLoadBatchSize && !_loadingMoreTasks) return;
    setState(() {
      _visibleTaskLimit = _taskLoadBatchSize;
      _loadingMoreTasks = false;
    });
  }

  void _handleHomeScroll() {
    if (!_homeScrollController.hasClients) return;
    if (_visibleTaskLimit >= _visibleTaskCount) return;
    if (_loadingMoreTasks) return;
    final position = _homeScrollController.position;
    if (position.userScrollDirection != ScrollDirection.reverse) return;
    if (position.extentAfter > 12) return;
    unawaited(_loadMoreVisibleTasks());
  }

  Future<void> _loadMoreVisibleTasks() async {
    setState(() {
      _loadingMoreTasks = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      final nextLimit = _visibleTaskLimit + _taskLoadBatchSize;
      _visibleTaskLimit = nextLimit.clamp(0, _visibleTaskCount);
      _loadingMoreTasks = false;
    });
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

  String get _homeTaskSectionTitle {
    return HomeTaskDisplay.sectionTitle(_selectedFilter);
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
        _visibleTaskLimit = _taskLoadBatchSize;
        _loadingMoreTasks = false;
      });
      return;
    }

    final days = await _askForCustomFeedDays();
    if (days == null || !mounted) return;
    setState(() {
      _selectedFilter = HomeFeedFilter.custom;
      _customUpcomingDays = days;
      _homeFeedCustomDaysController.text = days.toString();
      _visibleTaskLimit = _taskLoadBatchSize;
      _loadingMoreTasks = false;
    });
  }

  Future<int?> _askForCustomFeedDays() async {
    return showDialog<int>(
      context: context,
      builder: (context) =>
          _CustomFeedDaysDialog(initialDays: _effectiveCustomUpcomingDays),
    );
  }

  Future<void> _openCreateTaskSheet() async {
    final action = await showHomeCreateTaskSheet(context: context);
    if (action == null || !mounted) return;

    switch (action) {
      case HomeCreateTaskAction.generateWithAi:
        await Navigator.of(context).pushNamed(AppRoutes.aiPlanner);
      case HomeCreateTaskAction.addManually:
        await _openManualTask();
    }
  }

  Future<void> _openManualTask() async {
    final draft = await showTaskEditorDialog(
      context: context,
      initialStartAt: DateTime.now(),
      allowFriendSharing: true,
    );
    if (draft == null) return;
    late final String taskId;
    try {
      taskId = await TaskService.instance.createTask(draft);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not create task.');
      return;
    }

    if (draft.sharedFriendUids.isNotEmpty) {
      try {
        await SharedSessionInviteService.instance.sendInvitesForTask(
          taskId: taskId,
          draft: draft,
          friendUids: draft.sharedFriendUids,
        );
        if (!mounted) return;
        _showMessage('Task created and shared session invite sent.');
        return;
      } catch (_) {
        if (!mounted) return;
        _showMessage('Task created, but shared invite could not be sent.');
        return;
      }
    }

    if (mounted) {
      _showMessage('Task created.');
    }
  }

  Future<void> _openTaskSearch() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            HomeTaskSearchScreen(categoryNameFor: _categoryNameFor),
      ),
    );
  }

  Future<FocusTask?> _openEditTask(FocusTask task) async {
    if (!task.canEditDetails) {
      if (mounted) {
        _showMessage('This shared session cannot be edited.');
      }
      return null;
    }
    final draft = await showTaskEditorDialog(
      context: context,
      initialStartAt: task.startAt,
      allowFriendSharing: true,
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
      if (draft.sharedFriendUids.isNotEmpty) {
        await SharedSessionInviteService.instance.sendInvitesForTask(
          taskId: task.id,
          draft: draft,
          friendUids: draft.sharedFriendUids,
        );
      }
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
    return AppScaffold(
      title: 'FocusBloom',
      currentRoute: AppRoutes.home,
      body: _HomeBackground(
        child: SafeArea(
          child: Stack(
            children: [
              StreamBuilder<List<FocusTask>>(
                stream: _allTasksStream,
                builder: (context, snapshot) {
                  final tasks = snapshot.data ?? const <FocusTask>[];
                  final scopedTasks = _buildScopedTasks(tasks);
                  final visibleTasks = _buildVisibleTasks(scopedTasks);
                  _visibleTaskCount = visibleTasks.length;
                  final loadedTasks = visibleTasks
                      .take(_visibleTaskLimit)
                      .toList(growable: false);
                  final completedCount = scopedTasks
                      .where((task) => task.completed)
                      .length;
                  final totalCount = scopedTasks.length;
                  final activeCount = visibleTasks.length;
                  final progress = totalCount == 0
                      ? 0.0
                      : completedCount / totalCount;
                  final hasTaskError = snapshot.hasError;
                  final loadingTasks =
                      snapshot.connectionState == ConnectionState.waiting;

                  return StreamBuilder<List<TaskCategory>>(
                    stream: CategoryService.instance.watchCategories(),
                    builder: (context, categorySnapshot) {
                      final categories =
                          categorySnapshot.data ?? const <TaskCategory>[];
                      final categoriesById = {
                        for (final category in categories)
                          category.id: category,
                      };

                      return ListView(
                        controller: _homeScrollController,
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 118),
                        children: [
                          StreamBuilder<int>(
                            stream: _dailyFocusStreakStream,
                            builder: (context, streakSnapshot) {
                              return _HomeAvatarSpot(
                                streakCount: streakSnapshot.data ?? 0,
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          _WelcomeSummary(
                            name: _firstNameOrNull(),
                            remainingCount: activeCount,
                            totalCount: totalCount,
                            progress: progress,
                          ),
                          const SizedBox(height: 28),
                          HomeStartFocusButton(
                            onPressed: () {
                              Navigator.of(context).pushNamed(AppRoutes.timer);
                            },
                          ),
                          const SizedBox(height: 36),
                          _TaskSectionHeader(
                            title: _homeTaskSectionTitle,
                            selectedFilter: _selectedFilter,
                            onSearchTap: _openTaskSearch,
                            onFilterSelected: (filter) {
                              unawaited(_handleHomeFeedFilterSelected(filter));
                            },
                          ),
                          const SizedBox(height: 8),
                          _TaskPanel(
                            progress: progress,
                            completedCount: completedCount,
                            totalCount: totalCount,
                            tasks: loadedTasks,
                            loadingMoreTasks: _loadingMoreTasks,
                            selectedFilter: _selectedFilter,
                            categoriesById: categoriesById,
                            loading: loadingTasks,
                            hasError: hasTaskError,
                            categoryNameFor: _categoryNameFor,
                            onTaskTap: (task, categoryName) => _openTaskActions(
                              task,
                              categoryName: categoryName,
                            ),
                            onToggleComplete: _toggleComplete,
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
              Positioned(
                right: 24,
                bottom: 26,
                child: HomeCreateTaskFab(onPressed: _openCreateTaskSheet),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _firstNameOrNull() {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final displayName = user?.displayName?.trim();
      if (displayName != null && displayName.isNotEmpty) {
        return _titleCase(displayName.split(RegExp(r'\s+')).first);
      }
      final email = user?.email?.trim();
      if (email == null || email.isEmpty || !email.contains('@')) {
        return null;
      }
      final local = email
          .split('@')
          .first
          .replaceAll(RegExp(r'[._-]+'), ' ')
          .trim();
      if (local.isEmpty) return null;
      return _titleCase(local.split(RegExp(r'\s+')).first);
    } catch (_) {
      return null;
    }
  }

  String _titleCase(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1).toLowerCase()}';
  }

  List<FocusTask> _buildScopedTasks(List<FocusTask> tasks) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return tasks.where((task) {
      return switch (_selectedFilter) {
        HomeFeedFilter.today => _sameDay(task.startAt, today),
        HomeFeedFilter.tomorrow => _sameDay(
          task.startAt,
          today.add(const Duration(days: 1)),
        ),
        HomeFeedFilter.week =>
          !task.startAt.isBefore(today) &&
              task.startAt.isBefore(today.add(const Duration(days: 7))),
        HomeFeedFilter.custom =>
          !task.startAt.isBefore(today) &&
              task.startAt.isBefore(
                today.add(Duration(days: _effectiveCustomUpcomingDays)),
              ),
        HomeFeedFilter.all => true,
      };
    }).toList();
  }

  List<FocusTask> _buildVisibleTasks(List<FocusTask> scopedTasks) {
    return HomeTaskDisplay.sortByDueTime(
      scopedTasks.where((task) => !task.completed),
    );
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

class _HomeBackground extends StatelessWidget {
  const _HomeBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            colorScheme.surfaceContainerLowest,
            colorScheme.surface,
          ],
        ),
      ),
      child: child,
    );
  }
}

class _HomeAvatarSpot extends StatelessWidget {
  const _HomeAvatarSpot({required this.streakCount});

  final int streakCount;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 188,
        height: 166,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Center(child: HomeAvatar(size: 146)),
            Positioned(
              right: 26,
              bottom: 14,
              child: _FocusStreakBadge(streakCount: streakCount),
            ),
          ],
        ),
      ),
    );
  }
}

class _FocusStreakBadge extends StatelessWidget {
  const _FocusStreakBadge({required this.streakCount});

  final int streakCount;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('home_streak_badge'),
      constraints: const BoxConstraints(minWidth: 38, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            color: Color(0xFFC97932),
            size: 15,
          ),
          const SizedBox(width: 3),
          Text(
            _formatStreakCount(streakCount),
            key: const Key('home_streak_count'),
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w900,
              fontSize: 12,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }

  String _formatStreakCount(int count) {
    final safeCount = count < 0 ? 0 : count;
    if (safeCount > 999) return '999+';
    return safeCount.toString();
  }
}

class _WelcomeSummary extends StatelessWidget {
  const _WelcomeSummary({
    required this.name,
    required this.remainingCount,
    required this.totalCount,
    required this.progress,
  });

  final String? name;
  final int remainingCount;
  final int totalCount;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayName = name;
    final title = displayName == null || displayName.isEmpty
        ? 'Welcome back'
        : 'Welcome back, $displayName';
    final percent = (progress * 100).round();
    final taskLabel = remainingCount == 1 ? 'task' : 'tasks';
    final summary = totalCount == 0
        ? 'No tasks planned for this view'
        : '$remainingCount $taskLabel left - $percent% to today\'s bloom';

    return Column(
      children: [
        Text(
          title,
          key: const Key('home_screen_title'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w900,
            fontSize: 23,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          summary,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _TaskSectionHeader extends StatelessWidget {
  const _TaskSectionHeader({
    required this.title,
    required this.selectedFilter,
    required this.onSearchTap,
    required this.onFilterSelected,
  });

  final String title;
  final HomeFeedFilter selectedFilter;
  final VoidCallback onSearchTap;
  final ValueChanged<HomeFeedFilter> onFilterSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
        ),
        _TaskHeaderIconButton(
          tooltip: 'Search tasks',
          icon: Icons.search_rounded,
          onPressed: onSearchTap,
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 52,
          height: 52,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: PopupMenuButton<HomeFeedFilter>(
              tooltip: 'Filter tasks',
              icon: const Icon(Icons.tune_rounded, size: 22),
              iconColor: colorScheme.primary,
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              initialValue: selectedFilter,
              onSelected: onFilterSelected,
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
        ),
      ],
    );
  }
}

class _TaskHeaderIconButton extends StatelessWidget {
  const _TaskHeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 52,
      height: 52,
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 23),
        color: colorScheme.primary,
        style: IconButton.styleFrom(
          backgroundColor: colorScheme.surfaceContainerLow,
          side: BorderSide(color: colorScheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        onPressed: onPressed,
      ),
    );
  }
}

class _TaskPanel extends StatelessWidget {
  const _TaskPanel({
    required this.progress,
    required this.completedCount,
    required this.totalCount,
    required this.tasks,
    required this.loadingMoreTasks,
    required this.selectedFilter,
    required this.categoriesById,
    required this.loading,
    required this.hasError,
    required this.categoryNameFor,
    required this.onTaskTap,
    required this.onToggleComplete,
  });

  final double progress;
  final int completedCount;
  final int totalCount;
  final List<FocusTask> tasks;
  final bool loadingMoreTasks;
  final HomeFeedFilter selectedFilter;
  final Map<String, TaskCategory> categoriesById;
  final bool loading;
  final bool hasError;
  final String Function(FocusTask, Map<String, TaskCategory>) categoryNameFor;
  final void Function(FocusTask task, String categoryName) onTaskTap;
  final Future<void> Function(FocusTask task, bool value) onToggleComplete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _HomeProgressBar(value: progress)),
              const SizedBox(width: 12),
              Text(
                '$completedCount/$totalCount',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (hasError)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'Could not load home tasks.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Text(
                'Nothing planned yet',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else ...[
            for (final entry in tasks.indexed) ...[
              HomeTaskCard(
                task: entry.$2,
                selectedFilter: selectedFilter,
                categoryName: categoryNameFor(entry.$2, categoriesById),
                onTap: () => onTaskTap(
                  entry.$2,
                  categoryNameFor(entry.$2, categoriesById),
                ),
                onToggleComplete: (value) => onToggleComplete(entry.$2, value),
              ),
              if (entry.$1 != tasks.length - 1)
                Divider(height: 1, color: colorScheme.outlineVariant),
            ],
            if (loadingMoreTasks)
              _TaskLoadMoreFooter(loading: loadingMoreTasks),
          ],
        ],
      ),
    );
  }
}

class _TaskLoadMoreFooter extends StatelessWidget {
  const _TaskLoadMoreFooter({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: loading
              ? SizedBox(
                  key: const ValueKey('loading-more-tasks'),
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: colorScheme.primary,
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('idle-load-more-tasks')),
        ),
      ),
    );
  }
}

class _HomeProgressBar extends StatelessWidget {
  const _HomeProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 7,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: colorScheme.surfaceContainerHighest),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.0, 1.0).toDouble(),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _HomePalette.purple,
                      Color(0xFF5D68C8),
                      _HomePalette.orange,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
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

class _HomePalette {
  static const purple = Color(0xFF6252D7);
  static const orange = Color(0xFFC77850);
}
