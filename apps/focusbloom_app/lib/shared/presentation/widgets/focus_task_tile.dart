import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../utils/task_title_formatter.dart';

class FocusTaskTile extends StatelessWidget {
  const FocusTaskTile({
    required this.task,
    required this.onTap,
    required this.onToggleComplete,
    this.categoryName,
    this.onEdit,
    this.onDelete,
    super.key,
  });

  final FocusTask task;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleComplete;
  final String? categoryName;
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

  String _formatDateTime(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '${value.year}-$month-$day $hour:$minute';
  }

  Widget _metaPill({
    required BuildContext context,
    required String text,
    Color? textColor,
    FontWeight? fontWeight,
    Color? backgroundColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor ?? Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        maxLines: 2,
        softWrap: true,
        overflow: TextOverflow.visible,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: textColor,
          fontWeight: fontWeight,
        ),
      ),
    );
  }

  Future<void> _openRowMenu(BuildContext anchorContext) async {
    final renderBox = anchorContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(anchorContext).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlay == null) return;

    final target = Rect.fromPoints(
      renderBox.localToGlobal(Offset.zero, ancestor: overlay),
      renderBox.localToGlobal(
        renderBox.size.bottomRight(Offset.zero),
        ancestor: overlay,
      ),
    );

    final selected = await showMenu<String>(
      context: anchorContext,
      position: RelativeRect.fromRect(target, Offset.zero & overlay.size),
      items: [
        if (onEdit != null)
          const PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
        if (onDelete != null)
          const PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
      ],
    );

    if (selected == 'edit') {
      onEdit?.call();
    } else if (selected == 'delete') {
      onDelete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isDeadlineOverdue =
        !task.completed &&
        task.deadlineAt != null &&
        task.deadlineAt!.isBefore(now);

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        leading: Checkbox(
          value: task.completed,
          onChanged: (value) {
            if (value == null) return;
            onToggleComplete(value);
          },
        ),
        title: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatTaskTitle(task.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_formatTime24(task.startAt)} - ${_formatTime24(task.endAt)}'
                  ' • ${_formatDuration(task.workTimeSeconds)}',
                ),
                if (task.deadlineAt != null || (categoryName?.isNotEmpty ?? false))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (categoryName?.isNotEmpty ?? false)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 170),
                            child: _metaPill(
                              context: context,
                              text: categoryName!,
                            ),
                          ),
                        if (task.deadlineAt != null)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 210),
                            child: _metaPill(
                              context: context,
                              text: 'Deadline ${_formatDateTime(task.deadlineAt!)}',
                              textColor: isDeadlineOverdue
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                              fontWeight: isDeadlineOverdue
                                  ? FontWeight.w700
                                  : null,
                              backgroundColor: isDeadlineOverdue
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.error.withValues(alpha: 0.1)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (task.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(task.description),
                ],
              ],
            ),
          ),
        ),
        trailing: (onEdit != null || onDelete != null)
            ? Builder(
                builder: (menuContext) {
                  return IconButton(
                    tooltip: 'Task options',
                    icon: const Icon(Icons.more_vert),
                    onPressed: () => _openRowMenu(menuContext),
                  );
                },
              )
            : null,
      ),
    );
  }
}
