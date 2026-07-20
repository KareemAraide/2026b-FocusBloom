import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../shared/auth/password_validation.dart';
import '../../../shared/data/google_auth_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/auth_email_field.dart';
import '../../../shared/presentation/widgets/auth_message_text.dart';
import '../../../shared/presentation/widgets/auth_password_field.dart';
import '../../../shared/presentation/widgets/auth_screen_shell.dart';
import '../../../shared/presentation/widgets/auth_submit_button.dart';
import '../../../shared/presentation/widgets/forgot_password_dialog.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';
import 'sign_up_screen.dart';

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
  bool _isGoogleSubmitting = false;
  String? _authMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onLoginPressed() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      setState(() {
        _authMessage = 'Login requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _authMessage = null;
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await UserGoldService.instance.ensureAndLoadForUser(credential.user?.uid);
      await UserSettingsService.instance.ensureAndLoadForUser(
        credential.user?.uid,
      );
      await HistoryService.instance.logSessionEvent(
        action: 'login',
        email: email,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _authMessage = 'Login successful.';
      });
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

  Future<void> _onGoogleLoginPressed() async {
    FocusScope.of(context).unfocus();
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      setState(() {
        _authMessage = 'Google sign-in requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isGoogleSubmitting = true;
      _authMessage = null;
    });

    try {
      final credential = await GoogleAuthService.instance.signInWithGoogle();
      final email = credential.user?.email?.trim();
      await UserGoldService.instance.ensureAndLoadForUser(credential.user?.uid);
      await UserSettingsService.instance.ensureAndLoadForUser(
        credential.user?.uid,
      );
      await HistoryService.instance.logSessionEvent(
        action: 'login',
        email: email,
      );
      if (!mounted) return;
      setState(() {
        _isGoogleSubmitting = false;
        _authMessage = 'Google sign-in successful.';
      });
    } on GoogleAuthCancelledException {
      if (!mounted) return;
      setState(() {
        _isGoogleSubmitting = false;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _isGoogleSubmitting = false;
        _authMessage = _googleAuthErrorMessage(error);
      });
    } on GoogleSignInException catch (error) {
      if (!mounted) return;
      setState(() {
        _isGoogleSubmitting = false;
        _authMessage = _googleSignInErrorMessage(error);
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _isGoogleSubmitting = false;
        _authMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isGoogleSubmitting = false;
        _authMessage = 'Could not sign in with Google.';
      });
    }
  }

  String _googleAuthErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'account-exists-with-different-credential' =>
        'An account already exists with this email. Log in with email first, then connect Google in User Settings.',
      'network-request-failed' =>
        'Google sign-in needs an internet connection.',
      _ =>
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not sign in with Google (${error.code}).',
    };
  }

  String _googleSignInErrorMessage(GoogleSignInException error) {
    return switch (error.code) {
      GoogleSignInExceptionCode.clientConfigurationError =>
        error.description?.trim().isNotEmpty == true
            ? 'Google sign-in configuration error: ${error.description!.trim()}'
            : 'Google sign-in is not configured correctly.',
      GoogleSignInExceptionCode.providerConfigurationError =>
        error.description?.trim().isNotEmpty == true
            ? 'Google Play Services configuration error: ${error.description!.trim()}'
            : 'Google Play Services could not complete sign-in.',
      GoogleSignInExceptionCode.uiUnavailable =>
        'Google sign-in could not open on this device.',
      GoogleSignInExceptionCode.unknownError =>
        error.description?.trim().isNotEmpty == true
            ? error.description!.trim()
            : 'Could not sign in with Google.',
      _ => error.description?.trim().isNotEmpty == true
          ? error.description!.trim()
          : 'Could not sign in with Google.',
    };
  }

  void _openSignUp() {
    Navigator.of(context).pushNamed(
      AppRoutes.signUp,
      arguments: SignUpScreenArguments(
        initialEmail: _emailController.text.trim(),
      ),
    );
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
        final isBusy = _isSubmitting || _isGoogleSubmitting;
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
                    onPressed: isBusy || isOffline ? null : _openForgotPassword,
                    child: const Text('Forgot password?'),
                  ),
                ),
                const SizedBox(height: 12),
                AuthSubmitButton(
                  buttonKey: const Key('login_button'),
                  onPressed: isBusy || isOffline ? null : _onLoginPressed,
                  isLoading: _isSubmitting,
                  label: 'Login',
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const Key('google_sign_in_button'),
                  onPressed: isBusy || isOffline ? null : _onGoogleLoginPressed,
                  icon: _isGoogleSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.g_mobiledata_rounded),
                  label: const Text('Continue with Google'),
                ),
                const SizedBox(height: 10),
                AuthSubmitButton(
                  buttonKey: const Key('sign_up_button'),
                  onPressed: isBusy || isOffline ? null : _openSignUp,
                  isLoading: false,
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
                        _authMessage == 'Google sign-in successful.',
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
