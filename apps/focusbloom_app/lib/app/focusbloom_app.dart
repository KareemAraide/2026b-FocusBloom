import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../features/auth/presentation/email_verification_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/sign_up_screen.dart';
import '../features/ai_planner/presentation/ai_planner_chat_screen.dart';
import '../features/calendar/presentation/calendar_screen.dart';
import '../features/friends/data/friend_profile_service.dart';
import '../features/friends/presentation/friends_screen.dart';
import '../features/friends/presentation/friend_detail_screen.dart';
import '../features/friends/models/friend_models.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/settings/presentation/user_settings_screen.dart';
import '../features/shop/presentation/shop_screen.dart';
import '../features/shared_sessions/models/shared_session_lobby_request.dart';
import '../features/shared_sessions/presentation/shared_session_lobby_screen.dart';
import '../features/timer/presentation/timer_screen.dart';
import '../shared/avatar/avatar_asset_preloader.dart';
import '../shared/data/focus_timer_session_store.dart';
import '../shared/data/task_notification_service.dart';
import '../shared/data/user_gold_service.dart';
import '../shared/data/user_settings_service.dart';
import '../shared/models/app_settings.dart';
import '../shared/models/timer_launch_request.dart';
import '../shared/navigation/app_route_observer.dart';
import '../shared/navigation/app_routes.dart';
import '../shared/navigation/main_navigation_shell.dart';
import '../shared/platform/focus_mode_platform_service.dart';
import '../shared/state/app_connectivity_store.dart';
import '../shared/state/app_gold_store.dart';
import '../shared/state/app_settings_store.dart';
import '../shared/state/focus_mode_store.dart';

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
    this.startProfileSync,
    this.stopProfileSync,
    this.syncCurrentUserProfile,
    this.startTaskNotificationsForUser,
    this.stopTaskNotifications,
    this.applyFocusDefaults,
    this.preloadSelectedAvatarSkinPackage,
    this.shouldResumeStrictTimerSession,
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
  final void Function()? startProfileSync;
  final void Function()? stopProfileSync;
  final Future<void> Function()? syncCurrentUserProfile;
  final Future<void> Function(String? uid)? startTaskNotificationsForUser;
  final Future<void> Function()? stopTaskNotifications;
  final Future<void> Function()? applyFocusDefaults;
  final Future<void> Function(BuildContext context)?
  preloadSelectedAvatarSkinPackage;
  final Future<bool> Function()? shouldResumeStrictTimerSession;

  Route<dynamic>? _generateRoute(RouteSettings routeSettings) {
    WidgetBuilder? builder;
    switch (routeSettings.name) {
      case AppRoutes.home:
        builder = (_) => const HomeScreen();
      case AppRoutes.calendar:
        builder = (_) => const CalendarScreen();
      case AppRoutes.shop:
        builder = (_) => const ShopScreen();
      case AppRoutes.history:
        builder = (_) => const HistoryScreen();
      case AppRoutes.friends:
        builder = (_) => const FriendsScreen();
      case AppRoutes.friendDetail:
        final friend = routeSettings.arguments is FriendListItem
            ? routeSettings.arguments as FriendListItem
            : null;
        if (friend == null) return null;
        builder = (_) => FriendDetailScreen(friend: friend);
      case AppRoutes.notifications:
        builder = (_) => const NotificationsScreen();
      case AppRoutes.sharedSessionLobby:
        final request = routeSettings.arguments is SharedSessionLobbyRequest
            ? routeSettings.arguments as SharedSessionLobbyRequest
            : null;
        if (request == null) return null;
        builder = (_) => SharedSessionLobbyScreen(request: request);
      case AppRoutes.profile:
        builder = (_) => const ProfileScreen();
      case AppRoutes.settings:
        builder = (_) => const UserSettingsScreen();
      case AppRoutes.signUp:
        builder = (_) => const SignUpScreen();
      case AppRoutes.aiPlanner:
        builder = (_) => const AiPlannerChatScreen();
      case AppRoutes.timer:
        final launchRequest = routeSettings.arguments is TimerLaunchRequest
            ? routeSettings.arguments as TimerLaunchRequest
            : null;
        builder = (_) => TimerScreen(launchRequest: launchRequest);
      default:
        return null;
    }

    return MaterialPageRoute<void>(settings: routeSettings, builder: builder);
  }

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
          onGenerateRoute: _generateRoute,
          navigatorObservers: [appRouteObserver],
          home: AuthSessionGate(
            authStateChanges:
                authStateChanges ?? FirebaseAuth.instance.authStateChanges(),
            signedInHome: signedInHome ?? const MainNavigationShell(),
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
            startProfileSync:
                startProfileSync ??
                FriendProfileService.instance.startCurrentUserProfileSync,
            stopProfileSync:
                stopProfileSync ??
                FriendProfileService.instance.stopCurrentUserProfileSync,
            syncCurrentUserProfile:
                syncCurrentUserProfile ??
                FriendProfileService.instance.syncCurrentUserProfile,
            startTaskNotificationsForUser:
                startTaskNotificationsForUser ??
                TaskNotificationService.instance.ensureAndStartForUser,
            stopTaskNotifications:
                stopTaskNotifications ?? TaskNotificationService.instance.stop,
            applyFocusDefaults:
                applyFocusDefaults ??
                FocusModeStore.instance.applyDefaultsFromUserSettings,
            preloadSelectedAvatarSkinPackage:
                preloadSelectedAvatarSkinPackage ??
                AvatarAssetPreloader.instance.preloadSelectedSkinPackage,
            shouldResumeStrictTimerSession: shouldResumeStrictTimerSession,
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
    required this.startProfileSync,
    required this.stopProfileSync,
    required this.syncCurrentUserProfile,
    required this.startTaskNotificationsForUser,
    required this.stopTaskNotifications,
    required this.applyFocusDefaults,
    required this.preloadSelectedAvatarSkinPackage,
    this.shouldResumeStrictTimerSession,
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
  final void Function() startProfileSync;
  final void Function() stopProfileSync;
  final Future<void> Function() syncCurrentUserProfile;
  final Future<void> Function(String? uid) startTaskNotificationsForUser;
  final Future<void> Function() stopTaskNotifications;
  final Future<void> Function() applyFocusDefaults;
  final Future<void> Function(BuildContext context)
  preloadSelectedAvatarSkinPackage;
  final Future<bool> Function()? shouldResumeStrictTimerSession;

  @override
  State<AuthSessionGate> createState() => _AuthSessionGateState();
}

