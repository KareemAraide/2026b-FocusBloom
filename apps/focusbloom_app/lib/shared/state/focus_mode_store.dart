import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app_settings_store.dart';
import '../platform/focus_mode_platform_service.dart';

enum FocusRingerMode { keepCurrent, normal, vibrate, silent }

extension FocusRingerModeX on FocusRingerMode {
  String get label => switch (this) {
    FocusRingerMode.keepCurrent => 'Keep current',
    FocusRingerMode.normal => 'Normal',
    FocusRingerMode.vibrate => 'Vibrate',
    FocusRingerMode.silent => 'Silent',
  };

  String get platformValue => switch (this) {
    FocusRingerMode.keepCurrent => 'keep',
    FocusRingerMode.normal => 'normal',
    FocusRingerMode.vibrate => 'vibrate',
    FocusRingerMode.silent => 'silent',
  };

  static FocusRingerMode fromPlatformValue(String? value) {
    return switch (value) {
      'normal' => FocusRingerMode.normal,
      'vibrate' => FocusRingerMode.vibrate,
      'silent' => FocusRingerMode.silent,
      _ => FocusRingerMode.keepCurrent,
    };
  }
}

class FocusModeReadiness {
  const FocusModeReadiness({
    required this.ready,
    required this.missingDoNotDisturbPermission,
    required this.missingAppBlockingPermission,
  });

  final bool ready;
  final bool missingDoNotDisturbPermission;
  final bool missingAppBlockingPermission;
}

class FocusModeStore extends ChangeNotifier with WidgetsBindingObserver {
  FocusModeStore._() {
    WidgetsBinding.instance.addObserver(this);
    AppSettingsStore.instance.addListener(_onAppSettingsChanged);
  }

  static final FocusModeStore instance = FocusModeStore._();

  bool _enabled = false;
  bool _strictMode = false;
  bool _useDoNotDisturb = false;
  FocusRingerMode _targetRingerMode = FocusRingerMode.keepCurrent;
  Set<String> _blockedApps = <String>{};
  List<FocusModeAppInfo> _availableApps = const <FocusModeAppInfo>[];
  bool _hasDoNotDisturbPermission = false;
  bool _hasAppBlockingPermission = false;
  FocusRingerMode _currentDeviceRingerMode = FocusRingerMode.normal;
  bool _sessionActive = false;
  FocusRingerMode? _ringerModeBeforeSession;
  bool? _dndBeforeSession;
  String? _lastApplyError;
  Timer? _policyGuardTimer;
  bool _enforceInProgress = false;
  bool _applyingSettingsDefaults = false;

