import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/avatar/avatar_asset_catalog.dart';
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = FirebaseAuth.instance.currentUser?.email?.trim();

    return AppScaffold(
      title: 'Profile',
      currentRoute: AppRoutes.settings,
      popToRootOnBack: false,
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
                    _FocusTimeCard(value: focusTime),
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
