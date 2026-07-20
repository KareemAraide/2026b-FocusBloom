import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../shared_sessions/data/shared_session_activity_service.dart';
import '../../profile/presentation/profile_summary_widgets.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/models/shared_session_invite.dart';
import '../data/friend_profile_service.dart';
import '../models/friend_models.dart';
import 'friend_owned_skins_screen.dart';

class FriendDetailScreen extends StatelessWidget {
  const FriendDetailScreen({super.key, required this.friend});

  final FriendListItem friend;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: AppScaffold(
        title: friend.displayLabel,
        currentRoute: AppRoutes.friends,
        showNotificationsAction: false,
        body: SafeArea(
          child: Column(
            children: [
              const TabBar(
                tabs: [
                  Tab(text: 'Profile'),
                  Tab(text: 'Shared Sessions'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _FriendProfileTab(friend: friend),
                    _FriendSharedSessionsTab(friend: friend),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendProfileTab extends StatelessWidget {
  const _FriendProfileTab({required this.friend});

  final FriendListItem friend;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: SharedSessionActivityService.instance
          .watchActualSharedSecondsWithFriend(friend.uid),
      builder: (context, sharedTimeSnapshot) {
        final sharedSeconds = sharedTimeSnapshot.data ?? 0;
        return StreamBuilder<FriendVisibleProfile?>(
          stream: FriendProfileService.instance.watchProfile(friend.uid),
          builder: (context, profileSnapshot) {
            final profile =
                profileSnapshot.data ??
                FriendVisibleProfile.fallback(
                  uid: friend.uid,
                  email: friend.email,
                  displayName: friend.displayName,
                  skinPackageId: friend.skinPackageId,
                );
            final profileLoading =
                profileSnapshot.connectionState == ConnectionState.waiting;
            final balanceCard = _friendBalanceCard(profile);
            final ownedSkinsCard = _ownedSkinsCard(context, profile);
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ProfileSummaryCard(
                  title: 'Level ${profile.levelProgress.level}',
                  email: profile.email,
                  displayName: profile.displayLabel,
                  progress: profile.levelProgress,
                  isLoading: profileLoading && profileSnapshot.data == null,
                  hasError: false,
                  skinPackageId: profile.skinPackageId,
                  avatarState: profile.avatarState,
                ),
                if (balanceCard != null) ...[
                  const SizedBox(height: 12),
                  balanceCard,
                ],
                const SizedBox(height: 12),
                ProfileInfoCard(
                  icon: Icons.timer_outlined,
                  title: 'Shared Session Time',
                  value: _formatSharedFocusTime(sharedSeconds),
                ),
                if (ownedSkinsCard != null) ...[
                  const SizedBox(height: 12),
                  ownedSkinsCard,
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _FriendSharedSessionsTab extends StatelessWidget {
  const _FriendSharedSessionsTab({required this.friend});

  final FriendListItem friend;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SharedSessionInvite>>(
      stream: SharedSessionInviteService.instance.watchInvitesWithFriend(
        friend.uid,
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const _EmptyState(
            icon: Icons.error_outline,
            message: 'Could not load shared sessions.',
          );
        }
        final sessions = snapshot.data ?? const <SharedSessionInvite>[];
        if (sessions.isEmpty) {
          return const _EmptyState(
            icon: Icons.groups_2_outlined,
            message: 'No shared sessions with this friend yet.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: sessions.length,
          itemBuilder: (context, index) {
            final session = sessions[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: Icon(_statusIcon(session.status)),
                title: Text(
                  session.taskTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${session.status.label} - ${_formatSessionTime(context, session)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

Widget? _friendBalanceCard(FriendVisibleProfile? profile) {
  if (profile == null) return null;
  final lifeValue = profile.showLifeToFriends && profile.life != null
      ? '${_formatPrecise(profile.life!)} / 100'
      : null;
  final goldValue = profile.showGoldToFriends && profile.gold != null
      ? _formatPrecise(profile.gold!)
      : null;
  if (lifeValue == null && goldValue == null) return null;
  return ProfileBalanceCard(lifeValue: lifeValue, goldValue: goldValue);
}

Widget? _ownedSkinsCard(BuildContext context, FriendVisibleProfile? profile) {
  if (profile == null ||
      !profile.showOwnedSkinsToFriends ||
      profile.ownedSkinPackageIds.isEmpty) {
    return null;
  }
  return ProfileOwnedSkinsCard(
    selectedSkinPackageId: profile.skinPackageId,
    ownedSkinPackageIds: profile.ownedSkinPackageIds,
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FriendOwnedSkinsScreen(
          friendName: profile.displayLabel,
          selectedSkinPackageId: profile.skinPackageId,
          ownedSkinPackageIds: profile.ownedSkinPackageIds,
        ),
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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

String _formatSharedFocusTime(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  if (hours == 0 && minutes == 0) return '0m shared';
  if (hours == 0) return '${minutes}m shared';
  if (minutes == 0) return '${hours}h shared';
  return '${hours}h ${minutes}m shared';
}

String _formatSessionTime(BuildContext context, SharedSessionInvite invite) {
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatCompactDate(invite.scheduledStartAt);
  final start = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(invite.scheduledStartAt),
    alwaysUse24HourFormat: true,
  );
  final end = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(invite.scheduledEndAt),
    alwaysUse24HourFormat: true,
  );
  return '$date $start-$end';
}

IconData _statusIcon(SharedSessionInviteStatus status) {
  return switch (status) {
    SharedSessionInviteStatus.pending => Icons.schedule_outlined,
    SharedSessionInviteStatus.accepted => Icons.check_circle_outline,
    SharedSessionInviteStatus.rejected => Icons.block_outlined,
    SharedSessionInviteStatus.canceled => Icons.cancel_outlined,
  };
}
