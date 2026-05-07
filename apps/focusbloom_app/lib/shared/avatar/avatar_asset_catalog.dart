enum AvatarVisualState { idle, focused, celebrating }

class AvatarAssetCatalog {
  AvatarAssetCatalog._();

  static const String defaultAvatarId = 'luffy';
  static const String defaultVariant = 'default';

  static String pathFor({
    String avatarId = defaultAvatarId,
    AvatarVisualState state = AvatarVisualState.idle,
    String variant = defaultVariant,
  }) {
    final stateFolder = switch (state) {
      AvatarVisualState.idle => 'idle',
      AvatarVisualState.focused => 'focused',
      AvatarVisualState.celebrating => 'celebrating',
    };
    return 'assets/avatars/$avatarId/$stateFolder/$variant.png';
  }
}

