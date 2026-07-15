import 'package:flutter/material.dart';

import '../../../../shared/models/app_settings.dart';
import '../../../../shared/models/focus_task.dart';
import '../../../../shared/utils/task_title_formatter.dart';

class HomeTaskCard extends StatelessWidget {
  const HomeTaskCard({
    required this.task,
    required this.selectedFilter,
    required this.onTap,
    required this.onToggleComplete,
    this.categoryName,
    this.showCompletionControl = true,
    super.key,
  });

  final FocusTask task;
  final HomeFeedFilter selectedFilter;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleComplete;
  final String? categoryName;
  final bool showCompletionControl;

  String _formatTime(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    final suffix = value.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $suffix';
  }

  String _formatDate(DateTime value) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[value.month - 1]} ${value.day}';
  }

  String _formatDuration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final hours = safe ~/ 3600;
    final minutes = ((safe % 3600) / 60).round();
    if (hours > 0 && minutes > 0) return '${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h';
    return '${minutes.clamp(1, 59)} min';
  }

  String _dueText() {
    final due = task.deadlineAt;
    if (due == null) return 'No deadline';
    final time = _formatTime(due);

    switch (selectedFilter) {
      case HomeFeedFilter.today:
      case HomeFeedFilter.tomorrow:
        return 'Due $time';
      case HomeFeedFilter.week:
      case HomeFeedFilter.custom:
      case HomeFeedFilter.all:
        return 'Due ${_formatDate(due)} $time';
    }
  }

  bool _isOverdue() {
    final due = task.deadlineAt;
    if (due == null || task.completed) return false;
    return due.isBefore(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final completed = task.completed;
    final effectiveCategory = categoryName?.trim() ?? '';
    final showCategory =
        effectiveCategory.isNotEmpty && effectiveCategory != 'General';
    final titleColor = completed
        ? colorScheme.onSurfaceVariant
        : colorScheme.onSurface;
    final metaColor = colorScheme.onSurfaceVariant;
    final dueColor = _isOverdue() ? colorScheme.error : metaColor;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showCompletionControl) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: _TaskCheckButton(
                    completed: completed,
                    onPressed: () => onToggleComplete(!completed),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatTaskTitle(task.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: titleColor,
                        fontWeight: FontWeight.w800,
                        decoration: completed
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                        decorationThickness: 1.5,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 7,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (completed)
                          Text(
                            'Done - ${_formatTime(task.completedAt ?? task.endAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: metaColor,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          )
                        else
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text:
                                      '${_formatDuration(task.workTimeSeconds)} - ',
                                ),
                                TextSpan(
                                  text: _dueText(),
                                  style: TextStyle(color: dueColor),
                                ),
                              ],
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: metaColor,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          ),
                        if (showCategory)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              effectiveCategory,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onTertiaryContainer,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        if (task.isSharedSessionTask)
                          _SharedSessionBadge(colorScheme: colorScheme),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedSessionBadge extends StatelessWidget {
  const _SharedSessionBadge({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_2_outlined,
            size: 13,
            color: colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 4),
          Text(
            'Shared session',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCheckButton extends StatelessWidget {
  const _TaskCheckButton({required this.completed, required this.onPressed});

  final bool completed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      checked: completed,
      child: InkResponse(
        radius: 22,
        onTap: onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: completed
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colorScheme.primary, colorScheme.secondary],
                  )
                : null,
            border: Border.all(
              color: completed ? Colors.transparent : colorScheme.outline,
              width: 1.5,
            ),
          ),
          child: completed
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 15)
              : null,
        ),
      ),
    );
  }
}
