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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const HomeAvatar(
                      size: 96,
                      animateMotion: false,
                      animateStateSwap: false,
                      stateOverride: AvatarVisualState.idle,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      email == null || email.isEmpty
                          ? 'FocusBloom user'
                          : email,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Progress profile',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FutureBuilder<ProfileStats>(
              future: _statsFuture,
              builder: (context, snapshot) {
                final stats = snapshot.data;
                final value = switch (snapshot.connectionState) {
                  ConnectionState.waiting ||
                  ConnectionState.active => 'Loading...',
                  _ when snapshot.hasError => 'Could not load focus time',
                  _ => _formatFocusTime(stats?.totalFocusSeconds ?? 0),
                };
                return _ProfilePlaceholderCard(
                  icon: Icons.timer_outlined,
                  title: 'Total Focus Time',
                  value: value,
                );
              },
            ),
            const SizedBox(height: 8),
            FutureBuilder<ProfileStats>(
              future: _statsFuture,
              builder: (context, snapshot) {
                final stats = snapshot.data;
                final value = switch (snapshot.connectionState) {
                  ConnectionState.waiting ||
                  ConnectionState.active => 'Loading...',
                  _ when snapshot.hasError => 'Could not load XP',
                  _ => '${stats?.totalXp ?? 0} XP',
                };
                return _ProfilePlaceholderCard(
                  icon: Icons.auto_awesome_outlined,
                  title: 'XP',
                  value: value,
                );
              },
            ),
            const SizedBox(height: 8),
            FutureBuilder<ProfileStats>(
              future: _statsFuture,
              builder: (context, snapshot) {
                final stats = snapshot.data;
                if (snapshot.connectionState == ConnectionState.waiting ||
                    snapshot.connectionState == ConnectionState.active) {
                  return const _ProfilePlaceholderCard(
                    icon: Icons.military_tech_outlined,
                    title: 'Level Progress',
                    value: 'Loading...',
                  );
                }
                if (snapshot.hasError || stats == null) {
                  return const _ProfilePlaceholderCard(
                    icon: Icons.military_tech_outlined,
                    title: 'Level Progress',
                    value: 'Could not load level',
                  );
                }
                return _LevelProgressCard(progress: stats.levelProgress);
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

class _LevelProgressCard extends StatelessWidget {
  const _LevelProgressCard({required this.progress});

  final ProfileLevelProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.military_tech_outlined),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Level ${progress.level}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progress.progressFraction),
            const SizedBox(height: 8),
            Text(
              '${progress.xpIntoLevel} / ${progress.xpForNextLevel} XP to Level ${progress.nextLevel}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfilePlaceholderCard extends StatelessWidget {
  const _ProfilePlaceholderCard({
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
