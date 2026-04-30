import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../features/auth/presentation/login_screen.dart';
import '../features/home/presentation/home_screen.dart';

class FocusBloomApp extends StatelessWidget {
  const FocusBloomApp({
    super.key,
    this.authStateChanges,
    this.signedInHome,
    this.currentUserGetter,
    this.sessionValidator,
    this.signOutAction,
  });

  final Stream<User?>? authStateChanges;
  final Widget? signedInHome;
  final User? Function()? currentUserGetter;
  final Future<bool> Function()? sessionValidator;
  final Future<void> Function()? signOutAction;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FocusBloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: AuthSessionGate(
        authStateChanges:
            authStateChanges ?? FirebaseAuth.instance.authStateChanges(),
        signedInHome: signedInHome ?? const HomeScreen(),
        currentUserGetter: currentUserGetter ?? (() => FirebaseAuth.instance.currentUser),
        sessionValidator: sessionValidator,
        signOutAction: signOutAction ?? (() => FirebaseAuth.instance.signOut()),
      ),
    );
  }
}

class AuthSessionGate extends StatefulWidget {
  const AuthSessionGate({
    super.key,
    required this.authStateChanges,
    required this.signedInHome,
    required this.currentUserGetter,
    this.sessionValidator,
    required this.signOutAction,
  });

  final Stream<User?> authStateChanges;
  final Widget signedInHome;
  final User? Function() currentUserGetter;
  final Future<bool> Function()? sessionValidator;
  final Future<void> Function() signOutAction;

  @override
  State<AuthSessionGate> createState() => _AuthSessionGateState();
}

class _AuthSessionGateState extends State<AuthSessionGate> {
  bool _isCheckingSession = true;

  @override
  void initState() {
    super.initState();
    _runStartupSessionCheck();
  }

  Future<void> _runStartupSessionCheck() async {
    final currentUser = widget.currentUserGetter();
    if (currentUser != null) {
      final isValid =
          await (widget.sessionValidator?.call() ?? _validateCurrentSession(currentUser));
      if (!isValid) {
        await widget.signOutAction();
      }
    }

    if (!mounted) return;
    setState(() {
      _isCheckingSession = false;
    });
  }

  Future<bool> _validateCurrentSession(User user) async {
    try {
      await user.reload();
      return widget.currentUserGetter() != null;
    } on FirebaseAuthException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingSession) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return StreamBuilder<User?>(
      stream: widget.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.data != null) {
          return widget.signedInHome;
        }

        return const LoginScreen();
      },
    );
  }
}
