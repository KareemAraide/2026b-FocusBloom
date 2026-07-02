import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../auth/password_validation.dart';
import '../../data/auth_password_service.dart';
import '../../state/app_connectivity_store.dart';
import 'auth_dialog_shell.dart';
import 'auth_message_text.dart';
import 'auth_password_field.dart';

class AddEmailSignInDialog extends StatefulWidget {
  const AddEmailSignInDialog({super.key});

  @override
  State<AddEmailSignInDialog> createState() => _AddEmailSignInDialogState();
}

class _AddEmailSignInDialogState extends State<AddEmailSignInDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    try {
      _emailController.text = FirebaseAuth.instance.currentUser?.email ?? '';
    } catch (_) {
      _emailController.text = '';
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      setState(() {
        _errorMessage = 'Setting a password requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await AuthPasswordService.instance.addEmailSignInToCurrentUser(
        email: _emailController.text,
        newPassword: _passwordController.text,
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
        _errorMessage = switch (error.code) {
          'provider-already-linked' =>
            'Email sign-in is already enabled for this account.',
          'email-already-in-use' =>
            'This email is already used by another FocusBloom account.',
          'requires-recent-login' =>
            'Sign in again before adding email sign-in.',
          'network-request-failed' =>
            'Adding email sign-in needs an internet connection.',
          _ =>
            error.message?.trim().isNotEmpty == true
                ? error.message!.trim()
                : 'Could not add email sign-in (${error.code}).',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not add email sign-in.';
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
      title: 'Add Email Sign-In',
      formKey: _formKey,
      confirmLabel: 'Add',
      isSubmitting: _isSubmitting,
      onSubmit: _submit,
      children: [
        const Text(
          'Add an email sign-in method to this account before disconnecting Google.',
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('add_email_sign_in_email_field'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(
            labelText: 'Email',
            hintText: 'name@example.com',
            prefixIcon: Icon(Icons.mail_outline),
            border: OutlineInputBorder(),
          ),
          validator: (value) {
            final email = value?.trim() ?? '';
            if (email.isEmpty) {
              return 'Email is required';
            }
            final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
            if (!emailRegex.hasMatch(email)) {
              return 'Please enter a valid email address';
            }
            return null;
          },
        ),
        const SizedBox(height: 12),
        AuthPasswordField(
          fieldKey: const Key('add_email_sign_in_password_field'),
          controller: _passwordController,
          labelText: 'Password',
          textInputAction: TextInputAction.next,
          validator: validatePassword,
        ),
        const SizedBox(height: 12),
        AuthPasswordField(
          fieldKey: const Key('confirm_add_email_sign_in_password_field'),
          controller: _confirmPasswordController,
          labelText: 'Confirm Password',
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          validator: (value) {
            final passwordError = validatePassword(value);
            if (passwordError != null) return passwordError;
            if (value != _passwordController.text) {
              return 'Passwords do not match.';
            }
            return null;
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
