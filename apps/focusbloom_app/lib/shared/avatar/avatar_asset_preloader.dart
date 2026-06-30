import 'dart:async';

import 'package:flutter/material.dart';

import '../state/app_settings_store.dart';
import 'avatar_asset_catalog.dart';

class AvatarAssetPreloader {
  AvatarAssetPreloader._();

  static final AvatarAssetPreloader instance = AvatarAssetPreloader._();

  final Set<String> _warmedSkinPackageIds = <String>{};
  String? _activeSkinPackageId;
  Future<void>? _activeWarmup;

  Future<void> preloadSelectedSkinPackage(BuildContext context) {
    final selectedSkinPackageId =
        AppSettingsStore.instance.settings.selectedSkinPackageId;
    return preloadSkinPackage(context, skinPackageId: selectedSkinPackageId);
  }

  Future<void> preloadSkinPackage(
    BuildContext context, {
    required String skinPackageId,
    Duration minimumDuration = const Duration(milliseconds: 450),
  }) {
    final normalizedSkinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      skinPackageId,
    );
    if (_warmedSkinPackageIds.contains(normalizedSkinPackageId)) {
      return Future<void>.value();
    }
    if (_activeSkinPackageId == normalizedSkinPackageId &&
        _activeWarmup != null) {
      return _activeWarmup!;
    }

    final warmup = _preloadSkinPackage(
      context,
      skinPackageId: normalizedSkinPackageId,
      minimumDuration: minimumDuration,
    );
    _activeSkinPackageId = normalizedSkinPackageId;
    _activeWarmup = warmup;
    unawaited(
      warmup.whenComplete(() {
        if (_activeSkinPackageId == normalizedSkinPackageId) {
          _activeSkinPackageId = null;
          _activeWarmup = null;
        }
      }),
    );
    return warmup;
  }

  Future<void> _preloadSkinPackage(
    BuildContext context, {
    required String skinPackageId,
    required Duration minimumDuration,
  }) async {
    final startedAt = DateTime.now();
    try {
      await Future.wait<void>(
        AvatarVisualState.values.map((state) {
          return precacheImage(
            AssetImage(
              AvatarAssetCatalog.pathFor(
                skinPackageId: skinPackageId,
                state: state,
              ),
            ),
            context,
          );
        }),
      );
      _warmedSkinPackageIds.add(skinPackageId);
    } catch (_) {
      // Asset warmup should never block the app from opening.
    }

    final elapsed = DateTime.now().difference(startedAt);
    final remaining = minimumDuration - elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
  }
}
