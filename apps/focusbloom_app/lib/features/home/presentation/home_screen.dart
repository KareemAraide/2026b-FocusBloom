import 'package:flutter/material.dart';

import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_task_tile.dart';
import '../../calendar/presentation/day_task_list_screen.dart';
import '../../calendar/presentation/task_editor_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditTask(FocusTask task) async {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    void openTodayTasks() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DayTaskListScreen(selectedDate: today),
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
            const Center(
              child: CircleAvatar(
                radius: 48,
                child: Icon(Icons.pets, size: 44),
              ),
            ),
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
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: StreamBuilder<List<FocusTask>>(
                  stream: TaskService.instance.watchTasksForDay(today),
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

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _todayHeader(theme, openTodayTasks),
                        const SizedBox(height: 10),
                        if (tasks.isEmpty)
                          const ListTile(
                            dense: true,
                            leading: Icon(Icons.event_note_outlined),
                            title: Text('No tasks for today'),
                          )
                        else
                          SizedBox(
                            height: 280,
                            child: Scrollbar(
                              thumbVisibility: true,
                              child: ListView.builder(
                                itemCount: tasks.length,
                                itemBuilder: (context, index) {
                                  final task = tasks[index];
                                  return FocusTaskTile(
                                    key: ValueKey(task.id),
                                    task: task,
                                    onTap: () => _openEditTask(task),
                                    onToggleComplete: (value) =>
                                        _toggleComplete(task, value),
                                    onEdit: () => _openEditTask(task),
                                    onDelete: () => _deleteTask(task),
                                  );
                                },
                              ),
                            ),
                          ),
                      ],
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
    );
  }
}
