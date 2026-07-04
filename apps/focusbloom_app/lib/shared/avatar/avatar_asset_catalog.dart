enum AvatarVisualState { idle, focused, celebrating, sad }

class AvatarAssetCatalog {
  AvatarAssetCatalog._();

  static const String defaultSkinPackageId = 'orion';
  static const List<String> skinPackageIds = <String>[
    'orion',
    'project_orion',
    'moon_bunny',
    'kairo',
  ];
  static const String _orionCharacterFolder = 'orion';

  static const Map<String, String> _skinFoldersByPackage = <String, String>{
    'orion': 'default',
    'project_orion': 'project_orion',
    'moon_bunny': 'moon_bunny',
    'kairo': 'kairo',
  };

  static bool hasSkinPackage(String skinPackageId) {
    return _skinFoldersByPackage.containsKey(skinPackageId);
  }

  static String normalizedSkinPackageId(String skinPackageId) {
    final trimmed = skinPackageId.trim();
    if (trimmed.isEmpty || !hasSkinPackage(trimmed)) {
      return defaultSkinPackageId;
    }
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

  static String skinFolder(String skinPackageId) {
    final resolvedPackage = normalizedSkinPackageId(skinPackageId);
    return _skinFoldersByPackage[resolvedPackage] ??
        _skinFoldersByPackage[defaultSkinPackageId]!;
  }

  static String pathFor(
    {
    String skinPackageId = defaultSkinPackageId,
    AvatarVisualState state = AvatarVisualState.idle,
  }) {
    final resolvedPackage = normalizedSkinPackageId(skinPackageId);
    return 'assets/avatars/$_orionCharacterFolder/${skinFolder(resolvedPackage)}/${stateFolder(state)}.png';
  }
}
