enum AvatarVisualState { idle, focused, celebrating, sad }

class AvatarAssetCatalog {
  AvatarAssetCatalog._();

  static const String defaultAvatarId = 'orion';
  static const String defaultVariant = 'default';
  static const List<String> avatarIds = <String>['orion', 'project_orion'];
  static const String _orionCharacterFolder = 'orion';

  static const Map<String, Map<AvatarVisualState, List<String>>>
  _variantsByAvatar = <String, Map<AvatarVisualState, List<String>>>{
    'orion': <AvatarVisualState, List<String>>{
      AvatarVisualState.idle: <String>['default'],
      AvatarVisualState.focused: <String>['default'],
      AvatarVisualState.celebrating: <String>['default'],
      AvatarVisualState.sad: <String>['default'],
    },
    'project_orion': <AvatarVisualState, List<String>>{
      AvatarVisualState.idle: <String>['default'],
      AvatarVisualState.focused: <String>['default'],
      AvatarVisualState.celebrating: <String>['default'],
      AvatarVisualState.sad: <String>['default'],
    },
  };

  static bool hasAvatar(String avatarId) {
    return _variantsByAvatar.containsKey(avatarId);
  }

  static bool hasVariant({
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
  }) {
    final variants = _variantsByAvatar[avatarId]?[state];
    if (variants == null) return false;
    return variants.contains(variant);
  }

  static String normalizedAvatarId(String avatarId) {
    final trimmed = avatarId.trim();
    if (trimmed.isEmpty || !hasAvatar(trimmed)) return defaultAvatarId;
    return trimmed;
  }

  static String stateLabel(AvatarVisualState state) {
    return switch (state) {
      AvatarVisualState.idle => 'Idle',
      AvatarVisualState.focused => 'Focused',
      AvatarVisualState.celebrating => 'Celebrating',
      AvatarVisualState.sad => 'Sad',
    };
  }

  static String stateFolder(AvatarVisualState state) {
    return switch (state) {
      AvatarVisualState.idle => 'idle',
      AvatarVisualState.focused => 'focused',
      AvatarVisualState.celebrating => 'celebrating',
      AvatarVisualState.sad => 'sad',
    };
  }

  static String skinFolder(String avatarId) {
    final resolvedAvatar = normalizedAvatarId(avatarId);
    return switch (resolvedAvatar) {
      defaultAvatarId => defaultVariant,
      'project_orion' => 'project_orion',
      _ => defaultVariant,
    };
  }

  static String normalizedVariant({
    required String avatarId,
    required AvatarVisualState state,
    required String variant,
  }) {
    final trimmed = variant.trim();
    if (trimmed.isEmpty) return defaultVariant;
    if (hasVariant(avatarId: avatarId, state: state, variant: trimmed)) {
      return trimmed;
    }
    return defaultVariant;
  }

  static String pathFor({
    String avatarId = defaultAvatarId,
    AvatarVisualState state = AvatarVisualState.idle,
    String variant = defaultVariant,
  }) {
    final resolvedAvatar = normalizedAvatarId(avatarId);
    return 'assets/avatars/$_orionCharacterFolder/${skinFolder(resolvedAvatar)}/${stateFolder(state)}.png';
  }
}
