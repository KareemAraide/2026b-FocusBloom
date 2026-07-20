import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/data/focus_timer_session_store.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_task_control.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/rewards/life_momentum_calculator.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../friends/data/friend_profile_service.dart';
import '../../shared_sessions/data/shared_session_activity_service.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/data/shared_session_timer_service.dart';
import '../../shared_sessions/models/shared_session_invite.dart';
import '../../shared_sessions/models/shared_session_timer.dart';
import 'timer_completion_screen.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key, this.launchRequest});

  final TimerLaunchRequest? launchRequest;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen>
    with WidgetsBindingObserver, RouteAware {
  static const double _numpadPanelHeight = 288;
  static const int _maxHours = 99;
  static const int _maxMinutes = 59;
  static const int _maxSeconds = 59;

  Timer? _timer;
  bool _hasStarted = false;
  bool _isRunning = false;
  int _enteredHours = 0;
  int _enteredMinutes = 0;
  int _enteredSeconds = 0;
  Duration _initialDuration = Duration.zero;
  Duration _remainingDuration = Duration.zero;
  String? _linkedTaskId;
  String? _linkedTaskTitle;
  String? _sharedSessionId;
  bool _sharedTimer = false;
  bool _handlingSharedTerminal = false;
  DateTime? _sharedLocalRunStartedAt;
  double _sharedElapsedBeforeCurrentRun = 0;
  StreamSubscription<SharedSessionTimerSnapshot?>? _sharedSessionSubscription;
  Timer? _sharedPresenceTimer;
  bool _handledDetached = false;
  bool _sharedRouteCovered = false;
  bool _sharedAppBackgrounded = false;
  PageRoute<dynamic>? _subscribedRoute;
  late final FixedExtentScrollController _hoursController;
  late final FixedExtentScrollController _minutesController;
  late final FixedExtentScrollController _secondsController;
  final LifeMomentumCalculator _lifeMomentumCalculator =
      const LifeMomentumCalculator();

  static const double _manualCompletionFraction = 0.8;

  bool get _hasLinkedTask => _linkedTaskId != null && _linkedTaskId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hoursController = FixedExtentScrollController(initialItem: _enteredHours);
    _minutesController = FixedExtentScrollController(
      initialItem: _enteredMinutes,
    );
    _secondsController = FixedExtentScrollController(
      initialItem: _enteredSeconds,
    );
    if (widget.launchRequest == null) {
      unawaited(FocusModeStore.instance.applyDefaultsFromUserSettings());
    }
    _applyLaunchRequest(widget.launchRequest);
    if (widget.launchRequest == null) {
      final seconds =
          AppSettingsStore.instance.settings.defaultStandaloneTimerSeconds;
      _setEnteredFromDuration(
        seconds <= 0 ? Duration.zero : Duration(seconds: seconds),
      );
    }
    _syncWheelControllersDeferred();
    _tryRestoreStrictSession();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _sharedSessionSubscription?.cancel();
    _sharedPresenceTimer?.cancel();
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    super.dispose();
  }

  @override
  void didPushNext() {
    _markSharedTimerAwayForCoveredRoute();
  }

  @override
  void didPopNext() {
    _rejoinSharedTimerAfterCoveredRoute();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_hasStarted) return;
    if (state == AppLifecycleState.detached && !_handledDetached) {
      _handledDetached = true;
      unawaited(_handleOverviewClose());
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _markSharedTimerAwayForAppBackground();
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _handledDetached = false;
      _rejoinSharedTimerAfterAppBackground();
    }
  }

  Future<void> _tryRestoreStrictSession() async {
    if (widget.launchRequest != null) return;
    final snapshot = await FocusTimerSessionStore.instance.load();
    if (!mounted || snapshot == null) return;

    final remainingSeconds = snapshot.remainingSeconds;
    if (remainingSeconds <= 0) {
      setState(() {
        _linkedTaskId = snapshot.linkedTaskId;
        _linkedTaskTitle = snapshot.linkedTaskTitle;
      });
      await _announceSharedActivity(SharedSessionActivityEvent.finished);
      await FocusTimerSessionStore.instance.clear();
      _showMessage(
        'Previous strict focus session expired while app was closed.',
      );
      return;
    }

    setState(() {
      _linkedTaskId = snapshot.linkedTaskId;
      _linkedTaskTitle = snapshot.linkedTaskTitle;
    });
    _showMessage('Strict focus session is still running.');
    await _resumeRestoredSession(
      totalSeconds: snapshot.totalSeconds,
      remainingSeconds: remainingSeconds,
      focusModeEnabled: snapshot.focusModeEnabled,
      strictMode: snapshot.strictMode,
    );
  }

  Future<void> _resumeRestoredSession({
    required int totalSeconds,
    required int remainingSeconds,
    required bool focusModeEnabled,
    required bool strictMode,
  }) async {
    final store = FocusModeStore.instance;
    store.setEnabled(focusModeEnabled);
    store.setStrictMode(strictMode);
    setState(() {
      _hasStarted = true;
      _isRunning = true;
      _initialDuration = Duration(seconds: totalSeconds);
      _remainingDuration = Duration(seconds: remainingSeconds);
    });
    AvatarStateStore.instance.setFocused();
    _startTicker();
    unawaited(_announceSharedActivity(SharedSessionActivityEvent.started));
    final endAtEpochMs = DateTime.now()
        .add(Duration(seconds: remainingSeconds))
        .millisecondsSinceEpoch;
    unawaited(_startFocusSideEffects(store, endAtEpochMs));
  }

  Future<void> _handleOverviewClose() async {
    if (_sharedTimer && _sharedSessionId != null) {
      _updateSharedElapsedTracking(false);
      await SharedSessionTimerService.instance.leaveTimer(_sharedSessionId!);
      await FocusModeStore.instance.endFocusSession();
      await FocusTimerSessionStore.instance.clear();
      return;
    }
    final store = FocusModeStore.instance;
    if (!store.strictMode) {
      _timer?.cancel();
      await _announceSharedActivity(SharedSessionActivityEvent.left);
      await store.endFocusSession();
      await FocusTimerSessionStore.instance.clear();
      if (mounted) {
        _switchToStandaloneTimer();
      }
      return;
    }

    final remainingMillis = _remainingDuration.inMilliseconds;
    if (remainingMillis <= 0) {
      await FocusTimerSessionStore.instance.clear();
      return;
    }
    final snapshot = FocusTimerSessionSnapshot(
      endAtEpochMs: DateTime.now().millisecondsSinceEpoch + remainingMillis,
      totalSeconds: _initialDuration.inSeconds,
      linkedTaskId: _linkedTaskId,
      linkedTaskTitle: _linkedTaskTitle,
      focusModeEnabled: store.enabled,
      strictMode: store.strictMode,
    );
    await FocusTimerSessionStore.instance.save(snapshot);
  }

  Future<void> _persistStrictSessionSnapshotFromRemaining() async {
    final store = FocusModeStore.instance;
    if (!store.strictMode) return;
    if (!_hasStarted) return;
    final remainingMillis = _remainingDuration.inMilliseconds;
    if (remainingMillis <= 0) return;
    final snapshot = FocusTimerSessionSnapshot(
      endAtEpochMs: DateTime.now().millisecondsSinceEpoch + remainingMillis,
      totalSeconds: _initialDuration.inSeconds,
      linkedTaskId: _linkedTaskId,
      linkedTaskTitle: _linkedTaskTitle,
      focusModeEnabled: store.enabled,
      strictMode: store.strictMode,
    );
    await FocusTimerSessionStore.instance.save(snapshot);
  }

  void _applyLaunchRequest(TimerLaunchRequest? request) {
    if (request == null) return;

    final normalizedSeconds = request.totalSeconds < 0
        ? 0
        : request.totalSeconds;
    _linkedTaskId = request.taskId;
    _linkedTaskTitle = request.taskTitle;
    _sharedSessionId = request.sharedSessionId;
    _sharedTimer = request.sharedTimer && request.sharedSessionId != null;
    _setEnteredFromDuration(Duration(seconds: normalizedSeconds));
    _applyFocusModeLaunchSnapshot(request);

    if (_sharedTimer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _attachSharedTimer();
      });
      return;
    }

    if (!request.startImmediately) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startOrResumeTimer();
    });
  }

  void _applyFocusModeLaunchSnapshot(TimerLaunchRequest request) {
    final store = FocusModeStore.instance;
    store.setEnabled(request.focusModeEnabled);
    store.setStrictMode(request.focusModeStrictMode);
    store.setUseDoNotDisturb(request.focusModeUseDoNotDisturb);
    store.setTargetRingerMode(
      FocusRingerModeX.fromPlatformValue(request.focusModeTargetRingerMode),
    );
    store.setBlockedApps(request.focusModeBlockedApps);
  }

  Duration get _enteredDuration => Duration(
    hours: _enteredHours,
    minutes: _enteredMinutes,
    seconds: _enteredSeconds,
  );

  double get _progress {
    if (_initialDuration.inMilliseconds <= 0) {
      return 0;
    }
    final done =
        _initialDuration.inMilliseconds - _remainingDuration.inMilliseconds;
    return (done / _initialDuration.inMilliseconds).clamp(0.0, 1.0);
  }

  void _attachSharedTimer() {
    final sessionId = _sharedSessionId;
    if (!_sharedTimer || sessionId == null || sessionId.isEmpty) return;
    _sharedSessionSubscription?.cancel();
    _startSharedPresenceHeartbeat(sessionId);
    unawaited(SharedSessionTimerService.instance.markJoinedTimer(sessionId));
    _sharedSessionSubscription = SharedSessionTimerService.instance
        .watchSession(sessionId)
        .listen(
          _applySharedSessionSnapshot,
          onError: (_) {
            if (mounted) _showMessage('Could not sync shared timer.');
          },
        );
  }

  void _startSharedPresenceHeartbeat(String sessionId) {
    _sharedPresenceTimer?.cancel();
    unawaited(SharedSessionTimerService.instance.touchPresence(sessionId));
    _sharedPresenceTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(SharedSessionTimerService.instance.touchPresence(sessionId));
    });
  }

  void _applySharedSessionSnapshot(SharedSessionTimerSnapshot? session) {
    if (!mounted || session == null || !_sharedTimer) return;
    final now = DateTime.now();
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty &&
        !session.isOwner(uid) &&
        session.memberFor(uid) == null) {
      unawaited(_handleRemovedFromSharedSession());
      return;
    }
    final remainingSeconds = session.remainingSecondsAt(now);
    if (session.status == SharedSessionTimerStatus.running &&
        remainingSeconds <= 0) {
      final sessionId = _sharedSessionId;
      if (sessionId != null) {
        unawaited(
          SharedSessionTimerService.instance.completeNaturally(sessionId),
        );
      }
      return;
    }

    if (session.status == SharedSessionTimerStatus.completed ||
        session.status == SharedSessionTimerStatus.stopped) {
      unawaited(_handleSharedSessionTerminal(session));
      return;
    }

    if (session.status == SharedSessionTimerStatus.canceled) {
      unawaited(_sharedSessionSubscription?.cancel());
      _sharedSessionSubscription = null;
      _sharedPresenceTimer?.cancel();
      _sharedPresenceTimer = null;
      _timer?.cancel();
      setState(() {
        _hasStarted = false;
        _isRunning = false;
      });
      AvatarStateStore.instance.setIdle();
      _showMessage('Shared session was canceled.');
      Navigator.of(context).maybePop();
      return;
    }

    final running = session.status == SharedSessionTimerStatus.running;
    if (_sharedRouteCovered) {
      _updateSharedElapsedTracking(false);
      _timer?.cancel();
      setState(() {
        _hasStarted = true;
        _isRunning = false;
        _initialDuration = Duration(seconds: session.totalSeconds);
        _remainingDuration = Duration(seconds: remainingSeconds);
        _linkedTaskTitle = session.title;
      });
      AvatarStateStore.instance.setIdle();
      return;
    }
    final wasRunning = _isRunning;
    _updateSharedElapsedTracking(running);
    setState(() {
      _hasStarted = true;
      _isRunning = running;
      _initialDuration = Duration(seconds: session.totalSeconds);
      _remainingDuration = Duration(seconds: remainingSeconds);
      _linkedTaskTitle = session.title;
    });
    if (running) {
      AvatarStateStore.instance.setFocused();
      _startTicker();
      final sessionEndEpochMs = now
          .add(Duration(seconds: remainingSeconds))
          .millisecondsSinceEpoch;
      if (!wasRunning) {
        unawaited(
          _startFocusSideEffects(FocusModeStore.instance, sessionEndEpochMs),
        );
      }
    } else {
      _timer?.cancel();
      AvatarStateStore.instance.setIdle();
      if (wasRunning) {
        unawaited(_clearFocusSessionSideEffects());
      }
    }
  }

  void _markSharedTimerAwayForCoveredRoute() {
    if (_sharedRouteCovered) return;
    _sharedRouteCovered = true;
    _markSharedTimerAway();
  }

  void _markSharedTimerAwayForAppBackground() {
    if (_sharedAppBackgrounded) return;
    _sharedAppBackgrounded = true;
    _markSharedTimerAway();
  }

  void _markSharedTimerAway() {
    final sessionId = _sharedSessionId;
    if (!_sharedTimer || sessionId == null || sessionId.isEmpty) return;
    _updateSharedElapsedTracking(false);
    _sharedPresenceTimer?.cancel();
    _sharedPresenceTimer = null;
    _timer?.cancel();
    if (mounted) {
      setState(() {
        _isRunning = false;
      });
    }
    AvatarStateStore.instance.setIdle();
    unawaited(_clearFocusSessionSideEffects());
    unawaited(SharedSessionTimerService.instance.leaveTimer(sessionId));
  }

  void _rejoinSharedTimerAfterCoveredRoute() {
    if (!_sharedRouteCovered) return;
    _sharedRouteCovered = false;
    if (_sharedAppBackgrounded) return;
    _rejoinSharedTimer();
  }

  void _rejoinSharedTimerAfterAppBackground() {
    if (!_sharedAppBackgrounded) return;
    _sharedAppBackgrounded = false;
    if (_sharedRouteCovered) return;
    _rejoinSharedTimer();
  }

  void _rejoinSharedTimer() {
    final sessionId = _sharedSessionId;
    if (!_sharedTimer || sessionId == null || sessionId.isEmpty) return;
    _startSharedPresenceHeartbeat(sessionId);
    unawaited(SharedSessionTimerService.instance.markJoinedTimer(sessionId));
  }

  Future<void> _handleRemovedFromSharedSession() async {
    await _sharedSessionSubscription?.cancel();
    _sharedSessionSubscription = null;
    _sharedPresenceTimer?.cancel();
    _sharedPresenceTimer = null;
    _sharedTimer = false;
    _sharedSessionId = null;
    _timer?.cancel();
    await _clearFocusSessionSideEffects();
    if (!mounted) return;
    _switchToStandaloneTimer();
    _showMessage('You were removed from this shared timer.');
  }

  void _updateSharedElapsedTracking(bool running) {
    final now = DateTime.now();
    if (running) {
      _sharedLocalRunStartedAt ??= now;
      return;
    }
    final startedAt = _sharedLocalRunStartedAt;
    if (startedAt == null) return;
    _sharedElapsedBeforeCurrentRun +=
        now.difference(startedAt).inMilliseconds / 1000.0;
    _sharedLocalRunStartedAt = null;
  }

  double _sharedElapsedSecondsSoFar() {
    var elapsed = _sharedElapsedBeforeCurrentRun;
    final startedAt = _sharedLocalRunStartedAt;
    if (startedAt != null) {
      elapsed += DateTime.now().difference(startedAt).inMilliseconds / 1000.0;
    }
    if (elapsed <= 0) return _elapsedSecondsSoFarFromDurations();
    return elapsed;
  }

  Future<void> _handleSharedSessionTerminal(
    SharedSessionTimerSnapshot session,
  ) async {
    if (_handlingSharedTerminal) return;
    _handlingSharedTerminal = true;
    _updateSharedElapsedTracking(false);
    await _sharedSessionSubscription?.cancel();
    _sharedSessionSubscription = null;
    _sharedPresenceTimer?.cancel();
    _sharedPresenceTimer = null;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final canonicalElapsed = uid.isEmpty
        ? 0
        : session.activeSecondsFor(uid, DateTime.now());
    final elapsedSeconds = canonicalElapsed > 0
        ? canonicalElapsed.toDouble()
        : _sharedElapsedSecondsSoFar();
    _sharedTimer = false;
    _sharedSessionId = null;
    if (session.status == SharedSessionTimerStatus.completed) {
      if (session.stopMode == 'completed') {
        await _completeTimer(elapsedSeconds: elapsedSeconds);
      } else {
        await _stopAndCompleteTask(elapsedSeconds);
      }
      return;
    }
    await _stopAndKeepOpen(elapsedSeconds);
  }

  Future<void> _startOrResumeTimer() async {
    if (_sharedTimer && _sharedSessionId != null) {
      await SharedSessionTimerService.instance.resumeTimer(_sharedSessionId!);
      return;
    }
    _handledDetached = false;
    final focusStore = FocusModeStore.instance;
    await _ensureFocusModeReady(focusStore);

    if (!_hasStarted) {
      var entered = _enteredDuration;
      if (entered == Duration.zero) {
        _showMessage('Please enter timer duration first.');
        return;
      }

      if (_linkedTaskId != null) {
        try {
          final linkedTask = await TaskService.instance.getTaskById(
            _linkedTaskId!,
          );
          if (linkedTask == null) {
            if (!mounted) return;
            _showMessage('This task no longer exists.');
            return;
          }
          if (linkedTask.completed) {
            if (!mounted) return;
            _showMessage('This task is already completed.');
            return;
          }
          _linkedTaskTitle = linkedTask.title;
          final linkedDuration = Duration(seconds: linkedTask.workTimeSeconds);
          if (linkedDuration > Duration.zero && linkedDuration != entered) {
            entered = linkedDuration;
            if (!mounted) return;
            setState(() {
              _setEnteredFromDuration(linkedDuration);
            });
          }
        } catch (_) {
          // Do not block timer start on temporary data/network issues.
        }
      }

      if (!mounted) return;
      setState(() {
        _hasStarted = true;
        _isRunning = true;
        _initialDuration = entered;
        _remainingDuration = entered;
      });
      _startTicker();
      AvatarStateStore.instance.setFocused();
      final sessionEndEpochMs = DateTime.now()
          .add(entered)
          .millisecondsSinceEpoch;
      unawaited(_persistStrictSessionSnapshotFromRemaining());
      unawaited(_logTimerStartedEventSafe(entered));
      await _announceSharedActivity(SharedSessionActivityEvent.started);
      if (!mounted) return;
      unawaited(_startFocusSideEffects(focusStore, sessionEndEpochMs));
      return;
    } else {
      setState(() {
        _isRunning = true;
      });
      _startTicker();
      AvatarStateStore.instance.setFocused();
      final sessionEndEpochMs = DateTime.now()
          .add(_remainingDuration)
          .millisecondsSinceEpoch;
      unawaited(_persistStrictSessionSnapshotFromRemaining());
      await _announceSharedActivity(SharedSessionActivityEvent.started);
      if (!mounted) return;
      unawaited(_startFocusSideEffects(focusStore, sessionEndEpochMs));
      return;
    }
  }

  Future<void> _startFocusSideEffects(
    FocusModeStore focusStore,
    int sessionEndEpochMs,
  ) async {
    try {
      await focusStore.beginFocusSession(sessionEndEpochMs: sessionEndEpochMs);
      if (!mounted) return;
      if (focusStore.lastApplyError != null) {
        _showMessage(focusStore.lastApplyError!);
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('Focus Mode could not be fully applied.');
    } finally {
      // Keep strict-session snapshot alive so app relaunch can resume timer.
      // Non-strict sessions should not be restored, so clear their snapshot.
      if (!focusStore.strictMode) {
        await FocusTimerSessionStore.instance.clear();
      }
    }
  }

  Future<void> _logTimerStartedEventSafe(Duration entered) async {
    try {
      await _logTimerStartedEvent(entered);
    } catch (_) {
      // Non-blocking analytics/history write.
    }
  }

  Future<void> _announceSharedActivity(SharedSessionActivityEvent event) async {
    if (_sharedTimer) return;
    final linkedTaskId = _linkedTaskId;
    if (linkedTaskId == null || linkedTaskId.isEmpty) return;
    try {
      final task = await TaskService.instance.getTaskById(linkedTaskId);
      if (task == null) return;
      await SharedSessionActivityService.instance.announce(
        task: task,
        event: event,
      );
    } catch (error, stackTrace) {
      debugPrint('Shared session activity sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!_isRunning) return;

      final next = _remainingDuration - const Duration(milliseconds: 100);
      if (next <= Duration.zero) {
        timer.cancel();
        final elapsed = _initialDuration.inMilliseconds / 1000.0;
        if (_sharedTimer && _sharedSessionId != null) {
          unawaited(
            SharedSessionTimerService.instance.completeNaturally(
              _sharedSessionId!,
            ),
          );
          return;
        }
        _completeTimer(elapsedSeconds: elapsed);
        return;
      }

      if (!mounted) return;
      setState(() {
        _remainingDuration = next;
      });
    });
  }

  Future<void> _ensureFocusModeReady(FocusModeStore store) async {
    await store.refreshDeviceState();
  }

  void _pauseTimer() {
    if (_sharedTimer && _sharedSessionId != null) {
      unawaited(
        SharedSessionTimerService.instance.pauseTimer(_sharedSessionId!),
      );
      return;
    }
    setState(() {
      _isRunning = false;
    });
    AvatarStateStore.instance.setIdle();
    unawaited(_announceSharedActivity(SharedSessionActivityEvent.waiting));
  }

  void _resetTimerState({bool keepAvatarFocused = false}) {
    _timer?.cancel();
    setState(() {
      _hasStarted = false;
      _isRunning = false;
      _initialDuration = Duration.zero;
      _remainingDuration = Duration.zero;
    });
    _syncWheelControllersDeferred();
    if (!keepAvatarFocused) {
      AvatarStateStore.instance.setIdle();
    }
  }

  void _switchToStandaloneTimer() {
    _timer?.cancel();
    final defaultSeconds =
        AppSettingsStore.instance.settings.defaultStandaloneTimerSeconds;
    _setEnteredFromDuration(
      defaultSeconds <= 0 ? Duration.zero : Duration(seconds: defaultSeconds),
    );
    setState(() {
      _hasStarted = false;
      _isRunning = false;
      _initialDuration = Duration.zero;
      _remainingDuration = Duration.zero;
      _linkedTaskId = null;
      _linkedTaskTitle = null;
    });
    AvatarStateStore.instance.setIdle();
  }

  Future<void> _clearFocusSessionSideEffects() async {
    await FocusModeStore.instance.endFocusSession();
    await FocusTimerSessionStore.instance.clear();
  }

  double _elapsedSecondsSoFar() {
    if (_sharedTimer) return _sharedElapsedSecondsSoFar();
    return _elapsedSecondsSoFarFromDurations();
  }

  double _elapsedSecondsSoFarFromDurations() {
    final elapsedMillis =
        _initialDuration.inMilliseconds - _remainingDuration.inMilliseconds;
    if (elapsedMillis <= 0) return 0;
    return elapsedMillis / 1000.0;
  }

  Future<void> _applyLinkedTaskProgress({
    required bool markCompleted,
    required double elapsedSeconds,
  }) async {
    final linkedTaskId = _linkedTaskId;
    if (linkedTaskId == null || linkedTaskId.isEmpty) return;
    await TaskService.instance.setCompleted(
      taskId: linkedTaskId,
      completed: markCompleted,
      actualFocusMinutes: elapsedSeconds / 60.0,
    );
  }

  Future<void> _stopAndKeepOpen(double elapsedSeconds) async {
    final hasLinkedTask = _hasLinkedTask;
    if (hasLinkedTask) {
      unawaited(
        _applyLinkedTaskProgress(
          markCompleted: false,
          elapsedSeconds: elapsedSeconds,
        ).catchError((_) {
          if (mounted) {
            _showMessage('Could not save linked task focus progress.');
          }
        }),
      );
    }

    final economy = await _applyTimerEconomy(
      mode: TimerRewardMode.stoppedOpen,
      elapsedSeconds: elapsedSeconds,
    );
    unawaited(
      _logTimerRewardAndGold(
        elapsedSeconds: elapsedSeconds,
        economy: economy,
        stopMode: 'stopped_open',
      ),
    );

    if (!mounted) return;
    unawaited(_announceSharedActivity(SharedSessionActivityEvent.left));
    await _clearFocusSessionSideEffects();
    _resetTimerState();
    await _showStoppedSessionNotice(
      economy: economy,
      linkedTaskKeptOpen: hasLinkedTask,
    );
  }

  Future<void> _stopAndCompleteTask(double elapsedSeconds) async {
    final hasLinkedTask = _hasLinkedTask;
    if (hasLinkedTask) {
      unawaited(
        _applyLinkedTaskProgress(
          markCompleted: true,
          elapsedSeconds: elapsedSeconds,
        ).catchError((_) {
          if (mounted) {
            _showMessage('Could not complete linked task.');
          }
        }),
      );
    }

    final economy = await _applyTimerEconomy(
      mode: TimerRewardMode.stoppedComplete,
      elapsedSeconds: elapsedSeconds,
    );
    unawaited(
      _logTimerRewardAndGold(
        elapsedSeconds: elapsedSeconds,
        economy: economy,
        stopMode: 'stopped_complete',
      ),
    );

    if (!mounted) return;
    unawaited(_announceSharedActivity(SharedSessionActivityEvent.finished));
    await _clearFocusSessionSideEffects();
    _resetTimerState();
    await _showCompletionCelebration(
      economy: economy,
      linkedTaskCompleted: hasLinkedTask,
      title: 'Session completed early',
    );
  }

  Future<void> _onStopKeepOpenPressed() async {
    if (_sharedTimer && _sharedSessionId != null) {
      final confirmed = await _confirmSharedSessionStop(complete: false);
      if (!confirmed) return;
      await SharedSessionTimerService.instance.stopTimer(
        sessionId: _sharedSessionId!,
        complete: false,
      );
      return;
    }
    if (!_hasStarted) {
      await _clearFocusSessionSideEffects();
      _resetTimerState();
      return;
    }
    final elapsedSeconds = _elapsedSecondsSoFar();
    if (elapsedSeconds <= 0) {
      await _clearFocusSessionSideEffects();
      _resetTimerState();
      return;
    }
    await _stopAndKeepOpen(elapsedSeconds);
  }

  Future<void> _onStopCompletePressed() async {
    if (_sharedTimer && _sharedSessionId != null) {
      final confirmed = await _confirmSharedSessionStop(complete: true);
      if (!confirmed) return;
      await SharedSessionTimerService.instance.stopTimer(
        sessionId: _sharedSessionId!,
        complete: true,
      );
      return;
    }
    if (!_hasStarted) {
      await _clearFocusSessionSideEffects();
      _resetTimerState();
      return;
    }
    final elapsedSeconds = _elapsedSecondsSoFar();
    if (elapsedSeconds <= 0) {
      await _clearFocusSessionSideEffects();
      _resetTimerState();
      return;
    }
    await _stopAndCompleteTask(elapsedSeconds);
  }

  Future<bool> _confirmSharedSessionStop({required bool complete}) async {
    if (!mounted) return false;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            complete
                ? 'Complete this shared session for everyone?'
                : 'Stop this shared session for everyone?',
          ),
          content: Text(
            complete
                ? 'Everyone in this shared timer will finish now and receive their own result based on their active time.'
                : 'Everyone in this shared timer will stop now and receive their own result based on their active time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(complete ? 'Complete session' : 'Stop session'),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Future<void> _leaveSharedTimer() async {
    final sessionId = _sharedSessionId;
    if (!_sharedTimer || sessionId == null) return;
    _updateSharedElapsedTracking(false);
    try {
      final sessionAfterLeave = await SharedSessionTimerService.instance
          .leaveTimer(sessionId);
      if (sessionAfterLeave != null && sessionAfterLeave.isTerminal) {
        await _handleSharedSessionTerminal(sessionAfterLeave);
        return;
      }
      await _sharedSessionSubscription?.cancel();
      _sharedSessionSubscription = null;
      _sharedPresenceTimer?.cancel();
      _sharedPresenceTimer = null;
      _sharedTimer = false;
      _sharedSessionId = null;
      unawaited(_announceSharedActivity(SharedSessionActivityEvent.left));
      await _clearFocusSessionSideEffects();
      _switchToStandaloneTimer();
      if (mounted) {
        _showMessage(
          'You left the shared timer. You can rejoin from Shared Sessions.',
        );
      }
    } catch (_) {
      if (mounted) _showMessage('Could not leave shared timer.');
    }
  }

  Future<void> _completeTimer({required double elapsedSeconds}) async {
    final economy = await _applyTimerEconomy(
      mode: TimerRewardMode.completed,
      elapsedSeconds: elapsedSeconds,
    );
    unawaited(
      _logTimerRewardAndGold(
        elapsedSeconds: elapsedSeconds,
        economy: economy,
        stopMode: 'completed',
      ),
    );

    final linkedTaskId = _linkedTaskId;
    if (linkedTaskId != null && linkedTaskId.isNotEmpty) {
      unawaited(
        _applyLinkedTaskProgress(
          markCompleted: true,
          elapsedSeconds: elapsedSeconds,
        ).catchError((_) {
          if (mounted) {
            _showMessage('Task was not marked as complete.');
          }
        }),
      );
    }

    if (!mounted) return;
    unawaited(_announceSharedActivity(SharedSessionActivityEvent.finished));
    await _clearFocusSessionSideEffects();
    _resetTimerState();

    await _showCompletionCelebration(
      economy: economy,
      linkedTaskCompleted: linkedTaskId != null,
    );
  }

  Future<AppliedTimerEconomyResult> _applyTimerEconomy({
    required TimerRewardMode mode,
    required double elapsedSeconds,
  }) {
    final totalSeconds = _initialDuration.inMilliseconds <= 0
        ? elapsedSeconds
        : _initialDuration.inMilliseconds / 1000.0;
    // Shared-session timers intentionally use the same economy inputs as solo
    // timers. Shared status is logged as metadata, not as a reward multiplier.
    final result = _lifeMomentumCalculator.calculate(
      mode: mode,
      totalSeconds: totalSeconds,
      elapsedSeconds: elapsedSeconds,
      lifeBefore: AppLifeStore.instance.life,
      manualCompletionFraction: _manualCompletionFraction,
    );
    return UserGoldService.instance.applyTimerEconomyResult(result);
  }

  Future<void> _showCompletionCelebration({
    required AppliedTimerEconomyResult economy,
    required bool linkedTaskCompleted,
    String? title,
  }) async {
    if (!mounted) return;
    _switchToStandaloneTimer();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TimerCompletionScreen(
          earnedGold: economy.actualGoldDelta,
          linkedTaskCompleted: linkedTaskCompleted,
          lifeDelta: economy.actualLifeDelta,
          title: title,
        ),
      ),
    );
  }

  Future<void> _showStoppedSessionNotice({
    required AppliedTimerEconomyResult economy,
    required bool linkedTaskKeptOpen,
  }) async {
    if (!mounted) return;
    final goldText = _formatGoldDeltaSentence(economy.actualGoldDelta);
    final lifeText = _formatLifeDeltaSentence(economy.actualLifeDelta);
    _switchToStandaloneTimer();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TimerCompletionScreen(
          earnedGold: economy.actualGoldDelta,
          linkedTaskCompleted: false,
          lifeDelta: economy.actualLifeDelta,
          title: 'Session stopped',
          message:
              '${linkedTaskKeptOpen ? 'The task is still open.' : 'The session ended early.'}\n$goldText\n$lifeText',
          avatarState: AvatarVisualState.sad,
          showConfetti: false,
        ),
      ),
    );
  }

  Future<void> _logTimerStartedEvent(Duration entered) async {
    final linkedTaskId = _linkedTaskId;
    if (linkedTaskId != null && linkedTaskId.isNotEmpty) {
      await HistoryService.instance.logTaskTimerStarted(
        taskId: linkedTaskId,
        taskTitle: _linkedTaskTitle?.trim().isNotEmpty == true
            ? _linkedTaskTitle!.trim()
            : 'Task',
        plannedWorkTimeSeconds: entered.inSeconds,
      );
      return;
    }
    await HistoryService.instance.logEvent(
      category: HistoryEventCategory.tasks,
      type: 'timer_started',
      title: 'Timer started: Standalone session',
      description: 'Planned work time: ${_formatWordDuration(entered)}',
      data: <String, dynamic>{
        'timerSource': 'standalone',
        'plannedWorkTimeSeconds': entered.inSeconds,
      },
    );
  }

  Future<void> _logTimerRewardAndGold({
    required double elapsedSeconds,
    required AppliedTimerEconomyResult economy,
    required String stopMode,
  }) async {
    final linkedTaskId = _linkedTaskId;
    final hasTask = linkedTaskId != null && linkedTaskId.isNotEmpty;
    FocusTask? linkedTask;
    if (hasTask) {
      try {
        linkedTask = await TaskService.instance.getTaskById(linkedTaskId);
      } catch (_) {
        linkedTask = null;
      }
    }
    final calculated = economy.calculated;
    await HistoryService.instance.logTimerReward(
      timerSource: hasTask ? 'task' : 'standalone',
      stopMode: stopMode,
      elapsedSeconds: elapsedSeconds.round(),
      totalSeconds: calculated.totalSeconds.round(),
      elapsedFraction: calculated.elapsedFraction,
      remainingFraction: calculated.remainingFraction,
      earnMultiplier: calculated.earnMultiplier,
      lossMultiplier: calculated.lossMultiplier,
      calculatedGoldDelta: calculated.goldDelta,
      calculatedLifeDelta: calculated.lifeDelta,
      goldEarned: economy.actualGoldDelta,
      previousBalance: economy.previousGold,
      newBalance: economy.newGold,
      lifeDelta: economy.actualLifeDelta,
      previousLife: economy.previousLife,
      newLife: economy.newLife,
      taskId: linkedTaskId,
      taskTitle: _linkedTaskTitle,
      isSharedSession: linkedTask?.isSharedSessionTask ?? false,
      sharedSessionInviteId: linkedTask?.sharedSessionInviteId,
    );
    await FriendProfileService.instance.syncCurrentUserProfile();
  }

  String _formatGoldDeltaSentence(double amount) {
    if (amount > 0) {
      return 'You earned ${amount.toStringAsFixed(2)} gold.';
    }
    if (amount < 0) {
      return 'You lost ${amount.abs().toStringAsFixed(2)} gold.';
    }
    return 'Gold stayed the same.';
  }

  String _formatLifeDeltaSentence(double amount) {
    if (amount > 0) {
      return 'Your Life increased by ${amount.toStringAsFixed(2)}.';
    }
    if (amount < 0) {
      return 'Your Life decreased by ${amount.abs().toStringAsFixed(2)}.';
    }
    return 'Your Life stayed steady.';
  }

  void _setEnteredFromDuration(Duration duration) {
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = (totalSeconds ~/ 3600).clamp(0, _maxHours);
    final minutes = ((totalSeconds % 3600) ~/ 60).clamp(0, _maxMinutes);
    final seconds = (totalSeconds % 60).clamp(0, _maxSeconds);

    _enteredHours = hours;
    _enteredMinutes = minutes;
    _enteredSeconds = seconds;
    _syncWheelControllersDeferred();
  }

  void _syncWheelControllers() {
    if (_hoursController.hasClients) {
      _hoursController.jumpToItem(_enteredHours);
    }
    if (_minutesController.hasClients) {
      _minutesController.jumpToItem(_enteredMinutes);
    }
    if (_secondsController.hasClients) {
      _secondsController.jumpToItem(_enteredSeconds);
    }
  }

  void _syncWheelControllersDeferred() {
    if (_hoursController.hasClients &&
        _minutesController.hasClients &&
        _secondsController.hasClients) {
      _syncWheelControllers();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncWheelControllers();
    });
  }

  String _formatWordDuration(Duration duration) {
    final d = duration.isNegative ? Duration.zero : duration;
    final totalSeconds = d.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}h '
        '${minutes.toString().padLeft(2, '0')}m '
        '${seconds.toString().padLeft(2, '0')}s';
  }

  String _formatClock(Duration duration) {
    final d = duration.isNegative ? Duration.zero : duration;
    final totalSeconds = d.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  String _formatEndsAtText(BuildContext context, Duration duration) {
    if (duration <= Duration.zero) {
      return 'Ends at --:--';
    }
    final endAt = DateTime.now().add(duration);
    final localizations = MaterialLocalizations.of(context);
    final timeText = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(endAt),
      alwaysUse24HourFormat: true,
    );
    return 'Ends at $timeText';
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openFocusModeSettings() async {
    final store = FocusModeStore.instance;
    await showFocusModeTaskSettingsSheet(
      context: context,
      store: store,
      enabled: store.enabled,
      onEnabledChanged: store.setEnabled,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalDuration = _hasStarted ? _initialDuration : _enteredDuration;
    final shownRemaining = _hasStarted ? _remainingDuration : totalDuration;
    final endsAtText = _formatEndsAtText(context, shownRemaining);
    final accent = theme.colorScheme.primary;

    return AppScaffold(
      title: 'Timer',
      currentRoute: AppRoutes.timer,
      lockNavigation: _hasStarted,
      lockNavigationMessage:
          'Stop or finish the timer before leaving the Timer page.',
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  theme.colorScheme.surfaceContainerLowest,
                  theme.colorScheme.surface,
                ],
              ),
            ),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 18),
                if (!_hasStarted) const SizedBox(height: 10),

                if (_hasStarted &&
                    _linkedTaskTitle != null &&
                    _linkedTaskTitle!.isNotEmpty) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: theme.colorScheme.primaryContainer,
                    ),
                    child: Text(
                      _linkedTaskTitle!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (_hasLinkedTask) ...[
                  Center(
                    child: _SharedSessionFocusCountPill(
                      taskId: _linkedTaskId!,
                      sessionId: _sharedSessionId,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 288,
                    height: 288,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          theme.colorScheme.surfaceContainerHighest,
                          theme.colorScheme.surface,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.18),
                          blurRadius: 24,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 246,
                          height: 246,
                          child: CircularProgressIndicator(
                            value: _progress,
                            strokeWidth: 13,
                            strokeCap: StrokeCap.round,
                            backgroundColor: accent.withValues(alpha: 0.16),
                            color: accent,
                          ),
                        ),
                        const HomeAvatar(
                          size: 238,
                          showFrame: false,
                          animateMotion: false,
                          animateStateSwap: true,
                        ),
                        InkResponse(
                          key: const Key('timer_circle_button'),
                          onTap: !_hasStarted
                              ? _startOrResumeTimer
                              : (_isRunning
                                    ? _pauseTimer
                                    : _startOrResumeTimer),
                          radius: 120,
                          child: SizedBox(
                            width: 246,
                            height: 246,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                IgnorePointer(
                                  child: Opacity(
                                    opacity: 0.24,
                                    child: Icon(
                                      !_hasStarted
                                          ? Icons.play_arrow_rounded
                                          : (_isRunning
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded),
                                      size: 110,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_hasStarted) ...[
                  const SizedBox(height: 56),

                  Text(
                    _formatClock(shownRemaining),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    endsAtText,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(height: _hasStarted ? 50 : 14),
                SizedBox(
                  height: _numpadPanelHeight,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _hasStarted
                        ? Align(
                            key: const ValueKey('stop-area'),
                            alignment: Alignment.topCenter,
                            child: _StopActionButtons(
                              hasLinkedTask: _hasLinkedTask,
                              isSharedTimer: _sharedTimer,
                              onStopKeepOpen: _onStopKeepOpenPressed,
                              onStopComplete: _onStopCompletePressed,
                              onLeaveSharedTimer: _leaveSharedTimer,
                            ),
                          )
                        : _TimerWheelInput(
                            hoursController: _hoursController,
                            minutesController: _minutesController,
                            secondsController: _secondsController,
                            maxHours: _maxHours,
                            maxMinutes: _maxMinutes,
                            maxSeconds: _maxSeconds,
                            onHoursChanged: (value) {
                              setState(() {
                                _enteredHours = value;
                              });
                            },
                            onMinutesChanged: (value) {
                              setState(() {
                                _enteredMinutes = value;
                              });
                            },
                            onSecondsChanged: (value) {
                              setState(() {
                                _enteredSeconds = value;
                              });
                            },
                          ),
                  ),
                ),

                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _hasStarted
                      ? const SizedBox.shrink(key: ValueKey('focus-hidden'))
                      : AnimatedBuilder(
                          key: const ValueKey('focus-visible'),
                          animation: FocusModeStore.instance,
                          builder: (context, child) {
                            final store = FocusModeStore.instance;
                            return FocusModeTaskControl(
                              enabled: store.enabled,
                              blockedCount: store.blockedCount,
                              strictMode: store.strictMode,
                              useDoNotDisturb: store.useDoNotDisturb,
                              targetRingerMode: store.targetRingerMode,
                              locked: false,
                              onEnabledChanged: store.setEnabled,
                              onOpenSettings: _openFocusModeSettings,
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SharedSessionFocusCountPill extends StatefulWidget {
  const _SharedSessionFocusCountPill({required this.taskId, this.sessionId});

  final String taskId;
  final String? sessionId;

  @override
  State<_SharedSessionFocusCountPill> createState() =>
      _SharedSessionFocusCountPillState();
}

SharedSessionFocusCount _focusCountFromLiveSession(
  SharedSessionTimerSnapshot? session,
) {
  if (session == null) return SharedSessionFocusCount.empty;
  final participants = session.members
      .where((member) => member.status != SharedSessionParticipantStatus.left)
      .map((member) {
        final status =
            member.status == SharedSessionParticipantStatus.focusing &&
                (member.isOffline || !member.online)
            ? SharedSessionParticipantStatus.joined
            : member.status;
        return SharedSessionParticipant(
          uid: member.uid,
          name: member.name,
          email: member.email,
          skinPackageId: member.skinPackageId,
          avatarState: member.avatarState,
          status: status,
        );
      })
      .toList(growable: false);
  final focusingCount = participants
      .where(
        (participant) =>
            participant.status == SharedSessionParticipantStatus.focusing,
      )
      .length;
  return SharedSessionFocusCount(
    focusingCount: focusingCount,
    participantCount: participants.length,
    participants: participants,
  );
}

class _SharedSessionFocusCountPillState
    extends State<_SharedSessionFocusCountPill> {
  late Stream<SharedSessionFocusCount> _stream;

  @override
  void initState() {
    super.initState();
    _stream = _buildStream();
  }

  @override
  void didUpdateWidget(covariant _SharedSessionFocusCountPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.taskId != widget.taskId ||
        oldWidget.sessionId != widget.sessionId) {
      _stream = _buildStream();
    }
  }

  Stream<SharedSessionFocusCount> _buildStream() {
    final sessionId = widget.sessionId?.trim();
    if (sessionId != null && sessionId.isNotEmpty) {
      return SharedSessionTimerService.instance
          .watchSession(sessionId)
          .map(_focusCountFromLiveSession);
    }
    return SharedSessionInviteService.instance.watchFocusCountForTask(
      widget.taskId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SharedSessionFocusCount>(
      stream: _stream,
      builder: (context, snapshot) {
        final count = snapshot.data ?? SharedSessionFocusCount.empty;
        if (!count.hasSharedParticipants) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        return Semantics(
          button: true,
          label: 'Show shared session participants',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _showSharedSessionParticipants(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.72),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.groups_2_outlined,
                      size: 18,
                      color: colors.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${count.focusingCount}/${count.participantCount} Focusing',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showSharedSessionParticipants(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _SharedSessionParticipantsSheet(
        taskId: widget.taskId,
        sessionId: widget.sessionId,
      ),
    );
  }
}

class _SharedSessionParticipantsSheet extends StatefulWidget {
  const _SharedSessionParticipantsSheet({required this.taskId, this.sessionId});

  final String taskId;
  final String? sessionId;

  @override
  State<_SharedSessionParticipantsSheet> createState() =>
      _SharedSessionParticipantsSheetState();
}

class _SharedSessionParticipantsSheetState
    extends State<_SharedSessionParticipantsSheet> {
  late Stream<SharedSessionFocusCount> _stream;

  @override
  void initState() {
    super.initState();
    _stream = _buildStream();
  }

  @override
  void didUpdateWidget(covariant _SharedSessionParticipantsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.taskId != widget.taskId ||
        oldWidget.sessionId != widget.sessionId) {
      _stream = _buildStream();
    }
  }

  Stream<SharedSessionFocusCount> _buildStream() {
    final sessionId = widget.sessionId?.trim();
    if (sessionId != null && sessionId.isNotEmpty) {
      return SharedSessionTimerService.instance
          .watchSession(sessionId)
          .map(_focusCountFromLiveSession);
    }
    return SharedSessionInviteService.instance.watchFocusCountForTask(
      widget.taskId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SharedSessionFocusCount>(
      stream: _stream,
      builder: (context, snapshot) {
        final count = snapshot.data ?? SharedSessionFocusCount.empty;
        return _SharedSessionParticipantsContent(count: count);
      },
    );
  }
}

class _SharedSessionParticipantsContent extends StatelessWidget {
  const _SharedSessionParticipantsContent({required this.count});

  final SharedSessionFocusCount count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final participants = count.participants;
    final maxListHeight = MediaQuery.sizeOf(context).height * 0.48;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Shared Session',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${count.focusingCount}/${count.participantCount} currently focusing',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          if (participants.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Participant details are not available yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: participants.length,
                separatorBuilder: (context, index) => const Divider(height: 18),
                itemBuilder: (context, index) {
                  return _SharedSessionParticipantRow(
                    participant: participants[index],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _SharedSessionParticipantRow extends StatelessWidget {
  const _SharedSessionParticipantRow({required this.participant});

  final SharedSessionParticipant participant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final email = participant.email?.trim();
    final name = participant.name.trim();
    final displayName = name.isEmpty ? email ?? 'FocusBloom user' : name;
    final showEmail =
        email != null &&
        email.isNotEmpty &&
        email.toLowerCase() != displayName.toLowerCase();
    return Row(
      children: [
        HomeAvatar(
          size: 44,
          showFrame: true,
          animateMotion: false,
          animateStateSwap: false,
          skinPackageId:
              participant.skinPackageId ??
              AvatarAssetCatalog.defaultSkinPackageId,
          stateOverride:
              participant.avatarState ??
              _avatarStateForParticipantStatus(participant.status),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (showEmail) ...[
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        _SharedSessionParticipantStatusChip(
          status: participant.status,
          labelOverride:
              participant.status == SharedSessionParticipantStatus.joined
              ? 'Away'
              : null,
        ),
      ],
    );
  }
}

class _SharedSessionParticipantStatusChip extends StatelessWidget {
  const _SharedSessionParticipantStatusChip({
    required this.status,
    this.labelOverride,
  });

  final SharedSessionParticipantStatus status;
  final String? labelOverride;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground, icon) = switch (status) {
      SharedSessionParticipantStatus.pending => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        Icons.schedule_send_outlined,
      ),
      SharedSessionParticipantStatus.joined => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
        Icons.person_outline,
      ),
      SharedSessionParticipantStatus.focusing => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
        Icons.play_circle_outline,
      ),
      SharedSessionParticipantStatus.finished => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
        Icons.task_alt,
      ),
      SharedSessionParticipantStatus.declined => (
        colors.errorContainer,
        colors.onErrorContainer,
        Icons.person_remove_outlined,
      ),
      SharedSessionParticipantStatus.left => (
        colors.errorContainer,
        colors.onErrorContainer,
        Icons.logout,
      ),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 112),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              labelOverride ?? status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

AvatarVisualState _avatarStateForParticipantStatus(
  SharedSessionParticipantStatus status,
) {
  return switch (status) {
    SharedSessionParticipantStatus.pending => AvatarVisualState.idle,
    SharedSessionParticipantStatus.joined => AvatarVisualState.idle,
    SharedSessionParticipantStatus.focusing => AvatarVisualState.focused,
    SharedSessionParticipantStatus.finished => AvatarVisualState.celebrating,
    SharedSessionParticipantStatus.declined => AvatarVisualState.sad,
    SharedSessionParticipantStatus.left => AvatarVisualState.sad,
  };
}

class _StopActionButtons extends StatelessWidget {
  const _StopActionButtons({
    required this.hasLinkedTask,
    required this.isSharedTimer,
    required this.onStopKeepOpen,
    required this.onStopComplete,
    required this.onLeaveSharedTimer,
  });

  final bool hasLinkedTask;
  final bool isSharedTimer;
  final VoidCallback onStopKeepOpen;
  final VoidCallback onStopComplete;
  final VoidCallback onLeaveSharedTimer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final keepOpenTooltip = hasLinkedTask
        ? 'Stop and keep task open'
        : 'Stop and keep session open';
    final completeTooltip = hasLinkedTask
        ? 'Stop and complete task'
        : 'Stop and complete session';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _TimerStopIconButton(
              tooltip: keepOpenTooltip,
              semanticLabel: keepOpenTooltip,
              icon: Icons.stop_rounded,
              backgroundColor: colorScheme.errorContainer,
              foregroundColor: colorScheme.onErrorContainer,
              borderColor: colorScheme.error.withValues(alpha: 0.36),
              onPressed: onStopKeepOpen,
            ),
            const SizedBox(width: 28),
            _TimerStopIconButton(
              tooltip: completeTooltip,
              semanticLabel: completeTooltip,
              icon: Icons.task_alt_rounded,
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
              borderColor: colorScheme.primary.withValues(alpha: 0.36),
              onPressed: onStopComplete,
            ),
          ],
        ),
        if (isSharedTimer) ...[
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: onLeaveSharedTimer,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Leave shared timer'),
          ),
        ],
      ],
    );
  }
}

class _TimerStopIconButton extends StatelessWidget {
  const _TimerStopIconButton({
    required this.tooltip,
    required this.semanticLabel,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    required this.onPressed,
  });

  final String tooltip;
  final String semanticLabel;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: SizedBox.square(
          dimension: 96,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: backgroundColor,
              foregroundColor: foregroundColor,
              padding: EdgeInsets.zero,
              elevation: 0,
              shape: CircleBorder(side: BorderSide(color: borderColor)),
            ),
            onPressed: onPressed,
            child: Icon(icon, size: 44),
          ),
        ),
      ),
    );
  }
}

class _TimerWheelInput extends StatelessWidget {
  const _TimerWheelInput({
    required this.hoursController,
    required this.minutesController,
    required this.secondsController,
    required this.maxHours,
    required this.maxMinutes,
    required this.maxSeconds,
    required this.onHoursChanged,
    required this.onMinutesChanged,
    required this.onSecondsChanged,
  });

  final FixedExtentScrollController hoursController;
  final FixedExtentScrollController minutesController;
  final FixedExtentScrollController secondsController;
  final int maxHours;
  final int maxMinutes;
  final int maxSeconds;
  final ValueChanged<int> onHoursChanged;
  final ValueChanged<int> onMinutesChanged;
  final ValueChanged<int> onSecondsChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
            colorScheme.surfaceContainerLow.withValues(alpha: 0.55),
          ],
        ),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _unitLabel(theme, 'hours'),
                const SizedBox(width: 6),
                _unitLabel(theme, 'min'),
                const SizedBox(width: 6),
                _unitLabel(theme, 'sec'),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _TimerUnitWheel(
                      controller: hoursController,
                      maxValue: maxHours,
                      onChanged: onHoursChanged,
                    ),
                  ),
                  _wheelSeparator(theme),
                  Expanded(
                    child: _TimerUnitWheel(
                      controller: minutesController,
                      maxValue: maxMinutes,
                      onChanged: onMinutesChanged,
                    ),
                  ),
                  _wheelSeparator(theme),
                  Expanded(
                    child: _TimerUnitWheel(
                      controller: secondsController,
                      maxValue: maxSeconds,
                      onChanged: onSecondsChanged,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unitLabel(ThemeData theme, String text) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: Colors.transparent,
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _wheelSeparator(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        ':',
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TimerUnitWheel extends StatelessWidget {
  const _TimerUnitWheel({
    required this.controller,
    required this.maxValue,
    required this.onChanged,
  });

  final FixedExtentScrollController controller;
  final int maxValue;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final values = List<Widget>.generate(
      maxValue + 1,
      (index) => Center(
        child: Text(
          index.toString().padLeft(2, '0'),
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            fontFamily: 'monospace',
          ),
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Colors.transparent,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ListWheelScrollView.useDelegate(
              controller: controller,
              physics: const FixedExtentScrollPhysics(),
              itemExtent: 42,
              diameterRatio: 1.6,
              perspective: 0.002,
              useMagnifier: true,
              magnification: 1.08,
              onSelectedItemChanged: onChanged,
              childDelegate: ListWheelChildLoopingListDelegate(
                children: values,
              ),
            ),
            IgnorePointer(
              child: Center(
                child: Container(
                  height: 42,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.28),
                    ),
                    gradient: LinearGradient(
                      colors: [
                        colorScheme.primary.withValues(alpha: 0.15),
                        colorScheme.primary.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IgnorePointer(
              child: Column(
                children: [
                  Container(
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          colorScheme.surfaceContainerLow,
                          colorScheme.surfaceContainerLow.withValues(
                            alpha: 0.0,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          colorScheme.surfaceContainerLow.withValues(
                            alpha: 0.0,
                          ),
                          colorScheme.surfaceContainerLow,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
