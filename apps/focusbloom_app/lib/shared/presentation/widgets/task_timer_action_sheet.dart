import 'package:flutter/material.dart';

import '../../models/focus_task.dart';
import '../../state/focus_mode_store.dart';
import '../../utils/task_title_formatter.dart';
import 'focus_mode_bar.dart';
import 'focus_mode_settings_dialog.dart';

enum TaskActionResult { startTimer, edit, delete }

Future<TaskActionResult?> showTaskTimerActionSheet({
  required BuildContext context,
  required FocusTask task,
  required Future<void> Function(bool value) onToggleComplete,
  required Future<void> Function() onEdit,
}) {
  final isCompleted = task.completed;

  return showDialog<TaskActionResult>(
    context: context,
    builder: (dialogContext) {
      final store = FocusModeStore.instance;
      return StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> openSettings() async {
            final saved = await showFocusModeSettingsDialog(
              context: context,
              availableApps: FocusModeStore.mockApps,
              initiallyBlockedApps: store.blockedApps,
            );
            if (saved == null) return;
            store.setBlockedApps(saved);
            setDialogState(() {});
          }

          return AlertDialog(
            title: Text(
              formatTaskTitle(task.title),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (task.description.trim().isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      task.description.trim(),
                      textAlign: TextAlign.left,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                FocusModeBar(
                  enabled: store.enabled,
                  blockedCount: store.blockedCount,
                  onToggle: (value) {
                    store.setEnabled(value);
                    setDialogState(() {});
                  },
                  onSettings: openSettings,
                ),
                const SizedBox(height: 12),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!isCompleted)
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
                              icon: const Icon(Icons.radio_button_unchecked),
                              label: const Text('Mark as Incomplete'),
                            ),
                          TextButton.icon(
                            onPressed: () async {
                              await onEdit();
                              if (!context.mounted) return;
                              setDialogState(() {});
                            },
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit'),
                          ),
                        ],
                      ),
                      if (!isCompleted) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(
                            dialogContext,
                          ).pop(TaskActionResult.startTimer),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Start Timer'),
                        ),
                      ],
                      const SizedBox(height: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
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
          );
        },
      );
    },
  );
}
