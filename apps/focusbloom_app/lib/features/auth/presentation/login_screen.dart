import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/auth/password_validation.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/presentation/widgets/auth_password_field.dart';
import '../../../shared/presentation/widgets/auth_screen_shell.dart';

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

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) {
      return 'Email is required';
    }

    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailRegex.hasMatch(email)) {
      return 'Please enter a valid email address';
    }
    return null;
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
      if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AuthScreenShell(
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('login_email_field'),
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
              validator: _validateEmail,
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
            const SizedBox(height: 22),
            FilledButton(
              key: const Key('login_button'),
              onPressed: _isSubmitting ? null : _onLoginPressed,
              child: _isSubmitting && _activeAction == _AuthAction.login
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Text('Login'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('sign_up_button'),
              onPressed: _isSubmitting ? null : _onSignUpPressed,
              child: _isSubmitting && _activeAction == _AuthAction.signUp
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Text('Sign Up'),
            ),
            if (_authMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _authMessage!,
                key: const Key('auth_message'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color:
                      _authMessage == 'Login successful.' ||
                          _authMessage == 'Sign up successful.'
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _AuthAction { login, signUp }
