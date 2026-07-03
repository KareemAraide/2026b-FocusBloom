import 'package:flutter/material.dart';

enum HomeCreateTaskAction { generateWithAi, addManually }

Future<HomeCreateTaskAction?> showHomeCreateTaskSheet({
  required BuildContext context,
}) {
  return showModalBottomSheet<HomeCreateTaskAction>(
    context: context,
    showDragHandle: true,
    backgroundColor: const Color(0xFFFAFCF3),
    barrierColor: Colors.black.withValues(alpha: 0.34),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (context) {
      final theme = Theme.of(context);

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Create a task',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF171B1A),
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Let AI plan it, or add the details yourself.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF535B58),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              _CreateTaskChoice(
                icon: Icons.auto_awesome_rounded,
                title: 'Generate with AI',
                subtitle: 'Describe it, AI fills in time & priority',
                accentColor: const Color(0xFF7861C9),
                onTap: () => Navigator.of(
                  context,
                ).pop(HomeCreateTaskAction.generateWithAi),
              ),
              const SizedBox(height: 12),
              _CreateTaskChoice(
                icon: Icons.edit_note_rounded,
                title: 'Add manually',
                subtitle: 'Set title, time and due date yourself',
                accentColor: const Color(0xFF4EAF77),
                onTap: () =>
                    Navigator.of(context).pop(HomeCreateTaskAction.addManually),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _CreateTaskChoice extends StatelessWidget {
  const _CreateTaskChoice({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.white.withValues(alpha: 0.48),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE1E5DB)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: accentColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: const Color(0xFF202422),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF59615E),
                        fontWeight: FontWeight.w600,
                      ),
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