class _AuthSessionGateState extends State<AuthSessionGate> {
  bool _isCheckingSession = true;
  String? _preparedUid;
  Future<void>? _prepareSignedInFuture;
  String? _landingDecisionUid;
  Future<bool>? _landingDecisionFuture;
  bool _clearedForSignedOut = false;
  int _verificationRefreshKey = 0;
  bool _wasOnline = AppConnectivityStore.instance.isOnline;

  @override
  void initState() {
    super.initState();
    AppConnectivityStore.instance.addListener(_onConnectivityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _runStartupSessionCheck();
    });
  }

  @override
  void dispose() {
    AppConnectivityStore.instance.removeListener(_onConnectivityChanged);
    super.dispose();
  }

  void _onConnectivityChanged() {
    final isOnline = AppConnectivityStore.instance.isOnline;
    final reconnected = !_wasOnline && isOnline;
    _wasOnline = isOnline;
    if (!reconnected) return;
    final user = widget.currentUserGetter();
    if (user == null || !user.emailVerified) return;
    unawaited(_prepareSignedInUser(user.uid));
  }

  Future<void> _runStartupSessionCheck() async {
    final currentUser = widget.currentUserGetter();
    if (currentUser != null) {
      final isValid =
          await (widget.sessionValidator?.call() ??
              _validateCurrentSession(currentUser));
      if (!isValid) {
        await _clearAndSignOut();
      } else {
        final refreshedUser = widget.currentUserGetter();
        if (refreshedUser?.emailVerified == true) {
          await _prepareSignedInUser(refreshedUser!.uid);
        } else {
          _clearLocalSignedInState();
        }
      }
    } else {
      _clearLocalSignedInState();
      await widget.stopTaskNotifications();
    }

    if (!mounted) return;
    setState(() {
      _isCheckingSession = false;
    });
  }

  Future<bool> _validateCurrentSession(User user) async {
    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      return true;
    }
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
    widget.startProfileSync();
    unawaited(widget.syncCurrentUserProfile());
    if (!mounted) return;
    await widget.preloadSelectedAvatarSkinPackage(context);
    await widget.applyFocusDefaults();
    await widget.startTaskNotificationsForUser(uid);
  }

  void _clearLocalSignedInState() {
    widget.stopProfileSync();
    widget.stopGoldSync();
    widget.stopSettingsSync();
    widget.clearGoldLocal();
    widget.clearSettingsLocal();
  }

  Future<void> _clearAndSignOut() async {
    await widget.signOutAction();
    _clearLocalSignedInState();
    await widget.stopTaskNotifications();
  }

  Future<void> _handleVerificationLogout() async {
    await _clearAndSignOut();
  }

  Future<void> _handleEmailVerified() async {
    _preparedUid = null;
    _prepareSignedInFuture = null;
    _landingDecisionUid = null;
    _landingDecisionFuture = null;
    if (!mounted) return;
    setState(() {
      _verificationRefreshKey++;
    });
  }

  Future<bool> _shouldResumeStrictTimerSession() async {
    final override = widget.shouldResumeStrictTimerSession;
    if (override != null) {
      return override();
    }

    final snapshot = await FocusTimerSessionStore.instance.load();
    if (snapshot != null && snapshot.strictMode) {
      if (snapshot.remainingSeconds <= 0) {
        await FocusTimerSessionStore.instance.clear();
      } else {
        return true;
      }
    }

    // Fallback: read native guard state before entering the app UI.
    // If strict guard is still active, reconstruct a minimal snapshot
    // so Timer page can restore the running session.
    try {
      final guardState = await FocusModePlatformService.instance
          .getSessionGuardState();
      if (guardState == null || !guardState.active || !guardState.strictMode) {
        return false;
      }
      final endAt = guardState.sessionEndEpochMs;
      if (endAt == null || endAt <= DateTime.now().millisecondsSinceEpoch) {
        return false;
      }
      final totalSeconds =
          ((endAt - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      final fallback = FocusTimerSessionSnapshot(
        endAtEpochMs: endAt,
        totalSeconds: totalSeconds,
        linkedTaskId: null,
        linkedTaskTitle: null,
        focusModeEnabled: true,
        strictMode: true,
      );
      await FocusTimerSessionStore.instance.save(fallback);
      return true;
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

        final streamUser = snapshot.data;
        final currentUser = widget.currentUserGetter();
        final user =
            currentUser != null &&
                (streamUser == null || currentUser.uid == streamUser.uid)
            ? currentUser
            : streamUser;
        if (user != null) {
          _clearedForSignedOut = false;
          if (!user.emailVerified) {
            _preparedUid = null;
            _prepareSignedInFuture = null;
            _landingDecisionUid = null;
            _landingDecisionFuture = null;
            return EmailVerificationScreen(
              key: ValueKey<String>(
                'verify-${user.uid}-$_verificationRefreshKey',
              ),
              user: user,
              onVerified: _handleEmailVerified,
              onLogout: _handleVerificationLogout,
            );
          }

          if (_preparedUid != user.uid || _prepareSignedInFuture == null) {
            _preparedUid = user.uid;
            _prepareSignedInFuture = _prepareSignedInUser(user.uid);
            _landingDecisionUid = null;
            _landingDecisionFuture = null;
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
                  body: Center(child: Text('Could not prepare user session.')),
                );
              }
              if (_landingDecisionUid != user.uid ||
                  _landingDecisionFuture == null) {
                _landingDecisionUid = user.uid;
                _landingDecisionFuture = _shouldResumeStrictTimerSession();
              }
              return FutureBuilder<bool>(
                future: _landingDecisionFuture,
                builder: (context, landingSnapshot) {
                  if (landingSnapshot.connectionState != ConnectionState.done) {
                    return const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (landingSnapshot.data == true) {
                    return const TimerScreen();
                  }
                  return widget.signedInHome;
                },
              );
            },
          );
        }

        _preparedUid = null;
        _prepareSignedInFuture = null;
        _landingDecisionUid = null;
        _landingDecisionFuture = null;
        if (!_clearedForSignedOut) {
          _clearedForSignedOut = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            widget.stopGoldSync();
            widget.stopSettingsSync();
            unawaited(widget.stopTaskNotifications());
            widget.clearGoldLocal();
            widget.clearSettingsLocal();
          });
        }

        return const LoginScreen();
      },
    );
  }
}
