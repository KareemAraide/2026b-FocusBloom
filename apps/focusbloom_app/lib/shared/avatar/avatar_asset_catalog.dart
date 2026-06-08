enum AvatarVisualState { idle, focused, celebrating }

class AvatarAssetCatalog {
  AvatarAssetCatalog._();

  static const String defaultAvatarId = 'luffy';
  static const String defaultVariant = 'default';
  static const List<String> avatarIds = <String>[
    'luffy',
    'hello_kitty',
    'stitch',
  ];

  static const Map<String, Map<AvatarVisualState, List<String>>>
  _variantsByAvatar = <String, Map<AvatarVisualState, List<String>>>{
    'luffy': <AvatarVisualState, List<String>>{
      AvatarVisualState.idle: <String>['default'],
      AvatarVisualState.focused: <String>['default'],
      AvatarVisualState.celebrating: <String>['default', 'gear5_celebration'],
    },
    'hello_kitty': <AvatarVisualState, List<String>>{
      AvatarVisualState.idle: <String>['default'],
      AvatarVisualState.focused: <String>['default'],
      AvatarVisualState.celebrating: <String>['default'],
    },
    'stitch': <AvatarVisualState, List<String>>{
      AvatarVisualState.idle: <String>['default'],
      AvatarVisualState.focused: <String>['default'],
      AvatarVisualState.celebrating: <String>['default'],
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
    final resolvedVariant = normalizedVariant(
      avatarId: resolvedAvatar,
      state: state,
      variant: variant,
    );
    final stateFolder = switch (state) {
      AvatarVisualState.idle => 'idle',
      AvatarVisualState.focused => 'focused',
      AvatarVisualState.celebrating => 'celebrating',
    };
    return 'assets/avatars/$resolvedAvatar/$stateFolder/$resolvedVariant.png';
  }
}
