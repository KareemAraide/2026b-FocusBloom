import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/auth/password_validation.dart';
import '../../../shared/data/auth_password_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/presentation/widgets/auth_email_field.dart';
import '../../../shared/presentation/widgets/auth_message_text.dart';
import '../../../shared/presentation/widgets/auth_password_field.dart';
import '../../../shared/presentation/widgets/auth_screen_shell.dart';
import '../../../shared/presentation/widgets/auth_submit_button.dart';
import '../../../shared/presentation/widgets/forgot_password_dialog.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSubmitting = false;
  _AuthAction? _activeAction;
  String? _authMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onLoginPressed() async {
    await _authenticate(isSignUp: false);
  }

  Future<void> _onSignUpPressed() async {
    await _authenticate(isSignUp: true);
  }

  Future<void> _authenticate({required bool isSignUp}) async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      setState(() {
        _authMessage = isSignUp
            ? 'Sign up requires an internet connection.'
            : 'Login requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _activeAction = isSignUp ? _AuthAction.signUp : _AuthAction.login;
      _authMessage = null;
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (isSignUp) {
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);
        await UserGoldService.instance.ensureAndLoadForUser(
          credential.user?.uid,
        );
        await UserSettingsService.instance.ensureAndLoadForUser(
          credential.user?.uid,
        );
        await AuthPasswordService.instance.sendVerificationEmail();
      } else {
        final credential = await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email, password: password);
        await UserGoldService.instance.ensureAndLoadForUser(
          credential.user?.uid,
        );
        await UserSettingsService.instance.ensureAndLoadForUser(
          credential.user?.uid,
        );
      }
      await HistoryService.instance.logSessionEvent(
        action: 'login',
        email: email,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _activeAction = null;
        _authMessage = isSignUp ? 'Sign up successful.' : 'Login successful.';
      });
    } on FirebaseAuthException catch (error) {
      final message = error.message?.trim().isNotEmpty == true
          ? error.message!.trim()
          : 'Authentication failed (${error.code}).';
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _activeAction = null;
        _authMessage = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _activeAction = null;
        _authMessage = 'Unexpected error. Please try again.';
      });
    }
  }

  Future<void> _openForgotPassword() async {
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      setState(() {
        _authMessage = 'Password reset requires an internet connection.';
      });
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) =>
          ForgotPasswordDialog(initialEmail: _emailController.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppConnectivityStore.instance,
      builder: (context, _) {
        final isOffline = AppConnectivityStore.instance.isOffline;
        return AuthScreenShell(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isOffline) ...[
                  const OfflineNotice(
                    message:
                        'Login and sign up need an internet connection. Already signed-in users can keep using offline-capable features.',
                  ),
                  const SizedBox(height: 16),
                ],
                AuthEmailField(
                  fieldKey: const Key('login_email_field'),
                  controller: _emailController,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                AuthPasswordField(
                  fieldKey: const Key('login_password_field'),
                  controller: _passwordController,
                  labelText: 'Password',
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _onLoginPressed(),
                  validator: validatePassword,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('forgot_password_button'),
                    onPressed: _isSubmitting || isOffline
                        ? null
                        : _openForgotPassword,
                    child: const Text('Forgot password?'),
                  ),
                ),
                const SizedBox(height: 12),
                AuthSubmitButton(
                  buttonKey: const Key('login_button'),
                  onPressed: _isSubmitting || isOffline
                      ? null
                      : _onLoginPressed,
                  isLoading:
                      _isSubmitting && _activeAction == _AuthAction.login,
                  label: 'Login',
                ),
                const SizedBox(height: 10),
                AuthSubmitButton(
                  buttonKey: const Key('sign_up_button'),
                  onPressed: _isSubmitting || isOffline
                      ? null
                      : _onSignUpPressed,
                  isLoading:
                      _isSubmitting && _activeAction == _AuthAction.signUp,
                  outlined: true,
                  label: 'Sign Up',
                ),
                if (_authMessage != null) ...[
                  const SizedBox(height: 12),
                  AuthMessageText(
                    key: const Key('auth_message'),
                    message: _authMessage!,
                    isSuccess:
                        _authMessage == 'Login successful.' ||
                        _authMessage == 'Sign up successful.',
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

enum _AuthAction { login, signUp }
