class AvatarSelectionDraft {
  const AvatarSelectionDraft({
    required this.avatarId,
    required this.idleVariant,
    required this.focusedVariant,
    required this.celebratingVariant,
  });

  final String avatarId;
  final String idleVariant;
  final String focusedVariant;
  final String celebratingVariant;

  AvatarSelectionDraft copyWith({
    String? avatarId,
    String? idleVariant,
    String? focusedVariant,
    String? celebratingVariant,
  }) {
    return AvatarSelectionDraft(
      avatarId: avatarId ?? this.avatarId,
      idleVariant: idleVariant ?? this.idleVariant,
      focusedVariant: focusedVariant ?? this.focusedVariant,
      celebratingVariant: celebratingVariant ?? this.celebratingVariant,
    );
  }
}
