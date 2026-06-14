import 'package:flutter/material.dart';

class AuthMessageText extends StatelessWidget {
  const AuthMessageText({
    required this.message,
    this.isSuccess = false,
    this.textAlign = TextAlign.center,
    super.key,
  });

  final String message;
  final bool isSuccess;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      message,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: isSuccess ? theme.colorScheme.primary : theme.colorScheme.error,
      ),
      textAlign: textAlign,
    );
  }
}
