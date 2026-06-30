class SkinPackageSelectionDraft {
  const SkinPackageSelectionDraft({required this.skinPackageId});

  final String skinPackageId;

  SkinPackageSelectionDraft copyWith({String? skinPackageId}) {
    return SkinPackageSelectionDraft(
      skinPackageId: skinPackageId ?? this.skinPackageId,
    );
  }
}