  bool get enabled => _enabled;
  bool get strictMode => _strictMode;
  bool get useDoNotDisturb => _useDoNotDisturb;
  FocusRingerMode get targetRingerMode => _targetRingerMode;
  Set<String> get blockedApps => <String>{..._blockedApps};
  int get blockedCount => _blockedApps.length;
  List<FocusModeAppInfo> get availableApps =>
      List<FocusModeAppInfo>.unmodifiable(_availableApps);
  bool get hasDoNotDisturbPermission => _hasDoNotDisturbPermission;
  bool get hasAppBlockingPermission => _hasAppBlockingPermission;
  FocusRingerMode get currentDeviceRingerMode => _currentDeviceRingerMode;
  bool get sessionActive => _sessionActive;
  String? get lastApplyError => _lastApplyError;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshDeviceState(includeAvailableApps: false));
      if (_sessionActive) {
        unawaited(_enforceSessionPolicy());
      }
    }
  }

  @override
  void dispose() {
    AppSettingsStore.instance.removeListener(_onAppSettingsChanged);
    WidgetsBinding.instance.removeObserver(this);
    _stopPolicyGuard();
    super.dispose();
  }

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    if (!_enabled) {
      _sessionActive = false;
      _stopPolicyGuard();
    }
    notifyListeners();
  }

  void setStrictMode(bool value) {
    if (_strictMode == value) return;
    _strictMode = value;
    notifyListeners();
  }

  void setUseDoNotDisturb(bool value) {
    if (_useDoNotDisturb == value) return;
    _useDoNotDisturb = value;
    notifyListeners();
  }

  void setTargetRingerMode(FocusRingerMode value) {
    if (_targetRingerMode == value) return;
    _targetRingerMode = value;
    notifyListeners();
  }

  void setBlockedApps(Set<String> apps) {
    _blockedApps = <String>{...apps};
    notifyListeners();
  }

  Future<void> refreshDeviceState({bool includeAvailableApps = true}) async {
    final previousDnd = _hasDoNotDisturbPermission;
    final previousBlock = _hasAppBlockingPermission;
    final previousMode = _currentDeviceRingerMode;
    final previousAvailableIds = _availableApps.map((item) => item.id).toSet();
    final previousBlockedIds = Set<String>.from(_blockedApps);
    _hasDoNotDisturbPermission = await FocusModePlatformService.instance
        .hasDoNotDisturbPermission();
    _hasAppBlockingPermission = await FocusModePlatformService.instance
        .hasAppBlockingPermission();
    _currentDeviceRingerMode = FocusRingerModeX.fromPlatformValue(
      await FocusModePlatformService.instance.getRingerMode(),
    );
    if (includeAvailableApps) {
      await refreshAvailableApps(notify: false);
    }
    final currentAvailableIds = _availableApps.map((item) => item.id).toSet();
    final availableChanged =
        previousAvailableIds.length != currentAvailableIds.length ||
        !previousAvailableIds.containsAll(currentAvailableIds);
    final blockedChanged =
        previousBlockedIds.length != _blockedApps.length ||
        !previousBlockedIds.containsAll(_blockedApps);
    if (previousDnd != _hasDoNotDisturbPermission ||
        previousBlock != _hasAppBlockingPermission ||
        previousMode != _currentDeviceRingerMode ||
        availableChanged ||
        blockedChanged) {
      if (_strictMode && !_hasAppBlockingPermission) {
        _strictMode = false;
      }
      notifyListeners();
    }
  }

  Future<void> applyDefaultsFromUserSettings() async {
    if (_applyingSettingsDefaults) return;
    _applyingSettingsDefaults = true;
    try {
      await refreshDeviceState(includeAvailableApps: true);
      final settings = AppSettingsStore.instance.settings;
      final desiredBlocked = settings.defaultFocusModeBlockedApps
          .where((id) => id.trim().isNotEmpty)
          .toSet();
      final allowedBlocked = _hasAppBlockingPermission
          ? desiredBlocked
          : <String>{};
      final desiredDnd =
          settings.defaultFocusModeUseDoNotDisturb && _hasDoNotDisturbPermission;
      final desiredStrict =
          settings.defaultFocusModeStrictMode && _hasAppBlockingPermission;
      // Keep "Focus Mode enabled" as the user's saved default.
      // Only downgrade unsupported sub-options based on current permissions.
      final desiredEnabled = settings.defaultFocusModeEnabled;

      if (_sessionActive) {
        // Keep current running session settings stable while timer is active.
        return;
      }

      _enabled = desiredEnabled;
      _strictMode = desiredStrict;
      _useDoNotDisturb = desiredDnd;
      _targetRingerMode = FocusRingerModeX.fromPlatformValue(
        settings.defaultFocusModeTargetRingerMode,
      );
      _blockedApps = allowedBlocked;
      notifyListeners();
    } finally {
      _applyingSettingsDefaults = false;
    }
  }

  void _onAppSettingsChanged() {
    unawaited(applyDefaultsFromUserSettings());
  }

  Future<void> refreshAvailableApps({bool notify = true}) async {
    final previousBlockedIds = Set<String>.from(_blockedApps);
    final apps = await FocusModePlatformService.instance.getLaunchableApps();
    final previousIds = _availableApps.map((item) => item.id).toSet();
    final nextIds = apps.map((item) => item.id).toSet();
    _availableApps = apps;
    _blockedApps = _blockedApps.where(nextIds.contains).toSet();
    final availableChanged =
        previousIds.length != nextIds.length ||
        !previousIds.containsAll(nextIds);
    final blockedChanged =
        previousBlockedIds.length != _blockedApps.length ||
        !previousBlockedIds.containsAll(_blockedApps);
    if (notify && (availableChanged || blockedChanged)) {
      notifyListeners();
    }
  }

  Future<FocusModeReadiness> checkReadiness({
    bool assumeEnabled = false,
  }) async {
    await refreshDeviceState(includeAvailableApps: false);
    final isEnabled = assumeEnabled || _enabled;
    final missingDnd =
        isEnabled && _useDoNotDisturb && !_hasDoNotDisturbPermission;
    final missingBlocking =
        isEnabled && _blockedApps.isNotEmpty && !_hasAppBlockingPermission;
    return FocusModeReadiness(
      ready: !missingDnd && !missingBlocking,
      missingDoNotDisturbPermission: missingDnd,
      missingAppBlockingPermission: missingBlocking,
    );
  }

  Future<void> openDoNotDisturbPermissionSettings() {
    return FocusModePlatformService.instance.openDoNotDisturbSettings();
  }

  Future<void> openAppBlockingPermissionSettings() {
    return FocusModePlatformService.instance.openAppBlockingSettings();
  }

  Future<void> beginFocusSession({int? sessionEndEpochMs}) async {
    if (!_enabled) return;
    await refreshDeviceState(includeAvailableApps: false);
    if (!_sessionActive) {
      _sessionActive = true;
      final guardState = await FocusModePlatformService.instance
          .getSessionGuardState();
      final hasActiveStrictGuard =
          guardState != null && guardState.active && guardState.strictMode;
      if (!hasActiveStrictGuard) {
        _ringerModeBeforeSession = _currentDeviceRingerMode;
        if (_hasDoNotDisturbPermission) {
          _dndBeforeSession = await FocusModePlatformService.instance
              .isDoNotDisturbEnabled();
        } else {
          _dndBeforeSession = null;
        }
        await FocusModePlatformService.instance.startSessionGuard(
          strictMode: _strictMode,
          ringerModeBefore: _ringerModeBeforeSession?.platformValue,
          dndBefore: _dndBeforeSession,
          blockedApps: _blockedApps,
          sessionEndEpochMs: sessionEndEpochMs,
        );
      }
    }

    _lastApplyError = null;
    if (_targetRingerMode != FocusRingerMode.keepCurrent &&
        _currentDeviceRingerMode != _targetRingerMode) {
      final success = await FocusModePlatformService.instance.setRingerMode(
        _targetRingerMode.platformValue,
      );
      if (!success) {
        _lastApplyError = 'Could not change ringer mode.';
      }
    }
    if (_useDoNotDisturb && _hasDoNotDisturbPermission) {
      final isDndOn = await FocusModePlatformService.instance
          .isDoNotDisturbEnabled();
      if (!isDndOn) {
        final success = await FocusModePlatformService.instance
            .setDoNotDisturbEnabled(true);
        if (!success) {
          _lastApplyError = 'Could not enable Do Not Disturb.';
        }
      }
    }
    _startPolicyGuard();
    await refreshDeviceState(includeAvailableApps: false);
    notifyListeners();
  }

  Future<void> endFocusSession() async {
    if (!_sessionActive) return;
    _stopPolicyGuard();
    _sessionActive = false;
    await FocusModePlatformService.instance.restoreAndClearSessionGuard();
    _ringerModeBeforeSession = null;
    _dndBeforeSession = null;
    _lastApplyError = null;
    await refreshDeviceState(includeAvailableApps: false);
    notifyListeners();
  }

  void _startPolicyGuard() {
    _policyGuardTimer?.cancel();
    _policyGuardTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_enforceSessionPolicy());
    });
  }

  void _stopPolicyGuard() {
    _policyGuardTimer?.cancel();
    _policyGuardTimer = null;
  }

  Future<void> _enforceSessionPolicy() async {
    if (!_sessionActive || !_enabled || _enforceInProgress) {
      return;
    }
    _enforceInProgress = true;
    try {
      var changed = false;
      var nextError = _lastApplyError;

      if (_targetRingerMode != FocusRingerMode.keepCurrent) {
        final currentMode = FocusRingerModeX.fromPlatformValue(
          await FocusModePlatformService.instance.getRingerMode(),
        );
        if (currentMode != _targetRingerMode) {
          final success = await FocusModePlatformService.instance.setRingerMode(
            _targetRingerMode.platformValue,
          );
          if (!success) {
            nextError = 'Could not change ringer mode.';
          } else {
            changed = true;
            if (nextError == 'Could not change ringer mode.') {
              nextError = null;
            }
          }
        }
      }

      if (_useDoNotDisturb && _hasDoNotDisturbPermission) {
        final isDndOn = await FocusModePlatformService.instance
            .isDoNotDisturbEnabled();
        if (!isDndOn) {
          final success = await FocusModePlatformService.instance
              .setDoNotDisturbEnabled(true);
          if (!success) {
            nextError = 'Could not enable Do Not Disturb.';
          } else {
            changed = true;
            if (nextError == 'Could not enable Do Not Disturb.') {
              nextError = null;
            }
          }
        }
      }

      _lastApplyError = nextError;
      if (changed) {
        await refreshDeviceState(includeAvailableApps: false);
      }
    } finally {
      _enforceInProgress = false;
    }
  }
}
