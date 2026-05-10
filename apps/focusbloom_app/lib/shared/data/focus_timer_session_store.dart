import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class FocusTimerSessionSnapshot {
  const FocusTimerSessionSnapshot({
    required this.endAtEpochMs,
    required this.totalSeconds,
    required this.linkedTaskId,
    required this.linkedTaskTitle,
    required this.focusModeEnabled,
    required this.strictMode,
  });

  final int endAtEpochMs;
  final int totalSeconds;
  final String? linkedTaskId;
  final String? linkedTaskTitle;
  final bool focusModeEnabled;
  final bool strictMode;

  int get remainingSeconds {
    final now = DateTime.now().millisecondsSinceEpoch;
    final remainingMs = endAtEpochMs - now;
    if (remainingMs <= 0) return 0;
    return (remainingMs / 1000).ceil();
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'endAtEpochMs': endAtEpochMs,
      'totalSeconds': totalSeconds,
      'linkedTaskId': linkedTaskId,
      'linkedTaskTitle': linkedTaskTitle,
      'focusModeEnabled': focusModeEnabled,
      'strictMode': strictMode,
    };
  }

  static FocusTimerSessionSnapshot? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final endAtEpochMs = map['endAtEpochMs'];
    final totalSeconds = map['totalSeconds'];
    if (endAtEpochMs is! int || totalSeconds is! int) return null;
    return FocusTimerSessionSnapshot(
      endAtEpochMs: endAtEpochMs,
      totalSeconds: totalSeconds,
      linkedTaskId: map['linkedTaskId'] is String
          ? map['linkedTaskId'] as String
          : null,
      linkedTaskTitle: map['linkedTaskTitle'] is String
          ? map['linkedTaskTitle'] as String
          : null,
      focusModeEnabled: map['focusModeEnabled'] == true,
      strictMode: map['strictMode'] != false,
    );
  }
}

class FocusTimerSessionStore {
  FocusTimerSessionStore._();

  static const String _kSessionKey = 'focus_timer_active_session_v1';
  static final FocusTimerSessionStore instance = FocusTimerSessionStore._();

  Future<void> save(FocusTimerSessionSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSessionKey, jsonEncode(snapshot.toMap()));
  }

  Future<FocusTimerSessionSnapshot?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kSessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return FocusTimerSessionSnapshot.fromMap(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSessionKey);
  }
}
