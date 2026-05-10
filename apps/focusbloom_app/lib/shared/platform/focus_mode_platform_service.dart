import 'dart:convert';

import 'package:flutter/services.dart';

class FocusModeAppInfo {
  const FocusModeAppInfo({
    required this.id,
    required this.label,
    this.iconBytes,
  });

  final String id;
  final String label;
  final Uint8List? iconBytes;
}

class FocusModeSessionGuardState {
  const FocusModeSessionGuardState({
    required this.active,
    required this.strictMode,
    required this.sessionEndEpochMs,
  });

  final bool active;
  final bool strictMode;
  final int? sessionEndEpochMs;

  bool get hasFutureSession =>
      sessionEndEpochMs != null &&
      sessionEndEpochMs! > DateTime.now().millisecondsSinceEpoch;
}

class FocusModePlatformService {
  FocusModePlatformService._();

  static final FocusModePlatformService instance = FocusModePlatformService._();

  static const MethodChannel _channel = MethodChannel('focusbloom/focus_mode');

  Future<String?> getRingerMode() async {
    return _channel.invokeMethod<String>('getRingerMode');
  }

  Future<bool> setRingerMode(String mode) async {
    final value = await _channel.invokeMethod<bool>(
      'setRingerMode',
      <String, dynamic>{'mode': mode},
    );
    return value ?? false;
  }

  Future<bool> hasDoNotDisturbPermission() async {
    final value = await _channel.invokeMethod<bool>(
      'hasDoNotDisturbPermission',
    );
    return value ?? false;
  }

  Future<bool> isDoNotDisturbEnabled() async {
    final value = await _channel.invokeMethod<bool>('isDoNotDisturbEnabled');
    return value ?? false;
  }

  Future<bool> setDoNotDisturbEnabled(bool enabled) async {
    final value = await _channel.invokeMethod<bool>(
      'setDoNotDisturbEnabled',
      <String, dynamic>{'enabled': enabled},
    );
    return value ?? false;
  }

  Future<void> openDoNotDisturbSettings() async {
    await _channel.invokeMethod<void>('openDoNotDisturbSettings');
  }

  Future<bool> hasAppBlockingPermission() async {
    final value = await _channel.invokeMethod<bool>('hasAppBlockingPermission');
    return value ?? false;
  }

  Future<void> openAppBlockingSettings() async {
    await _channel.invokeMethod<void>('openAppBlockingSettings');
  }

  Future<List<FocusModeAppInfo>> getLaunchableApps() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('getLaunchableApps');
    if (raw == null || raw.isEmpty) return const <FocusModeAppInfo>[];
    final result = <FocusModeAppInfo>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final id = item['id'];
      final label = item['label'];
      final iconBase64 = item['iconBase64'];
      if (id is! String || label is! String) continue;
      final trimmedId = id.trim();
      final trimmedLabel = label.trim();
      if (trimmedId.isEmpty || trimmedLabel.isEmpty) continue;
      Uint8List? iconBytes;
      if (iconBase64 is String && iconBase64.trim().isNotEmpty) {
        try {
          iconBytes = base64Decode(iconBase64);
        } catch (_) {
          iconBytes = null;
        }
      }
      result.add(
        FocusModeAppInfo(
          id: trimmedId,
          label: trimmedLabel,
          iconBytes: iconBytes,
        ),
      );
    }
    return result;
  }

  Future<void> startSessionGuard({
    required bool strictMode,
    String? ringerModeBefore,
    bool? dndBefore,
    Set<String> blockedApps = const <String>{},
    int? sessionEndEpochMs,
  }) async {
    await _channel.invokeMethod<void>(
      'startSessionGuard',
      <String, dynamic>{
        'strictMode': strictMode,
        'ringerModeBefore': ringerModeBefore,
        'dndBefore': dndBefore,
        'blockedApps': blockedApps.toList(growable: false),
        'sessionEndEpochMs': sessionEndEpochMs,
      },
    );
  }

  Future<void> clearSessionGuard() async {
    await _channel.invokeMethod<void>('clearSessionGuard');
  }

  Future<void> restoreAndClearSessionGuard() async {
    await _channel.invokeMethod<void>('restoreAndClearSessionGuard');
  }

  Future<FocusModeSessionGuardState?> getSessionGuardState() async {
    final raw = await _channel.invokeMethod<dynamic>('getSessionGuardState');
    if (raw is! Map) return null;
    final active = raw['active'] == true;
    final strictMode = raw['strictMode'] == true;
    final endRaw = raw['sessionEndEpochMs'];
    final sessionEndEpochMs = endRaw is int
        ? endRaw
        : (endRaw is num ? endRaw.toInt() : null);
    return FocusModeSessionGuardState(
      active: active,
      strictMode: strictMode,
      sessionEndEpochMs: sessionEndEpochMs,
    );
  }
}
