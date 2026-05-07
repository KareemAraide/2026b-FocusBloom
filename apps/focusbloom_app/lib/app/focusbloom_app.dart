import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../features/auth/presentation/login_screen.dart';
import '../features/calendar/presentation/calendar_screen.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/settings/presentation/user_settings_screen.dart';
import '../features/shop/presentation/shop_screen.dart';
import '../features/timer/presentation/timer_screen.dart';
import '../shared/data/user_gold_service.dart';
import '../shared/data/user_settings_service.dart';
import '../shared/models/app_settings.dart';
import '../shared/models/timer_launch_request.dart';
import '../shared/navigation/app_route_observer.dart';
import '../shared/navigation/app_routes.dart';
import '../shared/state/app_gold_store.dart';
import '../shared/state/app_settings_store.dart';

class FocusBloomApp extends StatelessWidget {
  const FocusBloomApp({
    super.key,
    this.authStateChanges,
    this.signedInHome,
    this.currentUserGetter,
    this.sessionValidator,
    this.signOutAction,
    this.loadGoldForUser,
    this.loadSettingsForUser,
    this.clearGoldLocal,
    this.clearSettingsLocal,
    this.stopGoldSync,
    this.stopSettingsSync,
  });

  final Stream<User?>? authStateChanges;
  final Widget? signedInHome;
  final User? Function()? currentUserGetter;
  final Future<bool> Function()? sessionValidator;
  final Future<void> Function()? signOutAction;
  final Future<void> Function(String? uid)? loadGoldForUser;
  final Future<void> Function(String? uid)? loadSettingsForUser;
  final void Function()? clearGoldLocal;
  final void Function()? clearSettingsLocal;
  final void Function()? stopGoldSync;
  final void Function()? stopSettingsSync;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettingsStore.instance,
      builder: (context, child) {
        final settings = AppSettingsStore.instance.settings;
        final seed = settings.resolvedSeedColor;
        return MaterialApp(
          title: 'FocusBloom',
          debugShowCheckedModeBanner: false,
          themeMode: settings.theme.toThemeMode,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: seed),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: seed,
              brightness: Brightness.dark,
            ),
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
            signOutAction:
                signOutAction ?? (() => FirebaseAuth.instance.signOut()),
            loadGoldForUser:
                loadGoldForUser ??
                UserGoldService.instance.ensureAndLoadForUser,
            loadSettingsForUser:
                loadSettingsForUser ??
                UserSettingsService.instance.ensureAndLoadForUser,
            clearGoldLocal: clearGoldLocal ?? AppGoldStore.instance.reset,
            clearSettingsLocal:
                clearSettingsLocal ?? AppSettingsStore.instance.reset,
            stopGoldSync: stopGoldSync ?? UserGoldService.instance.stopGoldSync,
            stopSettingsSync:
                stopSettingsSync ?? UserSettingsService.instance.stopSync,
          ),
        );
      },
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
    required this.loadSettingsForUser,
    required this.clearGoldLocal,
    required this.clearSettingsLocal,
    required this.stopGoldSync,
    required this.stopSettingsSync,
  });

  final Stream<User?> authStateChanges;
  final Widget signedInHome;
  final User? Function() currentUserGetter;
  final Future<bool> Function()? sessionValidator;
  final Future<void> Function() signOutAction;
  final Future<void> Function(String? uid) loadGoldForUser;
  final Future<void> Function(String? uid) loadSettingsForUser;
  final void Function() clearGoldLocal;
  final void Function() clearSettingsLocal;
  final void Function() stopGoldSync;
  final void Function() stopSettingsSync;

  @override
  State<AuthSessionGate> createState() => _AuthSessionGateState();
}

class _AuthSessionGateState extends State<AuthSessionGate> {
  bool _isCheckingSession = true;
  String? _preparedUid;
  Future<void>? _prepareSignedInFuture;
  bool _clearedForSignedOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _runStartupSessionCheck();
    });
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
        widget.stopSettingsSync();
        widget.clearGoldLocal();
        widget.clearSettingsLocal();
      } else {
        await widget.loadGoldForUser(currentUser.uid);
        await widget.loadSettingsForUser(currentUser.uid);
      }
    } else {
      widget.stopGoldSync();
      widget.stopSettingsSync();
      widget.clearGoldLocal();
      widget.clearSettingsLocal();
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

  Future<void> _prepareSignedInUser(String uid) async {
    await widget.loadGoldForUser(uid);
    await widget.loadSettingsForUser(uid);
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

        final user = snapshot.data;
        if (user != null) {
          _clearedForSignedOut = false;
          if (_preparedUid != user.uid || _prepareSignedInFuture == null) {
            _preparedUid = user.uid;
            _prepareSignedInFuture = _prepareSignedInUser(user.uid);
          }

          return FutureBuilder<void>(
            future: _prepareSignedInFuture,
            builder: (context, prepareSnapshot) {
              if (prepareSnapshot.connectionState != ConnectionState.done) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              if (prepareSnapshot.hasError) {
                return const Scaffold(
                  body: Center(
                    child: Text('Could not prepare user session.'),
                  ),
                );
              }
              return widget.signedInHome;
            },
          );
        }

        _preparedUid = null;
        _prepareSignedInFuture = null;
        if (!_clearedForSignedOut) {
          _clearedForSignedOut = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            widget.stopGoldSync();
            widget.stopSettingsSync();
            widget.clearGoldLocal();
            widget.clearSettingsLocal();
          });
        }

        return const LoginScreen();
      },
    );
  }
}
