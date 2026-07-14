import 'package:flutter/material.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/models/task_list_filter.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_add_task_fab.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/grouped_task_list_view.dart';
import '../../../shared/presentation/widgets/task_timer_action_sheet.dart';
import '../../../shared/presentation/widgets/task_filters_sheet.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import 'task_editor_dialog.dart';

class DayTaskListScreen extends StatefulWidget {
  const DayTaskListScreen({
    required this.selectedDate,
    this.openCreateOnOpen = false,
    super.key,
  });

  final DateTime selectedDate;
  final bool openCreateOnOpen;

  @override
  State<DayTaskListScreen> createState() => _DayTaskListScreenState();
}

class _DayTaskListScreenState extends State<DayTaskListScreen> with RouteAware {
  static const List<String> _monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  bool _didAutoOpenCreate = false;
  TaskListFilter _filter = AppSettingsStore.instance.settings.defaultTaskFilter;
  PageRoute<dynamic>? _subscribedRoute;
  late final DateTime _dayStart;
  late final Stream<List<FocusTask>> _dayTasksStream;

  @override
  void initState() {
    super.initState();
    _dayStart = DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
      widget.selectedDate.day,
    );
    _dayTasksStream = TaskService.instance.watchTasksForDay(_dayStart);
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
    if (!widget.openCreateOnOpen || _didAutoOpenCreate) return;
    _didAutoOpenCreate = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openCreate();
    });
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
    super.dispose();
  }

  DateTime _defaultStartAtNowOrSelectedDay() {
    final now = DateTime.now();
    if (now.year == widget.selectedDate.year &&
        now.month == widget.selectedDate.month &&
        now.day == widget.selectedDate.day) {
      return now;
    }
    return DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
      widget.selectedDate.day,
      now.hour,
      now.minute,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openCreate() async {
    final draft = await showTaskEditorDialog(
      context: context,
      initialStartAt: _defaultStartAtNowOrSelectedDay(),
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

  Future<FocusTask?> _openEdit(FocusTask task) async {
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

  Future<void> _delete(FocusTask task) async {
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
      onEdit: (latestTask) => _openEdit(latestTask),
      onStartTimerConfigured: (draft) {
        selectedFocusDraft = draft;
      },
      categoryName: categoryName,
    );
    if (action == null) return;
    if (action == TaskActionResult.delete) {
      await _delete(task);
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
    final title =
        '${widget.selectedDate.day} ${_monthNames[widget.selectedDate.month - 1]} ${widget.selectedDate.year}';

    return AppScaffold(
      title: title,
      currentRoute: '${AppRoutes.calendar}/day',
      popToRootOnBack: false,
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              child: StreamBuilder<List<FocusTask>>(
                stream: _dayTasksStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Failed to load tasks.',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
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
                          Expanded(
                            child: GroupedTaskListView(
                              tasks: tasks,
                              categoriesById: categoriesById,
                              filter: _filter,
                              emptyMessage: 'No tasks for this day yet.',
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
                              onTaskTap: (rowContext, task) => _openTaskActions(
                                task,
                                categoryName:
                                    categoriesById[task.categoryId]?.name,
                              ),
                              onToggleComplete: _toggleComplete,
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
          AppAddTaskFabAnchor(onPressed: _openCreate),
        ],
      ),
    );
  }
}
