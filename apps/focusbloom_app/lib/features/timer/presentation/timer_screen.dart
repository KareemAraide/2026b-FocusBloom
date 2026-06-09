import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/data/focus_timer_session_store.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/data/user_gold_service.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_bar.dart';
import '../../../shared/presentation/widgets/focus_mode_settings_dialog.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import 'timer_completion_screen.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key, this.launchRequest});

  final TimerLaunchRequest? launchRequest;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> with WidgetsBindingObserver {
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
  bool _handledDetached = false;
  late final FixedExtentScrollController _hoursController;
  late final FixedExtentScrollController _minutesController;
  late final FixedExtentScrollController _secondsController;

  static const double _stopKeepOpenMultiplier = 0.6;
  static const double _stopCompleteMultiplier = 0.8;
  static const double _fullCompleteMultiplier = 1.0;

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
    unawaited(FocusModeStore.instance.applyDefaultsFromUserSettings());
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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_hasStarted) return;
    if (state == AppLifecycleState.detached && !_handledDetached) {
      _handledDetached = true;
      unawaited(_handleOverviewClose());
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _handledDetached = false;
    }
  }

  Future<void> _tryRestoreStrictSession() async {
    if (widget.launchRequest != null) return;
    final snapshot = await FocusTimerSessionStore.instance.load();
    if (!mounted || snapshot == null) return;

    final remainingSeconds = snapshot.remainingSeconds;
    if (remainingSeconds <= 0) {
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
    final endAtEpochMs = DateTime.now()
        .add(Duration(seconds: remainingSeconds))
        .millisecondsSinceEpoch;
    unawaited(_startFocusSideEffects(store, endAtEpochMs));
  }

  Future<void> _handleOverviewClose() async {
    final store = FocusModeStore.instance;
    if (!store.strictMode) {
      _timer?.cancel();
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
    _setEnteredFromDuration(Duration(seconds: normalizedSeconds));
    FocusModeStore.instance.setEnabled(request.focusModeEnabled);

    if (!request.startImmediately) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startOrResumeTimer();
    });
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

  Future<void> _startOrResumeTimer() async {
    _handledDetached = false;
    final focusStore = FocusModeStore.instance;
    await _ensureFocusModeReady(focusStore);

    if (!_hasStarted) {
      final entered = _enteredDuration;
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

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!_isRunning) return;

      final next = _remainingDuration - const Duration(milliseconds: 100);
      if (next <= Duration.zero) {
        timer.cancel();
        final elapsed = _initialDuration.inMilliseconds / 1000.0;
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
    setState(() {
      _isRunning = false;
    });
    AvatarStateStore.instance.setIdle();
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

    final earnedGold = await UserGoldService.instance.awardGoldForFocusSeconds(
      elapsedSeconds,
      multiplier: _stopKeepOpenMultiplier,
    );
    unawaited(
      _logTimerRewardAndGold(
        elapsedSeconds: elapsedSeconds,
        earnedGold: earnedGold,
        stopMode: 'stopped_open',
      ),
    );

    if (!mounted) return;
    await _clearFocusSessionSideEffects();
    _resetTimerState();
    if (hasLinkedTask) {
      _showMessage(
        'Session stopped. Task kept open. You earned ${earnedGold.toStringAsFixed(2)} gold.',
      );
    } else {
      _showMessage(
        'Session stopped. You earned ${earnedGold.toStringAsFixed(2)} gold.',
      );
    }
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

    final earnedGold = await UserGoldService.instance.awardGoldForFocusSeconds(
      elapsedSeconds,
      multiplier: _stopCompleteMultiplier,
    );
    unawaited(
      _logTimerRewardAndGold(
        elapsedSeconds: elapsedSeconds,
        earnedGold: earnedGold,
        stopMode: 'stopped_complete',
      ),
    );

    if (!mounted) return;
    await _clearFocusSessionSideEffects();
    _resetTimerState();
    await _showCompletionCelebration(
      earnedGold: earnedGold,
      linkedTaskCompleted: hasLinkedTask,
    );
  }

  Future<void> _onStopKeepOpenPressed() async {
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

  Future<void> _completeTimer({required double elapsedSeconds}) async {
    final earnedGold = await UserGoldService.instance.awardGoldForFocusSeconds(
      elapsedSeconds,
      multiplier: _fullCompleteMultiplier,
    );
    unawaited(
      _logTimerRewardAndGold(
        elapsedSeconds: elapsedSeconds,
        earnedGold: earnedGold,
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
    await _clearFocusSessionSideEffects();
    _resetTimerState();

    await _showCompletionCelebration(
      earnedGold: earnedGold,
      linkedTaskCompleted: linkedTaskId != null,
    );
  }

  Future<void> _showCompletionCelebration({
    required double earnedGold,
    required bool linkedTaskCompleted,
  }) async {
    if (!mounted) return;
    _switchToStandaloneTimer();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TimerCompletionScreen(
          earnedGold: earnedGold,
          linkedTaskCompleted: linkedTaskCompleted,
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
    required double earnedGold,
    required String stopMode,
  }) async {
    final linkedTaskId = _linkedTaskId;
    final hasTask = linkedTaskId != null && linkedTaskId.isNotEmpty;
    final newBalance = AppGoldStore.instance.preciseGold;
    final previousBalance = (newBalance - earnedGold)
        .clamp(0, double.infinity)
        .toDouble();
    await HistoryService.instance.logTimerReward(
      timerSource: hasTask ? 'task' : 'standalone',
      stopMode: stopMode,
      elapsedSeconds: elapsedSeconds.round(),
      goldEarned: earnedGold,
      previousBalance: previousBalance,
      newBalance: newBalance,
      taskId: linkedTaskId,
      taskTitle: _linkedTaskTitle,
    );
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

  String _formatEnteredWordDuration() {
    final hours = _enteredHours.toString().padLeft(2, '0');
    final minutes = _enteredMinutes.toString().padLeft(2, '0');
    final seconds = _enteredSeconds.toString().padLeft(2, '0');
    return '${hours}h ${minutes}m ${seconds}s';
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
    await store.refreshDeviceState();
    await store.refreshAvailableApps();
    if (!mounted) return;
    final selected = await showFocusModeSettingsDialog(
      context: context,
      availableApps: store.availableApps,
      initialStrictMode: store.strictMode,
      initialUseDoNotDisturb: store.useDoNotDisturb,
      initialTargetRingerMode: store.targetRingerMode,
      initiallyBlockedApps: store.blockedApps,
      onOpenDoNotDisturbSettings: store.openDoNotDisturbPermissionSettings,
      onOpenAppBlockingSettings: store.openAppBlockingPermissionSettings,
      onRefreshPermissions: store.refreshDeviceState,
      onReloadDefaults: () async {
        await store.applyDefaultsFromUserSettings();
        return FocusModeSettingsDraft(
          enabled: store.enabled,
          strictMode: store.strictMode,
          useDoNotDisturb: store.useDoNotDisturb,
          targetRingerMode: store.targetRingerMode,
          blockedApps: store.blockedApps,
        );
      },
      readOnly: _hasStarted,
    );
    if (selected == null) return;
    store.setStrictMode(selected.strictMode);
    store.setUseDoNotDisturb(selected.useDoNotDisturb);
    store.setTargetRingerMode(selected.targetRingerMode);
    store.setBlockedApps(selected.blockedApps);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalDuration = _hasStarted ? _initialDuration : _enteredDuration;
    final shownRemaining = _hasStarted ? _remainingDuration : totalDuration;
    final topDurationText = _hasStarted
        ? _formatWordDuration(totalDuration)
        : _formatEnteredWordDuration();
    final endsAtText = _formatEndsAtText(context, shownRemaining);
    final percent = (_progress * 100).round();
    final titleColor = theme.colorScheme.onSurface;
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
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: 0.14),
                        theme.colorScheme.tertiary.withValues(alpha: 0.12),
                      ],
                    ),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.25),
                      width: 1.1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_linkedTaskTitle != null &&
                          _linkedTaskTitle!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Task: $_linkedTaskTitle',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      Row(
                        children: [
                          SizedBox(
                            width: 74,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Icon(
                                Icons.access_time_rounded,
                                color: accent,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  topDurationText,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        color: titleColor,
                                        fontWeight: FontWeight.w800,
                                        fontFamily: 'monospace',
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  endsAtText,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 74,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '$percent%',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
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
                                if (!_hasStarted)
                                  Container(
                                    width: 86,
                                    height: 86,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.play_arrow_rounded,
                                      size: 56,
                                      color: accent,
                                    ),
                                  )
                                else
                                  Text(
                                    _formatClock(shownRemaining),
                                    style: theme.textTheme.headlineMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.0,
                                          color: titleColor,
                                          fontFamily: 'monospace',
                                          shadows: [
                                            Shadow(
                                              color: theme.colorScheme.surface
                                                  .withValues(alpha: 0.6),
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                  ),
                                if (_hasStarted)
                                  IgnorePointer(
                                    child: Opacity(
                                      opacity: 0.24,
                                      child: Icon(
                                        _isRunning
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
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
                const SizedBox(height: 12),
                const SizedBox(height: 22),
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
                              onStopKeepOpen: _onStopKeepOpenPressed,
                              onStopComplete: _onStopCompletePressed,
                            ),
                          )
                        : Container(
                            key: const ValueKey('wheel-input-area'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: _TimerWheelInput(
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
                            return FocusModeBar(
                              enabled: store.enabled,
                              blockedCount: store.blockedCount,
                              strictMode: store.strictMode,
                              useDoNotDisturb: store.useDoNotDisturb,
                              locked: false,
                              onToggle: store.setEnabled,
                              onSettings: _openFocusModeSettings,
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

class _StopActionButtons extends StatelessWidget {
  const _StopActionButtons({
    required this.hasLinkedTask,
    required this.onStopKeepOpen,
    required this.onStopComplete,
  });

  final bool hasLinkedTask;
  final VoidCallback onStopKeepOpen;
  final VoidCallback onStopComplete;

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

    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: keepOpenTooltip,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.errorContainer,
                foregroundColor: colorScheme.onErrorContainer,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: onStopKeepOpen,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colorScheme.onErrorContainer.withValues(
                        alpha: 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.stop_rounded, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '60%',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Tooltip(
            message: completeTooltip,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primaryContainer,
                foregroundColor: colorScheme.onPrimaryContainer,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: onStopComplete,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colorScheme.onPrimaryContainer.withValues(
                        alpha: 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.task_alt_rounded, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '80%',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
                _unitLabel(theme, 'HOURS'),
                const SizedBox(width: 6),
                _unitLabel(theme, 'MINUTES'),
                const SizedBox(width: 6),
                _unitLabel(theme, 'SECONDS'),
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
          color: theme.colorScheme.primary.withValues(alpha: 0.1),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w800,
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
          color: colorScheme.surfaceContainerLow,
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
