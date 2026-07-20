import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../state/app_settings_store.dart';
import '../../state/focus_mode_store.dart';
import '../../utils/task_title_formatter.dart';
import 'focus_mode_settings_dialog.dart';
import 'task_detail_cards.dart';

enum TaskActionResult { startTimer, edit, delete }

Future<TaskActionResult?> showTaskTimerActionSheet({
  required BuildContext context,
  required FocusTask task,
  required Future<void> Function(bool value) onToggleComplete,
  required Future<FocusTask?> Function(FocusTask task) onEdit,
  void Function(FocusModeSettingsDraft draft)? onStartTimerConfigured,
  String? categoryName,
}) {
  var currentTask = task;
  final store = FocusModeStore.instance;
  var focusDraft = _buildDefaultFocusDraft(store);

  return showDialog<TaskActionResult>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> openSettings() async {
            await store.refreshDeviceState();
            await store.refreshAvailableApps();
            if (!context.mounted) return;
            final saved = await showFocusModeSettingsDialog(
              context: context,
              availableApps: store.availableApps,
              initialStrictMode: focusDraft.strictMode,
              initialUseDoNotDisturb: focusDraft.useDoNotDisturb,
              initialTargetRingerMode: focusDraft.targetRingerMode,
              initiallyBlockedApps: focusDraft.blockedApps,
              onOpenDoNotDisturbSettings:
                  store.openDoNotDisturbPermissionSettings,
              onOpenAppBlockingSettings:
                  store.openAppBlockingPermissionSettings,
              onRefreshPermissions: store.refreshDeviceState,
              onReloadDefaults: () async {
                return _buildDefaultFocusDraft(store);
              },
            );
            if (saved == null) return;
            setDialogState(() {
              focusDraft = focusDraft.copyWith(
                strictMode: saved.strictMode,
                useDoNotDisturb: saved.useDoNotDisturb,
                targetRingerMode: saved.targetRingerMode,
                blockedApps: saved.blockedApps,
              );
            });
          }

          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          final categoryLabel = _categoryLabel(categoryName);
          final deadlineTone = _deadlineTone(context, currentTask);
          final hasOverdueDeadline = deadlineTone != null;
          final statusTone = currentTask.completed
              ? colorScheme.tertiary
              : colorScheme.primary;

          return SafeArea(
            child: AlertDialog(
              titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
              contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
              actionsPadding: EdgeInsets.zero,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    formatTaskTitle(currentTask.title),
                    textAlign: TextAlign.left,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.08,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TaskDetailChip(
                        icon: Icons.category_rounded,
                        label: categoryLabel,
                        emphasized: true,
                      ),
                      TaskDetailChip(
                        icon: Icons.timer_outlined,
                        label: _formatDuration(currentTask.workTimeSeconds),
                      ),
                    ],
                  ),
                ],
              ),
              content: SizedBox(
                width: 500,
                height: MediaQuery.sizeOf(context).height * 0.68,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (currentTask.description
                                  .trim()
                                  .isNotEmpty) ...[
                                TaskDetailSectionCard(
                                  child: Text(
                                    currentTask.description.trim(),
                                    textAlign: TextAlign.left,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              TaskDetailInfoGrid(
                                children: [
                                  TaskDetailInfoCard(
                                    icon: Icons.schedule_rounded,
                                    label: 'Duration',
                                    value: _formatDuration(
                                      currentTask.workTimeSeconds,
                                    ),
                                  ),
                                  TaskDetailInfoCard(
                                    icon: Icons.flag_rounded,
                                    label: 'Deadline',
                                    value: currentTask.deadlineAt == null
                                        ? 'Not set'
                                        : _formatDateTime(
                                            currentTask.deadlineAt!,
                                          ),
                                    tone: deadlineTone,
                                    valueColor: hasOverdueDeadline
                                        ? deadlineTone
                                        : null,
                                  ),
                                  TaskDetailInfoCard(
                                    icon: Icons.category_rounded,
                                    label: 'Category',
                                    value: categoryLabel,
                                  ),
                                  TaskDetailInfoCard(
                                    icon: currentTask.completed
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    label: 'Status',
                                    value: currentTask.completed
                                        ? 'Completed'
                                        : 'Active',
                                    tone: statusTone,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              if (!currentTask.completed) ...[
                                _FocusModeDetailCard(
                                  draft: focusDraft,
                                  onToggle: (value) {
                                    setDialogState(() {
                                      focusDraft = focusDraft.copyWith(
                                        enabled: value,
                                      );
                                    });
                                  },
                                  onSettings: openSettings,
                                ),
                                const SizedBox(height: 16),
                              ],
                              _MoreTaskDetailsCard(task: currentTask),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (!currentTask.completed) ...[
                      TaskDetailPrimaryActionButton(
                        icon: Icons.play_arrow_rounded,
                        label: 'Start Focus Session',
                        onPressed: () {
                          onStartTimerConfigured?.call(focusDraft);
                          Navigator.of(
                            dialogContext,
                          ).pop(TaskActionResult.startTimer);
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        if (currentTask.canEditDetails) ...[
                          Expanded(
                            child: TaskDetailSecondaryActionButton(
                              icon: Icons.edit_outlined,
                              label: 'Edit',
                              onPressed: () async {
                                final updatedTask = await onEdit(currentTask);
                                if (updatedTask != null) {
                                  currentTask = updatedTask;
                                }
                                if (!context.mounted) return;
                                setDialogState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: TaskDetailSecondaryActionButton(
                            icon: currentTask.completed
                                ? Icons.radio_button_unchecked
                                : Icons.check_circle_outline,
                            label: currentTask.completed
                                ? 'Mark Incomplete'
                                : 'Mark Completed',
                            onPressed: () async {
                              await onToggleComplete(!currentTask.completed);
                              if (!dialogContext.mounted) return;
                              Navigator.of(dialogContext).pop();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.error,
                          backgroundColor: colorScheme.error.withValues(
                            alpha: 0.08,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () => Navigator.of(
                          dialogContext,
                        ).pop(TaskActionResult.delete),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

FocusModeSettingsDraft _buildDefaultFocusDraft(FocusModeStore store) {
  final settings = AppSettingsStore.instance.settings;
  final hasDnd = store.hasDoNotDisturbPermission;
  final hasBlocking = store.hasAppBlockingPermission;
  return FocusModeSettingsDraft(
    enabled: settings.defaultFocusModeEnabled,
    strictMode: settings.defaultFocusModeStrictMode && hasBlocking,
    useDoNotDisturb: settings.defaultFocusModeUseDoNotDisturb && hasDnd,
    targetRingerMode: FocusRingerModeX.fromPlatformValue(
      settings.defaultFocusModeTargetRingerMode,
    ),
    blockedApps: settings.defaultFocusModeBlockedApps,
  );
}

class _FocusModeDetailCard extends StatelessWidget {
  const _FocusModeDetailCard({
    required this.draft,
    required this.onToggle,
    required this.onSettings,
  });

  final FocusModeSettingsDraft draft;
  final ValueChanged<bool> onToggle;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return TaskDetailSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Focus Mode',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Switch(value: draft.enabled, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 8),
          TaskDetailMetricRow(
            icon: Icons.apps_rounded,
            label: 'Blocked apps',
            value: draft.enabled ? '${draft.blockedApps.length}' : 'Off',
          ),
          const SizedBox(height: 8),
          TaskDetailMetricRow(
            icon: Icons.lock_outline_rounded,
            label: 'Strict Mode',
            value: draft.enabled && draft.strictMode ? 'On' : 'Off',
          ),
          const SizedBox(height: 8),
          TaskDetailMetricRow(
            icon: Icons.do_not_disturb_on_outlined,
            label: 'Do Not Disturb',
            value: draft.enabled && draft.useDoNotDisturb ? 'On' : 'Off',
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onSettings,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Configure Focus Mode'),
              style: TextButton.styleFrom(
                foregroundColor: colorScheme.primary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreTaskDetailsCard extends StatelessWidget {
  const _MoreTaskDetailsCard({required this.task});

  final FocusTask task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return TaskDetailSectionCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Icon(
            Icons.more_horiz_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
          title: Text(
            'More Details',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          children: [
            TaskDetailMetadataRow(
              icon: Icons.play_arrow_rounded,
              label: 'Started',
              value: _formatDateTime(task.startAt),
            ),
            const SizedBox(height: 10),
            TaskDetailMetadataRow(
              icon: Icons.stop_rounded,
              label: 'Ended',
              value: _formatDateTime(task.endAt),
            ),
            if (task.completedAt != null) ...[
              const SizedBox(height: 10),
              TaskDetailMetadataRow(
                icon: Icons.celebration_outlined,
                label: 'Completed',
                value: _formatDateTime(task.completedAt!),
              ),
            ],
            const SizedBox(height: 10),
            TaskDetailMetadataRow(
              icon: Icons.upload_file_rounded,
              label: 'Created',
              value: task.createdAt == null
                  ? 'Not synced yet'
                  : _formatDateTime(task.createdAt!),
            ),
            const SizedBox(height: 10),
            TaskDetailMetadataRow(
              icon: Icons.update_rounded,
              label: 'Updated',
              value: task.updatedAt == null
                  ? 'Not synced yet'
                  : _formatDateTime(task.updatedAt!),
            ),
          ],
        ),
      ),
    );
  }
}

String _categoryLabel(String? categoryName) {
  final trimmed = categoryName?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return 'General';
  }
  return trimmed;
}

Color? _deadlineTone(BuildContext context, FocusTask task) {
  if (task.deadlineAt == null || task.completed) return null;
  if (task.deadlineAt!.isBefore(DateTime.now())) {
    return Theme.of(context).colorScheme.error;
  }
  return null;
}

String _formatDuration(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final h = safe ~/ 3600;
  final m = (safe % 3600) ~/ 60;
  final s = safe % 60;

  if (h > 0 && s == 0) {
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }
  if (h > 0) {
    return '${h}h ${m.toString().padLeft(2, '0')}m '
        '${s.toString().padLeft(2, '0')}s';
  }
  if (m > 0 && s == 0) {
    return '${m}m';
  }
  if (m > 0) {
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }
  return '${s}s';
}

String _formatDateTime(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '${value.year}-$month-$day $hour:$minute';
}
