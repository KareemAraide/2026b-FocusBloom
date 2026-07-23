import 'package:flutter/material.dart';

Future<bool> showFocusModeAccessibilityDisclosure(BuildContext context) async {
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final colorScheme = theme.colorScheme;

      return AlertDialog(
        title: const Text('Accessibility Service Disclosure'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FocusBloom uses Android Accessibility Service only for '
                'Focus Mode app blocking.',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'When you start a focus session and choose blocked apps, '
                'FocusBloom uses Accessibility events to detect when one of '
                'those selected apps is opened. It then redirects you back to '
                'FocusBloom so you can stay with the active timer.',
              ),
              const SizedBox(height: 12),
              const Text(
                'FocusBloom does not use Accessibility Service to read private '
                'messages, passwords, payment details, screen text, or content '
                'from other apps.',
              ),
              const SizedBox(height: 12),
              const Text(
                'FocusBloom does not collect or share personal or sensitive '
                'user data through Accessibility Service.',
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'This permission is optional. You can turn it off at any '
                  'time in Android settings.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Agree and open settings'),
          ),
        ],
      );
    },
  );

  return accepted == true;
}
