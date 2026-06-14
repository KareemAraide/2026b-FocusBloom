import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/auth_password_service.dart';
import '../../state/app_connectivity_store.dart';
import 'auth_dialog_shell.dart';
import 'auth_email_field.dart';
import 'auth_message_text.dart';

class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;

  bool _isSubmitting = false;
  String? _message;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      setState(() {
        _message = 'Password reset requires an internet connection.';
        _isSuccess = false;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _message = null;
      _isSuccess = false;
    });

    try {
      await AuthPasswordService.instance.sendPasswordResetEmail(
        _emailController.text,
      );
      if (!mounted) return;
      setState(() {
        _message = 'Password reset email sent. Check your inbox.';
        _isSuccess = true;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not send reset email (${error.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not send reset email.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthDialogShell(
      title: 'Reset Password',
      formKey: _formKey,
      confirmLabel: 'Send Email',
      isSubmitting: _isSubmitting,
      onSubmit: _submit,
      children: [
        const Text(
          'Enter your account email and Firebase will send a password reset link.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        AuthEmailField(
          fieldKey: const Key('forgot_password_email_field'),
          controller: _emailController,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          AuthMessageText(message: _message!, isSuccess: _isSuccess),
        ],
      ],
    );
  }
}
