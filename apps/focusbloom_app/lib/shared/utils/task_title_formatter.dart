String formatTaskTitle(String rawTitle) {
  final trimmed = rawTitle.trim();
  if (trimmed.isEmpty) {
    return '(Untitled task)';
  }
  return trimmed;
}
