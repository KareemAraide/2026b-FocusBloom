import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/password_validation.dart';
import '../../data/auth_password_service.dart';
import '../../state/app_connectivity_store.dart';
import 'auth_dialog_shell.dart';
import 'auth_email_field.dart';
import 'auth_message_text.dart';
import 'auth_password_field.dart';

class ChangeEmailDialog extends StatefulWidget {
  const ChangeEmailDialog({super.key});

  @override
  State<ChangeEmailDialog> createState() => _ChangeEmailDialogState();
}

class _ChangeEmailDialogState extends State<ChangeEmailDialog> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newEmailController = TextEditingController();

  bool _isSubmitting = false;
  String? _message;
  bool _isSuccess = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newEmailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      setState(() {
        _message = 'Changing email requires an internet connection.';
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
      await AuthPasswordService.instance.requestEmailChange(
        currentPassword: _currentPasswordController.text,
        newEmail: _newEmailController.text,
      );
      if (!mounted) return;
      setState(() {
        _message =
            'Verification email sent. The account email will change after the link is confirmed.';
        _isSuccess = true;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not request email change (${error.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not request email change.';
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
      title: 'Change Email',
      formKey: _formKey,
      confirmLabel: 'Send Verification',
      isSubmitting: _isSubmitting,
      onSubmit: _submit,
      children: [
        AuthPasswordField(
          fieldKey: const Key('change_email_password_field'),
          controller: _currentPasswordController,
          labelText: 'Current Password',
          textInputAction: TextInputAction.next,
          validator: (value) =>
              validatePassword(value, requireMinLength: false),
        ),
        const SizedBox(height: 12),
        AuthEmailField(
          fieldKey: const Key('change_email_new_email_field'),
          controller: _newEmailController,
          labelText: 'New Email',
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
