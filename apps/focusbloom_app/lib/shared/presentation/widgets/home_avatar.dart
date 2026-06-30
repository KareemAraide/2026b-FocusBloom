import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../avatar/avatar_asset_catalog.dart';
import '../../state/app_settings_store.dart';
import '../../state/avatar_state_store.dart';

class HomeAvatar extends StatefulWidget {
  const HomeAvatar({
    super.key,
    this.size = 112,
    this.showFrame = true,
    this.animateMotion = true,
    this.animateStateSwap = true,
    this.skinPackageId,
    this.stateOverride,
  });

  final double size;
  final bool showFrame;
  final bool animateMotion;
  final bool animateStateSwap;
  final String? skinPackageId;
  final AvatarVisualState? stateOverride;

  @override
  State<HomeAvatar> createState() => _HomeAvatarState();
}

class _HomeAvatarState extends State<HomeAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motionController;
  bool _didPrecache = false;

  @override
  void initState() {
    super.initState();
    _motionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didPrecache) return;
    _didPrecache = true;
    final settings = AppSettingsStore.instance.settings;
    final selectedSkinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      (widget.skinPackageId ?? settings.selectedSkinPackageId).trim(),
    );
    for (final state in AvatarVisualState.values) {
      precacheImage(
        AssetImage(
          AvatarAssetCatalog.pathFor(
            skinPackageId: selectedSkinPackageId,
            state: state,
          ),
        ),
        context,
      );
    }
  }

  @override
  void dispose() {
    _motionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([
        _motionController,
        AvatarStateStore.instance,
        AppSettingsStore.instance,
      ]),
      builder: (context, child) {
        final settings = AppSettingsStore.instance.settings;
        final mood = AvatarStateStore.instance.mood;
        final phase = _motionController.value * 2 * math.pi;
        final visualState = widget.stateOverride ?? _stateFromMood(mood);
        final selectedSkinPackageId =
            AvatarAssetCatalog.normalizedSkinPackageId(
              (widget.skinPackageId ?? settings.selectedSkinPackageId).trim(),
            );

        final yOffset = !widget.animateMotion
            ? 0.0
            : switch (visualState) {
                AvatarVisualState.idle => math.sin(phase) * 2.2,
                AvatarVisualState.focused => math.sin(phase) * 1.6,
                AvatarVisualState.celebrating => math.sin(phase) * 5.2,
                AvatarVisualState.sad => math.sin(phase) * 1.2,
              };

        final scale = !widget.animateMotion
            ? 1.0
            : switch (visualState) {
                AvatarVisualState.idle => 1.0 + (math.sin(phase) * 0.006),
                AvatarVisualState.focused => 1.01 + (math.sin(phase) * 0.008),
                AvatarVisualState.celebrating =>
                  1.05 + (math.sin(phase) * 0.02),
                AvatarVisualState.sad => 0.98 + (math.sin(phase) * 0.004),
              };

        final assetPath = AvatarAssetCatalog.pathFor(
          skinPackageId: selectedSkinPackageId,
          state: visualState,
        );
        final imagePadding = widget.showFrame ? 8.0 : 14.0;

        final avatarImage = Padding(
          padding: EdgeInsets.all(imagePadding),
          child: widget.animateStateSwap
              ? AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(opacity: animation, child: child);
                  },
                  child: Image.asset(
                    assetPath,
                    key: ValueKey<String>(assetPath),
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                )
              : Image.asset(
                  assetPath,
                  key: ValueKey<String>(assetPath),
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
        );

        return Transform.translate(
          offset: Offset(0, yOffset),
          child: Transform.scale(
            scale: scale,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: DecoratedBox(
                decoration: widget.showFrame
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            theme.colorScheme.surfaceContainerHigh,
                            theme.colorScheme.surfaceContainer,
                          ],
                        ),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                          width: 1.6,
                        ),
                      )
                    : const BoxDecoration(shape: BoxShape.circle),
                child: widget.showFrame
                    ? ClipOval(child: avatarImage)
                    : avatarImage,
              ),
            ),
          ),
        );
      },
    );
  }

  AvatarVisualState _stateFromMood(AvatarMood mood) {
    return switch (mood) {
      AvatarMood.idle => AvatarVisualState.idle,
      AvatarMood.focused => AvatarVisualState.focused,
      AvatarMood.happy => AvatarVisualState.celebrating,
      AvatarMood.sad => AvatarVisualState.sad,
    };
  }
}
