import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_drawer.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/presentation/widgets/task_timer_action_sheet.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../calendar/presentation/task_editor_dialog.dart';
import '../data/daily_focus_streak_service.dart';
import 'widgets/home_action_card.dart';
import 'widgets/home_create_task_sheet.dart';
import 'widgets/home_task_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  final TextEditingController _homeFeedCustomDaysController =
      TextEditingController();
  PageRoute<dynamic>? _subscribedRoute;
  late final Stream<List<FocusTask>> _allTasksStream;
  late final Stream<int> _dailyFocusStreakStream;

  late HomeFeedFilter _selectedFilter;
  late int _customUpcomingDays;
  late HomeFeedFilter _loadedDefaultFilter;
  late int _loadedDefaultCustomUpcomingDays;

  @override
  void initState() {
    super.initState();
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

  String get _homeTaskSectionTitle {
    return _selectedFilter == HomeFeedFilter.today
        ? "TODAY'S TASKS"
        : _homeFeedFilterSummary.toUpperCase();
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
    return Scaffold(
      backgroundColor: _HomePalette.background,
      drawer: const AppDrawer(currentRoute: AppRoutes.home),
      body: SafeArea(
        child: StreamBuilder<List<FocusTask>>(
          stream: _allTasksStream,
          builder: (context, snapshot) {
            final tasks = snapshot.data ?? const <FocusTask>[];
            final filteredTasks = _buildFilteredTasks(tasks);
            final completedCount = filteredTasks
                .where((task) => task.completed)
                .length;
            final totalCount = filteredTasks.length;
            final remainingCount = totalCount - completedCount;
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
                  for (final category in categories) category.id: category,
                };

                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 26),
                  children: [
                    const _HomeHeader(),
                    const SizedBox(height: 28),
                    StreamBuilder<int>(
                      stream: _dailyFocusStreakStream,
                      builder: (context, streakSnapshot) {
                        return _HomeAvatarSpot(
                          streakCount: streakSnapshot.data ?? 0,
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _WelcomeSummary(
                      name: _firstNameOrNull(),
                      remainingCount: remainingCount,
                      totalCount: totalCount,
                      progress: progress,
                    ),
                    const SizedBox(height: 34),
                    Row(
                      children: [
                        Expanded(
                          child: HomeActionCard(
                            icon: Icons.timer_outlined,
                            title: 'Timer',
                            subtitle: 'Start a focus session',
                            accentColor: _HomePalette.purple,
                            onTap: () {
                              Navigator.of(context).pushNamed(AppRoutes.timer);
                            },
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: HomeActionCard(
                            icon: Icons.auto_awesome_rounded,
                            title: 'Create Task',
                            subtitle: 'AI or manual',
                            accentColor: _HomePalette.orange,
                            onTap: _openCreateTaskSheet,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    _TaskSectionHeader(
                      title: _homeTaskSectionTitle,
                      selectedFilter: _selectedFilter,
                      onFilterSelected: (filter) {
                        unawaited(_handleHomeFeedFilterSelected(filter));
                      },
                    ),
                    const SizedBox(height: 8),
                    _TaskPanel(
                      progress: progress,
                      completedCount: completedCount,
                      totalCount: totalCount,
                      tasks: filteredTasks,
                      categoriesById: categoriesById,
                      loading: loadingTasks,
                      hasError: hasTaskError,
                      categoryNameFor: _categoryNameFor,
                      onAiSuggestionTap: () {
                        Navigator.of(context).pushNamed(AppRoutes.aiPlanner);
                      },
                      onTaskTap: (task, categoryName) =>
                          _openTaskActions(task, categoryName: categoryName),
                      onToggleComplete: _toggleComplete,
                    ),
                  ],
                );
              },
            );
          },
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

  List<FocusTask> _buildFilteredTasks(List<FocusTask> tasks) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final filtered = tasks.where((task) {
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

    filtered.sort((a, b) {
      if (a.completed != b.completed) return a.completed ? -1 : 1;
      return a.startAt.compareTo(b.startAt);
    });
    return filtered;
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final menuButton = Builder(
            builder: (context) {
              return _HeaderIconButton(
                icon: Icons.menu_rounded,
                tooltip: 'Open navigation',
                onPressed: () => Scaffold.of(context).openDrawer(),
              );
            },
          );

          const brand = _HomeBrandMark();
          const statusChip = _HomeStatusChip();
          const estimatedBrandWidth = 116.0;
          const estimatedStatusWidth = 116.0;
          const minimumGap = 8.0;
          final canCenterBrand =
              constraints.maxWidth >=
              estimatedStatusWidth * 2 + estimatedBrandWidth + minimumGap * 2;

          if (!canCenterBrand) {
            return Row(
              children: [
                menuButton,
                const SizedBox(width: 12),
                const Expanded(child: Center(child: brand)),
                const SizedBox(width: 12),
                statusChip,
              ],
            );
          }

          return Stack(
            alignment: Alignment.center,
            children: [
              Align(alignment: Alignment.centerLeft, child: menuButton),
              const Align(alignment: Alignment.center, child: brand),
              const Align(alignment: Alignment.centerRight, child: statusChip),
            ],
          );
        },
      ),
    );
  }
}

class _HomeBrandMark extends StatelessWidget {
  const _HomeBrandMark();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 142),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [_HomePalette.purple, _HomePalette.orange],
              ),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              'FocusBloom',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xFF101513),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeStatusChip extends StatelessWidget {
  const _HomeStatusChip();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppGoldStore.instance,
      builder: (context, child) {
        return Container(
          constraints: const BoxConstraints(maxWidth: 116),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.68),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.favorite_rounded,
                color: Color(0xFFC56947),
                size: 15,
              ),
              const SizedBox(width: 4),
              const Text(
                '50',
                style: TextStyle(
                  color: Color(0xFF1D2421),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 9),
              const Icon(
                Icons.monetization_on_rounded,
                color: Color(0xFFD3A329),
                size: 15,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  _formatCompactAmount(AppGoldStore.instance.displayGold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF1D2421),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _formatCompactAmount(int amount) {
    if (amount >= 1000000000) return '${amount ~/ 1000000000}B';
    if (amount >= 1000000) return '${amount ~/ 1000000}M';
    if (amount >= 1000) return '${amount ~/ 1000}K';
    return amount.toString();
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.64),
      borderRadius: BorderRadius.circular(16),
      child: IconButton(
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: const Color(0xFF28302D), size: 22),
      ),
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
        width: 126,
        height: 118,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Center(child: HomeAvatar(size: 96, showFrame: false)),
            Positioned(
              right: 17,
              bottom: 7,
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
    return Container(
      key: const Key('home_streak_badge'),
      constraints: const BoxConstraints(minWidth: 38, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.96)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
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
            style: const TextStyle(
              color: Color(0xFF2D332F),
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
            color: const Color(0xFF101513),
            fontWeight: FontWeight.w900,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          summary,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: const Color(0xFF46504B),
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
    required this.onFilterSelected,
  });

  final String title;
  final HomeFeedFilter selectedFilter;
  final ValueChanged<HomeFeedFilter> onFilterSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: const Color(0xFF737C78),
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
        ),
        PopupMenuButton<HomeFeedFilter>(
          tooltip: 'Filter tasks',
          icon: const Icon(Icons.tune_rounded, size: 22),
          iconColor: const Color(0xFF4B427C),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 48, height: 44),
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
      ],
    );
  }
}

class _TaskPanel extends StatelessWidget {
  const _TaskPanel({
    required this.progress,
    required this.completedCount,
    required this.totalCount,
    required this.tasks,
    required this.categoriesById,
    required this.loading,
    required this.hasError,
    required this.categoryNameFor,
    required this.onAiSuggestionTap,
    required this.onTaskTap,
    required this.onToggleComplete,
  });

  final double progress;
  final int completedCount;
  final int totalCount;
  final List<FocusTask> tasks;
  final Map<String, TaskCategory> categoriesById;
  final bool loading;
  final bool hasError;
  final String Function(FocusTask, Map<String, TaskCategory>) categoryNameFor;
  final VoidCallback onAiSuggestionTap;
  final void Function(FocusTask task, String categoryName) onTaskTap;
  final Future<void> Function(FocusTask task, bool value) onToggleComplete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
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
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: const Color(0xFF303734),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _AiSuggestionCard(onTap: onAiSuggestionTap),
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
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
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
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF59615E),
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            for (final entry in tasks.indexed) ...[
              HomeTaskCard(
                task: entry.$2,
                categoryName: categoryNameFor(entry.$2, categoriesById),
                onTap: () => onTaskTap(
                  entry.$2,
                  categoryNameFor(entry.$2, categoriesById),
                ),
                onToggleComplete: (value) => onToggleComplete(entry.$2, value),
              ),
              if (entry.$1 != tasks.length - 1)
                const Divider(height: 1, color: Color(0xFFDDE2D8)),
            ],
        ],
      ),
    );
  }
}

class _HomeProgressBar extends StatelessWidget {
  const _HomeProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 7,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFFD7DDD3)),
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

class _AiSuggestionCard extends StatelessWidget {
  const _AiSuggestionCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFEFE4CD),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2DDF4),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: _HomePalette.purple,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "AI suggests today's plan",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: const Color(0xFF202522),
                        fontWeight: FontWeight.w900,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Reorders tasks around your study group',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF4E5652),
                        fontWeight: FontWeight.w600,
                        height: 1.05,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'View ->',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: const Color(0xFF4B427C),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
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
  static const background = Color(0xFFEFF4EA);
  static const purple = Color(0xFF6252D7);
  static const orange = Color(0xFFC77850);
}
