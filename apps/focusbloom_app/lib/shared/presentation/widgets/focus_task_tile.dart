import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../utils/task_title_formatter.dart';

class FocusTaskTile extends StatelessWidget {
  const FocusTaskTile({
    required this.task,
    required this.onTap,
    required this.onToggleComplete,
    this.onEdit,
    this.onDelete,
    super.key,
  });

  final FocusTask task;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleComplete;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  String _formatTime24(DateTime value) {
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    final s = safe % 60;
    return '${h.toString().padLeft(2, '0')}h '
        '${m.toString().padLeft(2, '0')}m '
        '${s.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: Checkbox(
          value: task.completed,
          onChanged: (value) {
            if (value == null) return;
            onToggleComplete(value);
          },
        ),
        title: Text(
          formatTaskTitle(task.title),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${_formatTime24(task.startAt)} - ${_formatTime24(task.endAt)}'
              ' • ${_formatDuration(task.workTimeSeconds)}',
            ),
            if (task.description.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(task.description),
            ],
          ],
        ),
        trailing: (onEdit != null || onDelete != null)
            ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') {
                    onEdit?.call();
                  } else if (value == 'delete') {
                    onDelete?.call();
                  }
                },
                itemBuilder: (_) => [
                  if (onEdit != null)
                    const PopupMenuItem<String>(
                      value: 'edit',
                      child: Text('Edit'),
                    ),
                  if (onDelete != null)
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Text('Delete'),
                    ),
                ],
              )
            : null,
      ),
    );
  }
}
