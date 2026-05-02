class TimerLaunchRequest {
  const TimerLaunchRequest({
    this.taskId,
    this.taskTitle,
    required this.totalSeconds,
    required this.startImmediately,
    required this.focusModeEnabled,
  });

  final String? taskId;
  final String? taskTitle;
  final int totalSeconds;
  final bool startImmediately;
  final bool focusModeEnabled;
}
