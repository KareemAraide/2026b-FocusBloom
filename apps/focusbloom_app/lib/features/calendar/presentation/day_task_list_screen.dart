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
import '../../../shared/presentation/widgets/grouped_task_list_view.dart';
import '../../../shared/presentation/screens/task_editor_screen.dart';
import '../../../shared/presentation/widgets/task_filters_sheet.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/models/shared_session_lobby_request.dart';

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
    final draft = await showTaskEditorScreen(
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
    final latestTask = await TaskService.instance.getTaskById(task.id) ?? task;
    var inviteSelection = const SharedSessionInviteSelection(
      friendUids: <String>[],
      pendingFriendUids: <String>[],
      partners: <TaskDraftSharedPartner>[],
      inviteeCanEdit: false,
    );
    try {
      inviteSelection = await SharedSessionInviteService.instance
          .getOutgoingInviteSelectionForTask(
            latestTask.id,
            sharedSessionId: latestTask.sharedSessionId,
            sharedSessionInviteId: latestTask.sharedSessionInviteId,
            sharedSessionOwnerUid: latestTask.sharedSessionOwnerUid,
            sharedSessionOriginalTaskId: latestTask.sharedSessionOriginalTaskId,
          );
    } catch (_) {
      inviteSelection = const SharedSessionInviteSelection(
        friendUids: <String>[],
        pendingFriendUids: <String>[],
        partners: <TaskDraftSharedPartner>[],
        inviteeCanEdit: false,
      );
    }
    if (!mounted) return null;
    await showTaskEditorScreen(
      context: context,
      initialStartAt: latestTask.startAt,
      allowFriendSharing: true,
      canEdit: latestTask.canEditDetails,
      canResendSharedPartners: latestTask.sharedSessionInviteId == null,
      initialDraft: TaskDraft(
        title: latestTask.title,
        description: latestTask.description,
        startAt: latestTask.startAt,
        endAt: latestTask.endAt,
        workTimeSeconds: latestTask.workTimeSeconds,
        categoryId: latestTask.categoryId,
        deadlineAt: latestTask.deadlineAt,
        sharedFriendUids: inviteSelection.friendUids,
        pendingSharedFriendUids: inviteSelection.pendingFriendUids,
        sharedPartners: inviteSelection.partners,
        sharedSessionInviteeCanEdit: inviteSelection.inviteeCanEdit,
      ),
      onStartFocus: latestTask.completed
          ? null
          : () {
              _openFocusForTask(latestTask);
            },
      onDelete: () async {
        try {
          await TaskService.instance.deleteTask(latestTask.id);
          if (!mounted) return true;
          _showMessage('Task deleted.');
          return true;
        } catch (_) {
          if (!mounted) return false;
          _showMessage('Could not delete task.');
          return false;
        }
      },
      onSave: (draft) async {
        final hasStagedResends = draft.sharedPartners.any(
          (partner) => partner.status == 'willResend',
        );
        final hasStagedRemovals = draft.sharedPartners.any(
          (partner) => partner.status == 'willRemove',
        );
        try {
          await TaskService.instance.updateTask(
            taskId: latestTask.id,
            draft: draft,
          );
        } catch (_) {
          if (mounted) _showMessage('Could not update task.');
          return false;
        }

        try {
          await SharedSessionInviteService.instance.syncInvitesForTask(
            taskId: latestTask.id,
            draft: draft,
            friendUids: draft.sharedFriendUids,
          );
        } catch (error, stackTrace) {
          debugPrint('Shared session invite sync failed: $error');
          debugPrintStack(stackTrace: stackTrace);
          if (mounted) {
            _showMessage(
              'Task updated, but shared friends could not be changed.',
            );
          }
          return true;
        }

        if (mounted) {
          _showMessage(
            hasStagedRemovals
                ? 'Task updated and shared partner removed.'
                : hasStagedResends
                ? 'Task updated and shared invite resent.'
                : 'Task updated.',
          );
        }
        return true;
      },
    );
    return TaskService.instance.getTaskById(latestTask.id);
  }

  void _openFocusForTask(FocusTask task) {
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
                              onTaskTap: (rowContext, task) => _openEdit(task),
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
