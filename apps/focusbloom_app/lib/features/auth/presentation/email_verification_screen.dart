import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/data/auth_password_service.dart';
import '../../../shared/presentation/widgets/auth_message_text.dart';
import '../../../shared/presentation/widgets/auth_screen_shell.dart';
import '../../../shared/presentation/widgets/offline_logout_confirmation_dialog.dart';
import '../../../shared/presentation/widgets/offline_notice.dart';
import '../../../shared/state/app_connectivity_store.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({
    required this.user,
    required this.onVerified,
    required this.onLogout,
    super.key,
  });

  final User user;
  final Future<void> Function() onVerified;
  final Future<void> Function() onLogout;

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  static const _resendCooldownDuration = Duration(seconds: 45);

  Timer? _pollTimer;
  Timer? _resendCooldownTimer;
  bool _isChecking = false;
  bool _isResending = false;
  bool _isLoggingOut = false;
  bool _hasVerified = false;
  int _resendCooldownSeconds = 0;
  String? _message;
  bool _messageIsSuccess = false;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_checkVerification());
    });
    unawaited(_checkVerification());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _resendCooldownTimer?.cancel();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendCooldownTimer?.cancel();
    setState(() {
      _resendCooldownSeconds = _resendCooldownDuration.inSeconds;
    });
    _resendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldownSeconds <= 1) {
        timer.cancel();
        setState(() {
          _resendCooldownSeconds = 0;
        });
        return;
      }
      setState(() {
        _resendCooldownSeconds--;
      });
    });
  }

  Future<void> _checkVerification() async {
    if (_isChecking || _hasVerified) return;
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      if (!mounted) return;
      setState(() {
        _message = 'Verification checks need an internet connection.';
        _messageIsSuccess = false;
      });
      return;
    }
    setState(() {
      _isChecking = true;
    });

    try {
      final isVerified = await AuthPasswordService.instance
          .reloadAndCheckEmailVerified();
      if (!mounted) return;
      if (isVerified) {
        _hasVerified = true;
        _pollTimer?.cancel();
        setState(() {
          _message = 'Email verified. Loading your account...';
          _messageIsSuccess = true;
        });
        await widget.onVerified();
        return;
      }
      setState(() {
        _message = 'Waiting for email verification...';
        _messageIsSuccess = true;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Could not check verification status (${error.code}).';
        _messageIsSuccess = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not check verification status.';
        _messageIsSuccess = false;
      });
    } finally {
      if (mounted && !_hasVerified) {
        setState(() {
          _isChecking = false;
        });
      }
    }
  }

  Future<void> _resendVerificationEmail() async {
    final isOnline = await AppConnectivityStore.instance.refreshNow();
    if (!isOnline) {
      setState(() {
        _message =
            'Resending verification email requires an internet connection.';
        _messageIsSuccess = false;
      });
      return;
    }

    setState(() {
      _isResending = true;
      _message = null;
      _messageIsSuccess = false;
    });

    try {
      await AuthPasswordService.instance.sendVerificationEmail();
      if (!mounted) return;
      _startResendCooldown();
      setState(() {
        _message = 'Verification email sent again.';
        _messageIsSuccess = true;
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = _verificationErrorMessage(error);
        _messageIsSuccess = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not resend verification email.';
        _messageIsSuccess = false;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isResending = false;
        });
      }
    }
  }

  String _verificationErrorMessage(FirebaseAuthException error) {
    if (error.code == 'too-many-requests') {
      return 'Firebase temporarily blocked verification emails from this device. Please wait and try again later, or test from another device/network.';
    }
    return error.message?.trim().isNotEmpty == true
        ? error.message!.trim()
        : 'Could not resend verification email (${error.code}).';
  }

  Future<void> _logout() async {
    if (AppConnectivityStore.instance.isOffline) {
      final confirmed = await showOfflineLogoutConfirmationDialog(context);
      if (!confirmed) return;
    }
    setState(() {
      _isLoggingOut = true;
    });
    await widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.user.email?.trim();
    return AnimatedBuilder(
      animation: AppConnectivityStore.instance,
      builder: (context, _) {
        final isOffline = AppConnectivityStore.instance.isOffline;
        return AuthScreenShell(
          title: 'Verify Your Email',
          subtitle: email == null || email.isEmpty
              ? 'Check your inbox to verify your account.'
              : 'A verification link was sent to $email.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isOffline) ...[
                const OfflineNotice(
                  message:
                      'Email verification needs an internet connection. You can log out, but you cannot continue until verification is confirmed online.',
                ),
                const SizedBox(height: 16),
              ],
              const Icon(Icons.mark_email_unread_outlined, size: 44),
              const SizedBox(height: 14),
              const Text(
                'After you click the verification link, FocusBloom will continue automatically.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              if (_message != null)
                AuthMessageText(
                  message: _message!,
                  isSuccess: _messageIsSuccess,
                ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed:
                    _isResending ||
                        _hasVerified ||
                        _resendCooldownSeconds > 0 ||
                        isOffline
                    ? null
                    : _resendVerificationEmail,
                icon: _isResending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_outlined),
                label: Text(
                  _resendCooldownSeconds > 0
                      ? 'Resend available in ${_resendCooldownSeconds}s'
                      : 'Resend verification email',
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _isLoggingOut ? null : _logout,
                icon: const Icon(Icons.logout),
                label: const Text('Log out'),
              ),
            ],
          ),
        );
      },
    );
  }
}
