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

  Timer? _timer;
  bool _hasStarted = false;
  bool _isRunning = false;
  String _inputDigits = '';
  Duration _initialDuration = Duration.zero;
  Duration _remainingDuration = Duration.zero;
  String? _linkedTaskId;
  String? _linkedTaskTitle;
  bool _replaceOnNextInput = false;
  bool _handledDetached = false;

  static const double _stopKeepOpenMultiplier = 0.6;
  static const double _stopCompleteMultiplier = 0.8;
  static const double _fullCompleteMultiplier = 1.0;

  bool get _hasLinkedTask => _linkedTaskId != null && _linkedTaskId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(FocusModeStore.instance.applyDefaultsFromUserSettings());
    _applyLaunchRequest(widget.launchRequest);
    if (widget.launchRequest == null) {
      final seconds =
          AppSettingsStore.instance.settings.defaultStandaloneTimerSeconds;
      _inputDigits = seconds <= 0
          ? ''
          : _digitsFromDuration(Duration(seconds: seconds));
      _replaceOnNextInput = _inputDigits.isNotEmpty;
    }
    _tryRestoreStrictSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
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
    final endAtEpochMs =
        DateTime.now()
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
    _inputDigits = _digitsFromDuration(Duration(seconds: normalizedSeconds));
    _replaceOnNextInput = !request.startImmediately && _inputDigits.isNotEmpty;
    FocusModeStore.instance.setEnabled(request.focusModeEnabled);

    if (!request.startImmediately) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startOrResumeTimer();
    });
  }

  Duration get _enteredDuration => _durationFromDigits(_inputDigits);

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
      final sessionEndEpochMs =
          DateTime.now().add(entered).millisecondsSinceEpoch;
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
      final sessionEndEpochMs =
          DateTime.now().add(_remainingDuration).millisecondsSinceEpoch;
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
    if (!keepAvatarFocused) {
      AvatarStateStore.instance.setIdle();
    }
  }

  void _switchToStandaloneTimer() {
    _timer?.cancel();
    final defaultSeconds =
        AppSettingsStore.instance.settings.defaultStandaloneTimerSeconds;
    setState(() {
      _hasStarted = false;
      _isRunning = false;
      _initialDuration = Duration.zero;
      _remainingDuration = Duration.zero;
      _linkedTaskId = null;
      _linkedTaskTitle = null;
      _inputDigits = defaultSeconds <= 0
          ? ''
          : _digitsFromDuration(Duration(seconds: defaultSeconds));
      _replaceOnNextInput = _inputDigits.isNotEmpty;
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
    try {
      if (hasLinkedTask) {
        await _applyLinkedTaskProgress(
          markCompleted: false,
          elapsedSeconds: elapsedSeconds,
        );
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not save linked task focus progress.');
      }
    }

    final earnedGold = await UserGoldService.instance.awardGoldForFocusSeconds(
      elapsedSeconds,
      multiplier: _stopKeepOpenMultiplier,
    );
    await _logTimerRewardAndGold(
      elapsedSeconds: elapsedSeconds,
      earnedGold: earnedGold,
      stopMode: 'stopped_open',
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
    try {
      if (hasLinkedTask) {
        await _applyLinkedTaskProgress(
          markCompleted: true,
          elapsedSeconds: elapsedSeconds,
        );
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not complete linked task.');
      }
    }

    final earnedGold = await UserGoldService.instance.awardGoldForFocusSeconds(
      elapsedSeconds,
      multiplier: _stopCompleteMultiplier,
    );
    await _logTimerRewardAndGold(
      elapsedSeconds: elapsedSeconds,
      earnedGold: earnedGold,
      stopMode: 'stopped_complete',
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
    await _logTimerRewardAndGold(
      elapsedSeconds: elapsedSeconds,
      earnedGold: earnedGold,
      stopMode: 'completed',
    );

    final linkedTaskId = _linkedTaskId;
    if (linkedTaskId != null && linkedTaskId.isNotEmpty) {
      try {
        await _applyLinkedTaskProgress(
          markCompleted: true,
          elapsedSeconds: elapsedSeconds,
        );
      } catch (_) {
        if (mounted) {
          _showMessage('Task was not marked as complete.');
        }
      }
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

  void _appendInput(String value) {
    if (_hasStarted) return;
    if ((value == '0' || value == '00') && _inputDigits.isEmpty) return;

    setState(() {
      if (_replaceOnNextInput) {
        _replaceOnNextInput = false;
      }

      if (_inputDigits.length < 6) {
        if (_inputDigits.length + value.length > 6) return;
        _inputDigits = _inputDigits + value;
        return;
      }

      // At 6 digits, allow shift-append only while left-most digit is 0.
      if (!_inputDigits.startsWith('0')) return;
      final combined = _inputDigits + value;
      _inputDigits = combined.substring(combined.length - 6);
    });
  }

  void _deleteInput() {
    if (_hasStarted || _inputDigits.isEmpty) return;
    _replaceOnNextInput = false;
    setState(() {
      _inputDigits = _inputDigits.substring(0, _inputDigits.length - 1);
    });
  }

  Duration _durationFromDigits(String digits) {
    if (digits.isEmpty) return Duration.zero;
    final padded = digits.padLeft(6, '0');
    final hours = int.parse(padded.substring(0, 2));
    final minutes = int.parse(padded.substring(2, 4));
    final seconds = int.parse(padded.substring(4, 6));
    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }

  String _digitsFromDuration(Duration duration) {
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$hours$minutes$seconds';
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

  String _formatRawInputWordDuration(String digits) {
    final padded = digits.padLeft(6, '0');
    final hours = padded.substring(0, 2);
    final minutes = padded.substring(2, 4);
    final seconds = padded.substring(4, 6);
    return '${hours}h ${minutes}m ${seconds}s';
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
        : _formatRawInputWordDuration(_inputDigits);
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
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 146),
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
                            child: Text(
                              topDurationText,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: titleColor,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'monospace',
                              ),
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
                            key: const ValueKey('numpad-area'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: _TimerNumpad(
                              onTapDigit: _appendInput,
                              onDelete: _deleteInput,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          FocusModeBarAnchor(
            child: AnimatedBuilder(
              animation: FocusModeStore.instance,
              builder: (context, child) {
                final store = FocusModeStore.instance;
                return FocusModeBar(
                  enabled: store.enabled,
                  blockedCount: store.blockedCount,
                  strictMode: store.strictMode,
                  useDoNotDisturb: store.useDoNotDisturb,
                  locked: _hasStarted,
                  onToggle: store.setEnabled,
                  onSettings: _openFocusModeSettings,
                );
              },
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red.shade600,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: onStopKeepOpen,
          icon: const Icon(Icons.stop_circle_outlined),
          label: Text(
            hasLinkedTask
                ? 'Stop (Keep Task Open) - 60% Reward'
                : 'Stop (Keep Session Open) - 60% Reward',
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: onStopComplete,
          icon: const Icon(Icons.check_circle_outline),
          label: Text(
            hasLinkedTask
                ? 'Stop & Complete Task - 80% Reward'
                : 'Stop & Complete Session - 80% Reward',
          ),
        ),
      ],
    );
  }
}

class _TimerNumpad extends StatelessWidget {
  const _TimerNumpad({required this.onTapDigit, required this.onDelete});

  final ValueChanged<String> onTapDigit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget key(String text) {
      return FilledButton.tonal(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            fontFamily: 'monospace',
          ),
        ),
        onPressed: () => onTapDigit(text),
        child: Text(text),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: key('1')),
            const SizedBox(width: 8),
            Expanded(child: key('2')),
            const SizedBox(width: 8),
            Expanded(child: key('3')),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: key('4')),
            const SizedBox(width: 8),
            Expanded(child: key('5')),
            const SizedBox(width: 8),
            Expanded(child: key('6')),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: key('7')),
            const SizedBox(width: 8),
            Expanded(child: key('8')),
            const SizedBox(width: 8),
            Expanded(child: key('9')),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: key('00')),
            const SizedBox(width: 8),
            Expanded(child: key('0')),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onDelete,
                child: const Icon(Icons.backspace_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
