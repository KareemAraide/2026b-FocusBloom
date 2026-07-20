import 'package:flutter/material.dart';

import '../../../shared/models/focus_task.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../data/shared_session_timer_service.dart';
import '../models/shared_session_lobby_request.dart';
import '../models/shared_session_timer.dart';

Future<void> openFocusForTask(BuildContext context, FocusTask task) async {
  final focusStore = FocusModeStore.instance;
  if (!task.isSharedSessionTask) {
    await Navigator.of(context).pushNamed(
      AppRoutes.timer,
      arguments: TimerLaunchRequest(
        taskId: task.id,
        taskTitle: task.title,
        totalSeconds: task.workTimeSeconds,
        startImmediately: true,
        focusModeEnabled: focusStore.enabled,
        focusModeStrictMode: focusStore.strictMode,
        focusModeUseDoNotDisturb: focusStore.useDoNotDisturb,
        focusModeTargetRingerMode: focusStore.targetRingerMode.platformValue,
        focusModeBlockedApps: focusStore.blockedApps,
      ),
    );
    return;
  }

  SharedSessionTimerSnapshot? session;
  try {
    session = await SharedSessionTimerService.instance.getSessionForTask(task);
  } catch (_) {
    session = null;
  }
  if (!context.mounted) return;

  if (session == null || session.status == SharedSessionTimerStatus.lobby) {
    await Navigator.of(context).pushNamed(
      AppRoutes.sharedSessionLobby,
      arguments: SharedSessionLobbyRequest(taskId: task.id),
    );
    return;
  }

  if (session.status == SharedSessionTimerStatus.running ||
      session.status == SharedSessionTimerStatus.paused) {
    await Navigator.of(context).pushNamed(
      AppRoutes.timer,
      arguments: TimerLaunchRequest(
        taskId: _taskIdForCurrentTask(task, session),
        taskTitle: session.title,
        sharedSessionId: session.sessionId,
        sharedTimer: true,
        totalSeconds: session.totalSeconds,
        startImmediately: true,
        focusModeEnabled: focusStore.enabled,
        focusModeStrictMode: focusStore.strictMode,
        focusModeUseDoNotDisturb: focusStore.useDoNotDisturb,
        focusModeTargetRingerMode: focusStore.targetRingerMode.platformValue,
        focusModeBlockedApps: focusStore.blockedApps,
      ),
    );
    return;
  }

  await Navigator.of(context).pushNamed(
    AppRoutes.sharedSessionLobby,
    arguments: SharedSessionLobbyRequest(taskId: task.id),
  );
}

String _taskIdForCurrentTask(
  FocusTask task,
  SharedSessionTimerSnapshot session,
) {
  for (final member in session.members) {
    if (member.taskId == task.id) return member.taskId;
  }
  if (session.ownerTaskId == task.id) return session.ownerTaskId;
  return task.id;
}
