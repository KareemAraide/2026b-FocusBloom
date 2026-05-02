import 'package:flutter/material.dart';

import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_add_task_fab.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_task_tile.dart';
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

class _DayTaskListScreenState extends State<DayTaskListScreen> {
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.openCreateOnOpen || _didAutoOpenCreate) return;
    _didAutoOpenCreate = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openCreate();
    });
  }

  DateTime get _dayStart => DateTime(
    widget.selectedDate.year,
    widget.selectedDate.month,
    widget.selectedDate.day,
  );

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

  Future<void> _openEdit(FocusTask task) async {
    final draft = await showTaskEditorDialog(
      context: context,
      initialStartAt: task.startAt,
      initialDraft: TaskDraft(
        title: task.title,
        description: task.description,
        startAt: task.startAt,
        endAt: task.endAt,
        workTimeMinutes: task.workTimeMinutes,
      ),
    );
    if (draft == null) return;
    try {
      await TaskService.instance.updateTask(taskId: task.id, draft: draft);
      if (!mounted) return;
      _showMessage('Task updated.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not update task.');
    }
  }

  Future<void> _toggleComplete(FocusTask task, bool value) async {
    try {
      await TaskService.instance.setCompleted(
        taskId: task.id,
        completed: value,
      );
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
                stream: TaskService.instance.watchTasksForDay(_dayStart),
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
                  if (tasks.isEmpty) {
                    return Center(
                      child: Text(
                        'No tasks for this day yet.',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: tasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return FocusTaskTile(
                        task: task,
                        onTap: () => _openEdit(task),
                        onToggleComplete: (value) =>
                            _toggleComplete(task, value),
                        onEdit: () => _openEdit(task),
                        onDelete: () => _delete(task),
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
