import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../state/app_settings_store.dart';
import '../../state/focus_mode_store.dart';
import '../../utils/task_title_formatter.dart';
import 'focus_mode_bar.dart';
import 'focus_mode_settings_dialog.dart';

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

          return AlertDialog(
            title: Text(
              formatTaskTitle(currentTask.title),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            content: SizedBox(
              width: 440,
              height: MediaQuery.sizeOf(context).height * 0.72,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (currentTask.description.trim().isNotEmpty) ...[
                            Text(
                              'Description',
                              style: Theme.of(
                                context,
                              ).textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                currentTask.description.trim(),
                                textAlign: TextAlign.left,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          Text(
                            'Task Details',
                            style: Theme.of(
                              context,
                            ).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              children: [
                                _TaskDetailRow(
                                  icon: Icons.schedule_rounded,
                                  label: 'Work Time',
                                  value: _formatDuration(
                                    currentTask.workTimeSeconds,
                                  ),
                                ),
                                _TaskDetailRow(
                                  icon: Icons.category_rounded,
                                  label: 'Category',
                                  value:
                                      (categoryName?.trim().isNotEmpty ?? false)
                                      ? categoryName!.trim()
                                      : 'General',
                                ),
                                _TaskDetailRow(
                                  icon: Icons.flag_rounded,
                                  label: 'Deadline',
                                  value: currentTask.deadlineAt == null
                                      ? 'Not set'
                                      : _formatDateTime(currentTask.deadlineAt!),
                                ),
                                _TaskDetailRow(
                                  icon: Icons.info_outline_rounded,
                                  label: 'Status',
                                  value: currentTask.completed
                                      ? 'Completed'
                                      : 'Active',
                                ),
                                _TaskDetailRow(
                                  icon: Icons.play_arrow_rounded,
                                  label: 'Start',
                                  value: _formatDateTime(currentTask.startAt),
                                ),
                                _TaskDetailRow(
                                  icon: Icons.stop_rounded,
                                  label: 'End',
                                  value: _formatDateTime(currentTask.endAt),
                                ),
                                if (currentTask.completedAt != null)
                                  _TaskDetailRow(
                                    icon: Icons.celebration_outlined,
                                    label: 'Completed At',
                                    value: _formatDateTime(
                                      currentTask.completedAt!,
                                    ),
                                  ),
                                _TaskDetailRow(
                                  icon: Icons.upload_file_rounded,
                                  label: 'Created',
                                  value: currentTask.createdAt == null
                                      ? 'Not synced yet'
                                      : _formatDateTime(currentTask.createdAt!),
                                ),
                                _TaskDetailRow(
                                  icon: Icons.update_rounded,
                                  label: 'Updated',
                                  value: currentTask.updatedAt == null
                                      ? 'Not synced yet'
                                      : _formatDateTime(currentTask.updatedAt!),
                                  isLast: true,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                  if (!currentTask.completed) ...[
                    FocusModeBar(
                      enabled: focusDraft.enabled,
                      blockedCount: focusDraft.blockedApps.length,
                      strictMode: focusDraft.strictMode,
                      useDoNotDisturb: focusDraft.useDoNotDisturb,
                      onToggle: (value) {
                        setDialogState(() {
                          focusDraft = focusDraft.copyWith(
                            enabled: value,
                          );
                        });
                      },
                      onSettings: openSettings,
                    ),
                    const SizedBox(height: 10),
                  ],
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!currentTask.completed)
                              TextButton.icon(
                                onPressed: () async {
                                  await onToggleComplete(true);
                                  if (!dialogContext.mounted) return;
                                  Navigator.of(dialogContext).pop();
                                },
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Mark as Completed'),
                              )
                            else
                              TextButton.icon(
                                onPressed: () async {
                                  await onToggleComplete(false);
                                  if (!dialogContext.mounted) return;
                                  Navigator.of(dialogContext).pop();
                                },
                                icon: const Icon(
                                  Icons.radio_button_unchecked,
                                ),
                                label: const Text('Mark as Incomplete'),
                              ),
                            TextButton.icon(
                              onPressed: () async {
                                final updatedTask = await onEdit(currentTask);
                                if (updatedTask != null) {
                                  currentTask = updatedTask;
                                }
                                if (!context.mounted) return;
                                setDialogState(() {});
                              },
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Edit'),
                            ),
                          ],
                        ),
                        if (!currentTask.completed) ...[
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: () async {
                              onStartTimerConfigured?.call(focusDraft);
                              Navigator.of(
                                dialogContext,
                              ).pop(TaskActionResult.startTimer);
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Start Timer'),
                          ),
                        ],
                        const SizedBox(height: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.error,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.error.withValues(alpha: 0.08),
                          ),
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(TaskActionResult.delete),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Delete'),
                        ),
                      ],
                    ),
                  ),
                ],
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
    blockedApps: hasBlocking
        ? settings.defaultFocusModeBlockedApps
        : const <String>{},
  );
}

class _TaskDetailRow extends StatelessWidget {
  const _TaskDetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: isLast
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.35,
                  ),
                ),
              ),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDuration(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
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
