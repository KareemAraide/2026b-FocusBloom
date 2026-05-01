import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_add_task_fab.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';

class DayTaskListScreen extends StatelessWidget {
  const DayTaskListScreen({required this.selectedDate, super.key});

  final DateTime selectedDate;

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

  List<String> _mockTasksForDay(DateTime day) {
    final seed = (day.day * 31 + day.month * 17 + day.year) % 9;
    if (seed <= 2) return const <String>[];
    if (seed <= 4) return <String>['Deep Work'];
    if (seed <= 6) return <String>['Workout', 'Project'];
    return <String>['Homework', 'Lecture', 'Review'];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title =
        '${selectedDate.day} ${_monthNames[selectedDate.month - 1]} ${selectedDate.year}';
    final tasks = _mockTasksForDay(selectedDate);

    return AppScaffold(
      title: title,
      currentRoute: AppRoutes.calendar,
      popToRootOnBack: false,
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: tasks.isEmpty
                  ? Center(
                      child: Text(
                        'No tasks for this day yet.',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: tasks.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final task = tasks[index];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.check_circle_outline),
                            title: Text(task),
                            subtitle: const Text(
                              'Tap-to-edit will be added next.',
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          AppAddTaskFabAnchor(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Add task for this day will be connected next.',
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
