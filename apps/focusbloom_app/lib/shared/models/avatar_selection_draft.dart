class AvatarSelectionDraft {
  const AvatarSelectionDraft({required this.avatarId});

  final String avatarId;

  AvatarSelectionDraft copyWith({String? avatarId}) {
    return AvatarSelectionDraft(avatarId: avatarId ?? this.avatarId);
  }
}
