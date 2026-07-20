import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/auth/password_validation.dart';
import '../../../shared/data/auth_password_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/user_profile_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/presentation/widgets/auth_email_field.dart';
import '../../../shared/presentation/widgets/auth_message_text.dart';
import '../../../shared/presentation/widgets/auth_password_field.dart';
import '../../../shared/presentation/widgets/auth_screen_shell.dart';
import '../../../shared/presentation/widgets/auth_submit_button.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';

class SignUpScreenArguments {
  const SignUpScreenArguments({this.initialEmail});

  final String? initialEmail;
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _didReadArguments = false;
  bool _isSubmitting = false;
  String? _authMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didReadArguments) return;
    _didReadArguments = true;

    final arguments = ModalRoute.of(context)?.settings.arguments;
    if (arguments is SignUpScreenArguments) {
      _emailController.text = arguments.initialEmail?.trim() ?? '';
    }
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onSignUpPressed() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      setState(() {
        _authMessage = 'Sign up requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _authMessage = null;
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final firstName = UserProfileService.instance.normalizeNamePart(
      _firstNameController.text,
    );
    final lastName = UserProfileService.instance.normalizeNamePart(
      _lastNameController.text,
    );

    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);
      await UserProfileService.instance.updateCurrentUserName(
        firstName: firstName,
        lastName: lastName,
      );
      await UserGoldService.instance.ensureAndLoadForUser(credential.user?.uid);
      await UserSettingsService.instance.ensureAndLoadForUser(
        credential.user?.uid,
      );
      await AuthPasswordService.instance.sendVerificationEmail();
      await HistoryService.instance.logSessionEvent(
        action: 'login',
        email: email,
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (error) {
      final message = error.message?.trim().isNotEmpty == true
          ? error.message!.trim()
          : 'Authentication failed (${error.code}).';
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _authMessage = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _authMessage = 'Unexpected error. Please try again.';
      });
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

  void _returnToLogin() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppConnectivityStore.instance,
      builder: (context, _) {
        final isOffline = AppConnectivityStore.instance.isOffline;
        return AuthScreenShell(
          title: 'Create Account',
          subtitle: 'Start your FocusBloom progress',
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isOffline) ...[
                  const OfflineNotice(
                    message: 'Sign up needs an internet connection.',
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  key: const Key('signup_first_name_field'),
                  controller: _firstNameController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.givenName],
                  decoration: const InputDecoration(
                    labelText: 'First Name',
                    hintText: 'First name',
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateFirstName,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('signup_last_name_field'),
                  controller: _lastNameController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.familyName],
                  decoration: const InputDecoration(
                    labelText: 'Last Name',
                    hintText: 'Last name',
                    prefixIcon: Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: _validateLastName,
                ),
                const SizedBox(height: 16),
                AuthEmailField(
                  fieldKey: const Key('signup_email_field'),
                  controller: _emailController,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                AuthPasswordField(
                  fieldKey: const Key('signup_password_field'),
                  controller: _passwordController,
                  labelText: 'Password',
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _onSignUpPressed(),
                  validator: validatePassword,
                ),
                const SizedBox(height: 20),
                AuthSubmitButton(
                  buttonKey: const Key('create_account_button'),
                  onPressed: _isSubmitting || isOffline
                      ? null
                      : _onSignUpPressed,
                  isLoading: _isSubmitting,
                  label: 'Sign Up',
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('return_to_login_button'),
                  onPressed: _isSubmitting ? null : _returnToLogin,
                  child: const Text('Already have an account? Log in'),
                ),
                if (_authMessage != null) ...[
                  const SizedBox(height: 12),
                  AuthMessageText(
                    key: const Key('signup_auth_message'),
                    message: _authMessage!,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
