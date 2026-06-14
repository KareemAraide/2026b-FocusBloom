import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/password_validation.dart';
import '../../data/auth_password_service.dart';
import '../../state/app_connectivity_store.dart';
import 'auth_dialog_shell.dart';
import 'auth_message_text.dart';
import 'auth_password_field.dart';

class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key});

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _oldPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      setState(() {
        _errorMessage = 'Changing password requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await AuthPasswordService.instance.changePassword(
        currentPassword: _oldPasswordController.text,
        newPassword: _newPasswordController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not change password (${error.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not change password.';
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
      title: 'Change Password',
      formKey: _formKey,
      confirmLabel: 'Update',
      isSubmitting: _isSubmitting,
      onSubmit: _submit,
      children: [
        AuthPasswordField(
          fieldKey: const Key('old_password_field'),
          controller: _oldPasswordController,
          labelText: 'Old Password',
          textInputAction: TextInputAction.next,
          validator: (value) =>
              validatePassword(value, requireMinLength: false),
        ),
        const SizedBox(height: 12),
        AuthPasswordField(
          fieldKey: const Key('new_password_field'),
          controller: _newPasswordController,
          labelText: 'New Password',
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          validator: validatePassword,
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          AuthMessageText(message: _errorMessage!),
        ],
      ],
    );
  }
}
