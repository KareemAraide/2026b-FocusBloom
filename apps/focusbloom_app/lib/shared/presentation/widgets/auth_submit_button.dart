import 'package:flutter/material.dart';

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
    this.outlined = false,
    this.buttonKey,
    super.key,
  });

  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;
  final bool outlined;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) {
    final child = isLoading
        ? const SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          )
        : Text(label);

    if (outlined) {
      return OutlinedButton(
        key: buttonKey,
        onPressed: isLoading ? null : onPressed,
        child: child,
      );
    }

    return FilledButton(
      key: buttonKey,
      onPressed: isLoading ? null : onPressed,
      child: child,
    );
  }
}
