import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/user_profile_service.dart';
import 'auth_dialog_shell.dart';
import 'auth_message_text.dart';

class ChangeProfileNameDialog extends StatefulWidget {
  const ChangeProfileNameDialog({super.key});

  @override
  State<ChangeProfileNameDialog> createState() =>
      _ChangeProfileNameDialogState();
}

class _ChangeProfileNameDialogState extends State<ChangeProfileNameDialog> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadCurrentName();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentName() async {
    try {
      final name = await UserProfileService.instance.fetchCurrentUserName();
      if (!mounted) return;
      _firstNameController.text = name.firstName;
      _lastNameController.text = name.lastName;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not load your current name.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _message = null;
    });

    try {
      await UserProfileService.instance.updateCurrentUserName(
        firstName: _firstNameController.text,
        lastName: _lastNameController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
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
            : 'Could not update name (${error.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not update name.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  String? _validateFirstName(String? value) {
    final name = UserProfileService.instance.normalizeNamePart(value ?? '');
    if (name.isEmpty) return 'First name is required';
    if (name.length < 2) return 'First name is too short';
    if (name.length > 40) return 'First name is too long';
    return null;
  }

  String? _validateLastName(String? value) {
    final name = UserProfileService.instance.normalizeNamePart(value ?? '');
    if (name.length > 40) return 'Last name is too long';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AuthDialogShell(
      title: 'Edit Name',
      formKey: _formKey,
      confirmLabel: 'Save',
      isSubmitting: _isSubmitting || _isLoading,
      onSubmit: _submit,
      children: [
        if (_isLoading)
          const Center(child: CircularProgressIndicator())
        else ...[
          TextFormField(
            key: const Key('change_profile_first_name_field'),
            controller: _firstNameController,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.givenName],
            decoration: const InputDecoration(
              labelText: 'First Name',
              prefixIcon: Icon(Icons.person_outline),
              border: OutlineInputBorder(),
            ),
            validator: _validateFirstName,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('change_profile_last_name_field'),
            controller: _lastNameController,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.familyName],
            decoration: const InputDecoration(
              labelText: 'Last Name',
              prefixIcon: Icon(Icons.badge_outlined),
              border: OutlineInputBorder(),
            ),
            onFieldSubmitted: (_) => _submit(),
            validator: _validateLastName,
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: 12),
          AuthMessageText(message: _message!),
        ],
      ],
    );
  }
}
