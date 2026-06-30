import 'package:flutter/material.dart';

import '../../avatar/avatar_asset_catalog.dart';

class AvatarSquareTile extends StatelessWidget {
  const AvatarSquareTile({
    super.key,
    required this.title,
    required this.skinPackageId,
    required this.state,
    required this.onTap,
    this.footerText,
    this.selected = false,
    this.enabled = true,
  });

  final String title;
  final String skinPackageId;
  final AvatarVisualState state;
  final VoidCallback onTap;
  final String? footerText;
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final path = AvatarAssetCatalog.pathFor(
      skinPackageId: skinPackageId,
      state: state,
    );

    final borderColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;

    final borderWidth = selected ? 2.2 : 1.1;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                theme.colorScheme.surfaceContainerHighest,
                theme.colorScheme.surfaceContainer,
              ],
            ),
            border: Border.all(color: borderColor, width: borderWidth),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.shadow.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final side = (constraints.maxHeight * 0.95).clamp(
                        96.0,
                        124.0,
                      );
                      return Center(
                        child: Container(
                          width: side,
                          height: side,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.surface,
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                              width: 1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Image.asset(path, fit: BoxFit.contain),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (footerText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    footerText!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AvatarStatePreviewColumn extends StatelessWidget {
  const AvatarStatePreviewColumn({super.key, required this.skinPackageId});

  final String skinPackageId;

  Widget _statePreview(
    BuildContext context, {
    required String label,
    required AvatarVisualState state,
  }) {
    final theme = Theme.of(context);
    final path = AvatarAssetCatalog.pathFor(
      skinPackageId: skinPackageId,
      state: state,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSide = (constraints.maxWidth * 0.56).clamp(150.0, 230.0);
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.55,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: imageSide,
                height: imageSide,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.surface,
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Image.asset(path, fit: BoxFit.contain),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.idle),
          state: AvatarVisualState.idle,
        ),
        const SizedBox(height: 12),
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.focused),
          state: AvatarVisualState.focused,
        ),
        const SizedBox(height: 12),
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.celebrating),
          state: AvatarVisualState.celebrating,
        ),
        const SizedBox(height: 12),
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.sad),
          state: AvatarVisualState.sad,
        ),
      ],
    );
  }
}

class AvatarStatePreviewStack extends StatelessWidget {
  const AvatarStatePreviewStack({super.key, required this.skinPackageId});

  final String skinPackageId;

  Widget _card(
    BuildContext context, {
    required String label,
    required AvatarVisualState state,
  }) {
    final theme = Theme.of(context);
    final previewPath = AvatarAssetCatalog.pathFor(
      skinPackageId: skinPackageId,
      state: state,
    );

    return Align(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: theme.colorScheme.surfaceContainerHighest,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$label Preview',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: 154,
                height: 154,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.surface,
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Image.asset(previewPath, fit: BoxFit.contain),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _card(context, label: 'Idle', state: AvatarVisualState.idle),
        const SizedBox(height: 10),
        _card(context, label: 'Focused', state: AvatarVisualState.focused),
        const SizedBox(height: 10),
        _card(
          context,
          label: 'Celebrating',
          state: AvatarVisualState.celebrating,
        ),
        const SizedBox(height: 10),
        _card(context, label: 'Sad', state: AvatarVisualState.sad),
      ],
    );
  }
}

String formatGoldShort(num value) {
  final intValue = value.round();
  final negative = intValue < 0;
  final digits = intValue.abs().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return negative ? '-$grouped' : grouped;
}
