import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_preloader.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/user_settings_service.dart';
import '../../../shared/models/skin_package_selection_draft.dart';
import '../../../shared/state/app_gold_store.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../settings/presentation/owned_skins_screen.dart';
import '../data/profile_stats_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Future<ProfileStats> _statsFuture = ProfileStatsService.instance
      .fetchStats();

  @override
  void initState() {
    super.initState();
    AvatarInventoryService.instance.ensureDefaultsForCurrentUser();
  }

  Future<void> _openOwnedSkins(AvatarInventory inventory) async {
    final current = AppSettingsStore.instance.settings;
    final selection = SkinPackageSelectionDraft(
      skinPackageId: current.selectedSkinPackageId,
    );

    final result = await Navigator.of(context).push<SkinPackageSelectionDraft>(
      MaterialPageRoute<SkinPackageSelectionDraft>(
        builder: (_) => OwnedSkinsScreen(selection: selection),
      ),
    );

    if (result == null || !mounted) return;

    final previousSkinPackageId = current.selectedSkinPackageId;
    final nextSkinPackageId = AvatarAssetCatalog.normalizedSkinPackageId(
      result.skinPackageId,
    );
    if (previousSkinPackageId == nextSkinPackageId) return;

    final nextSettings = current.copyWith(
      selectedSkinPackageId: nextSkinPackageId,
    );

    try {
      await UserSettingsService.instance.updateSettings(nextSettings);
      await HistoryService.instance.logAvatarCustomization(
        action: 'equip',
        detail: 'Applied skin package selection from Profile.',
        previousValue: AvatarShopCatalog.skinPackageName(previousSkinPackageId),
        newValue: AvatarShopCatalog.skinPackageName(nextSkinPackageId),
        extra: <String, dynamic>{'skinPackageId': nextSkinPackageId},
      );
      if (!mounted) return;
      setState(() {});
      unawaited(
        AvatarAssetPreloader.instance
            .preloadSkinPackage(
              context,
              skinPackageId: nextSkinPackageId,
              minimumDuration: Duration.zero,
            )
            .catchError((_) {}),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Equipped ${AvatarShopCatalog.skinPackageName(nextSkinPackageId)}.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not update avatar.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email?.trim();

    return AppScaffold(
      title: 'Profile',
      currentRoute: AppRoutes.profile,
      appBarActions: [
        IconButton(
          tooltip: 'User Settings',
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FutureBuilder<ProfileStats>(
              future: _statsFuture,
              builder: (context, snapshot) {
                final stats = snapshot.data;
                final isLoading =
                    snapshot.connectionState == ConnectionState.waiting ||
                    snapshot.connectionState == ConnectionState.active;
                final levelError =
                    !isLoading && (snapshot.hasError || stats == null);
                final focusTime = switch (snapshot.connectionState) {
                  ConnectionState.waiting ||
                  ConnectionState.active => 'Loading...',
                  _ when snapshot.hasError => 'Could not load focus time',
                  _ => _formatFocusTime(stats?.totalFocusSeconds ?? 0),
                };

                return Column(
                  children: [
                    _GameProfileCard(
                      email: email == null || email.isEmpty
                          ? 'FocusBloom user'
                          : email,
                      progress: stats?.levelProgress,
                      isLoading: isLoading,
                      hasError: levelError,
                    ),
                    const SizedBox(height: 12),
                    const _BalanceCard(),
                    const SizedBox(height: 12),
                    _FocusTimeCard(value: focusTime),
                    const SizedBox(height: 12),
                    _OwnedSkinsCard(onOpen: _openOwnedSkins),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _formatFocusTime(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    if (hours == 0 && minutes == 0) return '0m focused';
    if (hours == 0) return '${minutes}m focused';
    if (minutes == 0) return '${hours}h focused';
    return '${hours}h ${minutes}m focused';
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard();

  String _formatPrecise(double amount) {
    final safeAmount = amount < 0 ? 0.0 : amount;
    final fixed = safeAmount.toStringAsFixed(2);
    final parts = fixed.split('.');
    final groupedWhole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final decimals = parts.length > 1 ? parts.last : '00';
    if (decimals == '00') return groupedWhole;
    return '$groupedWhole.$decimals';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppGoldStore.instance,
        AppLifeStore.instance,
      ]),
      builder: (context, child) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: _BalanceMetric(
                    icon: Icons.favorite_rounded,
                    iconColor: colorScheme.error,
                    label: 'Life',
                    value:
                        '${_formatPrecise(AppLifeStore.instance.life)} / ${AppLifeStore.maxLife.toStringAsFixed(0)}',
                  ),
                ),
                SizedBox(
                  height: 46,
                  child: VerticalDivider(color: colorScheme.outlineVariant),
                ),
                Expanded(
                  child: _BalanceMetric(
                    icon: Icons.monetization_on_outlined,
                    iconColor: colorScheme.primary,
                    label: 'Gold',
                    value: _formatPrecise(AppGoldStore.instance.preciseGold),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BalanceMetric extends StatelessWidget {
  const _BalanceMetric({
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

class _GameProfileCard extends StatelessWidget {
  const _GameProfileCard({
    required this.email,
    required this.progress,
    required this.isLoading,
    required this.hasError,
  });

  final String email;
  final ProfileLevelProgress? progress;
  final bool isLoading;
  final bool hasError;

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
                    levelText,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (xpText.isNotEmpty)
                  Text(
                    xpText,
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
            const Center(
              child: HomeAvatar(
                size: 104,
                animateMotion: false,
                animateStateSwap: false,
                stateOverride: AvatarVisualState.idle,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              email,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnedSkinsCard extends StatelessWidget {
  const _OwnedSkinsCard({required this.onOpen});

  final ValueChanged<AvatarInventory> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<AvatarInventory>(
      stream: AvatarInventoryService.instance.watchInventory(),
      builder: (context, snapshot) {
        final inventory = snapshot.data ?? AvatarInventory.defaults;
        final selectedSkinPackageId =
            AppSettingsStore.instance.settings.selectedSkinPackageId;
        final selectedName = AvatarShopCatalog.skinPackageName(
          selectedSkinPackageId,
        );
        final ownedCount = inventory.ownedSkinPackageIds.length;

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
            trailing: const Icon(Icons.chevron_right),
            onTap: inventory.ownedSkinPackageIds.isEmpty
                ? null
                : () => onOpen(inventory),
          ),
        );
      },
    );
  }
}

class _FocusTimeCard extends StatelessWidget {
  const _FocusTimeCard({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.timer_outlined),
        title: const Text('Total Focus Time'),
        subtitle: Text(value),
        subtitleTextStyle: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
