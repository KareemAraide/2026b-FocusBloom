class TimerLaunchRequest {
  const TimerLaunchRequest({
    this.taskId,
    this.taskTitle,
    this.sharedSessionId,
    this.sharedTimer = false,
    required this.totalSeconds,
    required this.startImmediately,
    required this.focusModeEnabled,
  });

  final String? taskId;
  final String? taskTitle;
  final String? sharedSessionId;
  final bool sharedTimer;
  final int totalSeconds;
  final bool startImmediately;
  final bool focusModeEnabled;
}
