import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/focus_task.dart';

class TaskNotificationService {
  TaskNotificationService._();

  static final TaskNotificationService instance = TaskNotificationService._();

  static const String _channelId = 'focusbloom_task_start';
  static const String _channelName = 'Task Start Alerts';
  static const String _channelDescription =
      'Notifies when a scheduled task should start.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _taskSub;
  String? _activeUid;
  bool _initialized = false;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  Future<void> ensureAndStartForUser(String? uid) async {
    if (uid == null || uid.isEmpty) {
      await stop();
      return;
    }

    await _ensureInitialized();
    if (_activeUid == uid && _taskSub != null) {
      await resyncForCurrentUser();
      return;
    }

    await stop();
    _activeUid = uid;
    _taskSub = _users.doc(uid).collection('tasks').snapshots().listen((snap) {
      final tasks = snap.docs.map(FocusTask.fromDoc).toList(growable: false);
      unawaited(_rescheduleForTasks(tasks));
    });

    await resyncForCurrentUser();
  }

  Future<void> resyncForCurrentUser() async {
    final uid = _activeUid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    await _ensureInitialized();
    final snapshot = await _users.doc(uid).collection('tasks').get();
    final tasks = snapshot.docs.map(FocusTask.fromDoc).toList(growable: false);
    await _rescheduleForTasks(tasks);
  }

  Future<void> stop() async {
    await _taskSub?.cancel();
    _taskSub = null;
    _activeUid = null;
    if (_initialized) {
      await _plugin.cancelAll();
    }
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      final zoneName = await FlutterTimezone.getLocalTimezone();
      final location = tz.getLocation(zoneName);
      tz.setLocalLocation(location);
    } catch (_) {
      // Keep default tz.local fallback.
    }

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(settings: settings);

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();

    _initialized = true;
  }

  Future<void> _rescheduleForTasks(List<FocusTask> tasks) async {
    await _plugin.cancelAll();

    final now = DateTime.now();
    for (final task in tasks) {
      if (task.completed) continue;
      if (!task.startAt.isAfter(now)) continue;

      final scheduledDate = tz.TZDateTime.from(task.startAt, tz.local);
      await _plugin.zonedSchedule(
        id: _stableNotificationId(task),
        title:
            'Start now: ${task.title.trim().isEmpty ? 'Task' : task.title.trim()}',
        body: 'It is time to start your task.',
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  int _stableNotificationId(FocusTask task) {
    final base = '${task.id}_${task.startAt.millisecondsSinceEpoch}';
    var hash = 17;
    for (final codeUnit in base.codeUnits) {
      hash = 37 * hash + codeUnit;
    }
    return hash & 0x7fffffff;
  }
}
