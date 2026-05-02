import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../features/calendar/presentation/calendar_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/settings/presentation/user_settings_screen.dart';
import '../features/shop/presentation/shop_screen.dart';
import '../features/timer/presentation/timer_screen.dart';
import '../shared/data/user_gold_service.dart';
import '../shared/models/timer_launch_request.dart';
import '../shared/navigation/app_route_observer.dart';
import '../shared/navigation/app_routes.dart';
import '../shared/state/app_gold_store.dart';

class FocusBloomApp extends StatelessWidget {
  const FocusBloomApp({
    super.key,
    this.authStateChanges,
    this.signedInHome,
    this.currentUserGetter,
    this.sessionValidator,
    this.signOutAction,
    this.loadGoldForUser,
    this.clearGoldLocal,
    this.stopGoldSync,
  });

  final Stream<User?>? authStateChanges;
  final Widget? signedInHome;
  final User? Function()? currentUserGetter;
  final Future<bool> Function()? sessionValidator;
  final Future<void> Function()? signOutAction;
  final Future<void> Function(String? uid)? loadGoldForUser;
  final void Function()? clearGoldLocal;
  final void Function()? stopGoldSync;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FocusBloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      routes: {
        AppRoutes.home: (_) => const HomeScreen(),
        AppRoutes.calendar: (_) => const CalendarScreen(),
        AppRoutes.shop: (_) => const ShopScreen(),
        AppRoutes.history: (_) => const HistoryScreen(),
        AppRoutes.settings: (_) => const UserSettingsScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.timer) {
          final launchRequest = settings.arguments is TimerLaunchRequest
              ? settings.arguments as TimerLaunchRequest
              : null;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => TimerScreen(launchRequest: launchRequest),
          );
        }
        return null;
      },
      navigatorObservers: [appRouteObserver],
      home: AuthSessionGate(
        authStateChanges:
            authStateChanges ?? FirebaseAuth.instance.authStateChanges(),
        signedInHome: signedInHome ?? const HomeScreen(),
        currentUserGetter:
            currentUserGetter ?? (() => FirebaseAuth.instance.currentUser),
        sessionValidator: sessionValidator,
        signOutAction: signOutAction ?? (() => FirebaseAuth.instance.signOut()),
        loadGoldForUser:
            loadGoldForUser ?? UserGoldService.instance.ensureAndLoadForUser,
        clearGoldLocal: clearGoldLocal ?? AppGoldStore.instance.reset,
        stopGoldSync: stopGoldSync ?? UserGoldService.instance.stopGoldSync,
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
    required this.loadGoldForUser,
    required this.clearGoldLocal,
    required this.stopGoldSync,
  });

  final Stream<User?> authStateChanges;
  final Widget signedInHome;
  final User? Function() currentUserGetter;
  final Future<bool> Function()? sessionValidator;
  final Future<void> Function() signOutAction;
  final Future<void> Function(String? uid) loadGoldForUser;
  final void Function() clearGoldLocal;
  final void Function() stopGoldSync;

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
          await (widget.sessionValidator?.call() ??
              _validateCurrentSession(currentUser));
      if (!isValid) {
        await widget.signOutAction();
        widget.stopGoldSync();
        widget.clearGoldLocal();
      } else {
        await widget.loadGoldForUser(currentUser.uid);
      }
    } else {
      widget.stopGoldSync();
      widget.clearGoldLocal();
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
