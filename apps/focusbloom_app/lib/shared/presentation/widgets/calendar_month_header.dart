import 'package:flutter/material.dart';

class CalendarMonthHeader extends StatelessWidget {
  const CalendarMonthHeader({
    required this.label,
    required this.onPrevious,
    required this.onNext,
    this.titleKey,
    super.key,
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left_rounded),
          style: IconButton.styleFrom(
            backgroundColor: theme.colorScheme.surfaceContainer,
          ),
        ),
        Expanded(
          child: Text(
            label,
            key: titleKey,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
            ),
          ),
        ),
        IconButton(
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right_rounded),
          style: IconButton.styleFrom(
            backgroundColor: theme.colorScheme.surfaceContainer,
          ),
        ),
      ],
    );
  }
}
