import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_preloader.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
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
import 'profile_summary_widgets.dart';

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
                    ProfileSummaryCard(
                      title: stats == null
                          ? 'Level'
                          : 'Level ${stats.levelProgress.level}',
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
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppGoldStore.instance,
        AppLifeStore.instance,
      ]),
      builder: (context, child) {
        return ProfileBalanceCard(
          lifeValue:
              '${_formatPrecise(AppLifeStore.instance.life)} / ${AppLifeStore.maxLife.toStringAsFixed(0)}',
          goldValue: _formatPrecise(AppGoldStore.instance.preciseGold),
        );
      },
    );
  }
}

class _OwnedSkinsCard extends StatelessWidget {
  const _OwnedSkinsCard({required this.onOpen});

  final ValueChanged<AvatarInventory> onOpen;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AvatarInventory>(
      stream: AvatarInventoryService.instance.watchInventory(),
      builder: (context, snapshot) {
        final inventory = snapshot.data ?? AvatarInventory.defaults;
        final selectedSkinPackageId =
            AppSettingsStore.instance.settings.selectedSkinPackageId;
        return ProfileOwnedSkinsCard(
          selectedSkinPackageId: selectedSkinPackageId,
          ownedSkinPackageIds: inventory.ownedSkinPackageIds,
          onTap: inventory.ownedSkinPackageIds.isEmpty
              ? null
              : () => onOpen(inventory),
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
    return ProfileInfoCard(
      icon: Icons.timer_outlined,
      title: 'Total Focus Time',
      value: value,
    );
  }
}
