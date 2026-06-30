import 'package:flutter/material.dart';

import '../../avatar/avatar_asset_catalog.dart';
import '../../avatar/avatar_shop_catalog.dart';

class AvatarSquareTile extends StatelessWidget {
  const AvatarSquareTile({
    super.key,
    required this.title,
    required this.avatarId,
    required this.state,
    required this.variant,
    required this.onTap,
    this.footerText,
    this.selected = false,
    this.enabled = true,
  });

  final String title;
  final String avatarId;
  final AvatarVisualState state;
  final String variant;
  final VoidCallback onTap;
  final String? footerText;
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final path = AvatarAssetCatalog.pathFor(
      avatarId: avatarId,
      state: state,
      variant: variant,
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
  const AvatarStatePreviewColumn({
    super.key,
    required this.avatarId,
    required this.idleVariant,
    required this.focusedVariant,
    required this.celebratingVariant,
    required this.sadVariant,
  });

  final String avatarId;
  final String idleVariant;
  final String focusedVariant;
  final String celebratingVariant;
  final String sadVariant;

  Widget _statePreview(
    BuildContext context, {
    required String label,
    required AvatarVisualState state,
    required String variant,
  }) {
    final theme = Theme.of(context);
    final path = AvatarAssetCatalog.pathFor(
      avatarId: avatarId,
      state: state,
      variant: variant,
    );
    final variantLabel = AvatarShopCatalog.variantLabel(
      avatarId: avatarId,
      state: state,
      variant: variant,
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
              const SizedBox(height: 2),
              Text(
                variantLabel,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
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
          variant: idleVariant,
        ),
        const SizedBox(height: 12),
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.focused),
          state: AvatarVisualState.focused,
          variant: focusedVariant,
        ),
        const SizedBox(height: 12),
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.celebrating),
          state: AvatarVisualState.celebrating,
          variant: celebratingVariant,
        ),
        const SizedBox(height: 12),
        _statePreview(
          context,
          label: AvatarAssetCatalog.stateLabel(AvatarVisualState.sad),
          state: AvatarVisualState.sad,
          variant: sadVariant,
        ),
      ],
    );
  }
}

class AvatarStatePreviewStack extends StatelessWidget {
  const AvatarStatePreviewStack({
    super.key,
    required this.avatarId,
    required this.idleVariant,
    required this.focusedVariant,
    required this.celebratingVariant,
    required this.sadVariant,
  });

  final String avatarId;
  final String idleVariant;
  final String focusedVariant;
  final String celebratingVariant;
  final String sadVariant;

  Widget _card(
    BuildContext context, {
    required String label,
    required AvatarVisualState state,
    required String variant,
  }) {
    final theme = Theme.of(context);
    final previewPath = AvatarAssetCatalog.pathFor(
      avatarId: avatarId,
      state: state,
      variant: variant,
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
        _card(
          context,
          label: 'Idle',
          state: AvatarVisualState.idle,
          variant: idleVariant,
        ),
        const SizedBox(height: 10),
        _card(
          context,
          label: 'Focused',
          state: AvatarVisualState.focused,
          variant: focusedVariant,
        ),
        const SizedBox(height: 10),
        _card(
          context,
          label: 'Celebrating',
          state: AvatarVisualState.celebrating,
          variant: celebratingVariant,
        ),
        const SizedBox(height: 10),
        _card(
          context,
          label: 'Sad',
          state: AvatarVisualState.sad,
          variant: sadVariant,
        ),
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
