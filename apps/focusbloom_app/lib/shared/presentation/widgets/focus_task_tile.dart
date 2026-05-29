import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../utils/task_title_formatter.dart';

class FocusTaskTile extends StatelessWidget {
  const FocusTaskTile({
    required this.task,
    required this.onTap,
    required this.onToggleComplete,
    this.categoryName,
    this.showStartDate = false,
    this.onEdit,
    this.onDelete,
    super.key,
  });

  final FocusTask task;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleComplete;
  final String? categoryName;
  final bool showStartDate;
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

  String _formatDate(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final now = DateTime.now();
    final isStartTimeMissed = !task.completed && task.startAt.isBefore(now);
    final isDeadlineOverdue =
        !task.completed &&
        task.deadlineAt != null &&
        task.deadlineAt!.isBefore(now);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Checkbox(
                  value: task.completed,
                  onChanged: (value) {
                    if (value == null) return;
                    onToggleComplete(value);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatTaskTitle(task.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: showStartDate
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _formatDate(task.startAt),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: isStartTimeMissed
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: isStartTimeMissed
                                                ? colorScheme.error
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                    Text(
                                      '${_formatTime24(task.startAt)} - ${_formatTime24(task.endAt)}'
                                      ' • ${_formatDuration(task.workTimeSeconds)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: isStartTimeMissed
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: isStartTimeMissed
                                                ? colorScheme.error
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                )
                              : Text(
                                  '${_formatTime24(task.startAt)} - ${_formatTime24(task.endAt)}'
                                  ' • ${_formatDuration(task.workTimeSeconds)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: isStartTimeMissed
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: isStartTimeMissed
                                        ? colorScheme.error
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                        ),
                      ],
                    ),
                    if (task.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          task.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                    if (task.deadlineAt != null || (categoryName?.isNotEmpty ?? false))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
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
                                  text:
                                      'Deadline ${_formatDateTime(task.deadlineAt!)}',
                                  textColor: isDeadlineOverdue
                                      ? colorScheme.error
                                      : null,
                                  fontWeight: isDeadlineOverdue
                                      ? FontWeight.w700
                                      : null,
                                  backgroundColor: isDeadlineOverdue
                                      ? colorScheme.error.withValues(alpha: 0.1)
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (onEdit != null || onDelete != null)
                Builder(
                  builder: (menuContext) {
                    return IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Task options',
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => _openRowMenu(menuContext),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
