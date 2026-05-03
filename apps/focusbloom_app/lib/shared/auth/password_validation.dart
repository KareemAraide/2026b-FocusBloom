String? validatePassword(
  String? value, {
  bool requireMinLength = true,
}) {
  if (value == null || value.isEmpty) {
    return 'Password is required';
  }
  if (requireMinLength && value.length < 6) {
    return 'Password must be at least 6 characters';
  }
  return null;
}
