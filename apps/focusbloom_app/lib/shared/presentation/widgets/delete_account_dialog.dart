import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/password_validation.dart';
import '../../data/account_deletion_service.dart';
import '../../data/google_auth_service.dart';
import '../../state/app_connectivity_store.dart';
import 'auth_dialog_shell.dart';
import 'auth_message_text.dart';
import 'auth_password_field.dart';

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key, this.user});

  final User? user;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      setState(() {
        _errorMessage =
            'Deleting your account requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      if (_isGoogleOnly) {
        await AccountDeletionService.instance.deleteCurrentGoogleAccount();
      } else {
        await AccountDeletionService.instance.deleteCurrentAccount(
          currentPassword: _passwordController.text,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on GoogleAuthCancelledException {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Google confirmation was cancelled.';
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _friendlyAuthError(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not delete account.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  String _friendlyAuthError(FirebaseAuthException error) {
    switch (error.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'The password was incorrect.';
      case 'requires-recent-login':
        return 'Please log in again before deleting your account.';
      case 'network-request-failed':
        return 'Could not delete account because the network is unavailable.';
      default:
        return error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not delete account (${error.code}).';
    }
  }

  User? get _currentUser {
    final injectedUser = widget.user;
    if (injectedUser != null) return injectedUser;
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool get _isGoogleOnly => GoogleAuthService.isGoogleOnly(_currentUser);

  @override
  Widget build(BuildContext context) {
    return AuthDialogShell(
      title: 'Delete Account',
      formKey: _formKey,
      confirmLabel: 'Delete',
      isSubmitting: _isSubmitting,
      onSubmit: _submit,
      children: [
        Text(
          _isGoogleOnly
              ? 'This permanently deletes your account and saved FocusBloom data. You will confirm with Google before deletion.'
              : 'This permanently deletes your account and saved FocusBloom data.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (!_isGoogleOnly) ...[
          const SizedBox(height: 12),
          AuthPasswordField(
            fieldKey: const Key('delete_account_password_field'),
            controller: _passwordController,
            labelText: 'Current Password',
            textInputAction: TextInputAction.next,
            validator: (value) =>
                validatePassword(value, requireMinLength: false),
          ),
        ],
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('delete_account_confirmation_field'),
          controller: _confirmationController,
          decoration: const InputDecoration(
            labelText: 'Type DELETE to confirm',
            border: OutlineInputBorder(),
          ),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          validator: (value) {
            if (value?.trim() == 'DELETE') return null;
            return 'Type DELETE to confirm account deletion.';
          },
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          AuthMessageText(message: _errorMessage!),
        ],
      ],
    );
  }
}
