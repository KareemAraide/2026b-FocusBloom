import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../data/profile_stats_service.dart';

class ProfileSummaryCard extends StatelessWidget {
  const ProfileSummaryCard({
    super.key,
    required this.title,
    required this.email,
    required this.progress,
    required this.isLoading,
    required this.hasError,
    this.displayName,
    this.trailingText,
    this.skinPackageId,
    this.avatarState,
  });

  final String title;
  final String email;
  final ProfileLevelProgress? progress;
  final bool isLoading;
  final bool hasError;
  final String? displayName;
  final String? trailingText;
  final String? skinPackageId;
  final AvatarVisualState? avatarState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final levelText = hasError
        ? 'Could not load level'
        : isLoading
        ? 'Level'
        : 'Level ${progress!.level}';
    final xpText = hasError
        ? ''
        : isLoading
        ? 'Loading...'
        : '${progress!.xpIntoLevel} / ${progress!.xpForNextLevel} XP';
    final progressValue = hasError || isLoading
        ? null
        : progress!.progressFraction;
    final name = displayName?.trim();
    final primaryLabel = name == null || name.isEmpty ? email : name;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.military_tech_outlined, color: colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasError ? levelText : title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  trailingText ?? xpText,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              minHeight: 8,
              borderRadius: BorderRadius.circular(999),
              value: progressValue,
            ),
            const SizedBox(height: 22),
            Center(
              child: HomeAvatar(
                size: 104,
                animateMotion: false,
                animateStateSwap: false,
                skinPackageId: skinPackageId,
                stateOverride: avatarState,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              primaryLabel,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (primaryLabel != email) ...[
              const SizedBox(height: 4),
              Text(
                email,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ProfileBalanceCard extends StatelessWidget {
  const ProfileBalanceCard({
    super.key,
    required this.lifeValue,
    required this.goldValue,
  });

  final String? lifeValue;
  final String? goldValue;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final metrics = <Widget>[
      if (lifeValue != null)
        ProfileBalanceMetric(
          icon: Icons.favorite_rounded,
          iconColor: colorScheme.error,
          label: 'Life',
          value: lifeValue!,
        ),
      if (goldValue != null)
        ProfileBalanceMetric(
          icon: Icons.monetization_on_outlined,
          iconColor: colorScheme.primary,
          label: 'Gold',
          value: goldValue!,
        ),
    ];
    if (metrics.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(child: metrics.first),
            if (metrics.length > 1) ...[
              SizedBox(
                height: 46,
                child: VerticalDivider(color: colorScheme.outlineVariant),
              ),
              Expanded(child: metrics.last),
            ],
          ],
        ),
      ),
    );
  }
}

class ProfileBalanceMetric extends StatelessWidget {
  const ProfileBalanceMetric({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: iconColor),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ProfileOwnedSkinsCard extends StatelessWidget {
  const ProfileOwnedSkinsCard({
    super.key,
    required this.selectedSkinPackageId,
    required this.ownedSkinPackageIds,
    this.onTap,
  });

  final String selectedSkinPackageId;
  final Iterable<String> ownedSkinPackageIds;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalizedSelectedSkinPackageId =
        AvatarAssetCatalog.normalizedSkinPackageId(selectedSkinPackageId);
    final selectedName = AvatarShopCatalog.skinPackageName(
      normalizedSelectedSkinPackageId,
    );
    final ownedCount = ownedSkinPackageIds
        .map(AvatarAssetCatalog.normalizedSkinPackageId)
        .toSet()
        .length;

    return Card(
      child: ListTile(
        leading: const Icon(Icons.account_circle_outlined),
        title: const Text('Owned Skins'),
        subtitle: Text(
          '$selectedName equipped - $ownedCount owned',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        onTap: ownedCount == 0 ? null : onTap,
      ),
    );
  }
}

class ProfileInfoCard extends StatelessWidget {
  const ProfileInfoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(value),
        subtitleTextStyle: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
