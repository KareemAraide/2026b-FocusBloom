import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/models/shared_session_invite.dart';
import '../data/friend_profile_service.dart';
import '../models/friend_models.dart';
import 'friend_avatar.dart';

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
              _FriendHeader(friend: friend),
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

class _FriendHeader extends StatelessWidget {
  const _FriendHeader({required this.friend});

  final FriendListItem friend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: [
          FriendAvatar(skinPackageId: friend.skinPackageId, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  friend.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Friends since ${_formatDate(context, friend.sinceAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendProfileTab extends StatelessWidget {
  const _FriendProfileTab({required this.friend});

  final FriendListItem friend;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SharedSessionInvite>>(
      stream: SharedSessionInviteService.instance.watchInvitesWithFriend(
        friend.uid,
      ),
      builder: (context, sessionSnapshot) {
        final sharedSeconds = _acceptedSharedSeconds(
          sessionSnapshot.data ?? const <SharedSessionInvite>[],
        );
        return StreamBuilder<FriendVisibleProfile?>(
          stream: FriendProfileService.instance.watchProfile(friend.uid),
          builder: (context, profileSnapshot) {
            final profile = profileSnapshot.data;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _MetricCard(
                  icon: Icons.groups_2_outlined,
                  title: 'Shared Session Time',
                  value: _formatFocusTime(sharedSeconds),
                ),
                const SizedBox(height: 10),
                if (profile == null)
                  const _MetricCard(
                    icon: Icons.visibility_off_outlined,
                    title: 'Friend Profile',
                    value: 'Profile details are not available yet.',
                  )
                else ...[
                  _MetricCard(
                    icon: Icons.favorite_rounded,
                    title: 'Life',
                    value: profile.showLifeToFriends && profile.life != null
                        ? '${_formatPrecise(profile.life!)} / 100'
                        : 'Hidden by privacy settings',
                  ),
                  const SizedBox(height: 10),
                  _MetricCard(
                    icon: Icons.monetization_on_outlined,
                    title: 'Gold',
                    value: profile.showGoldToFriends && profile.gold != null
                        ? _formatPrecise(profile.gold!)
                        : 'Hidden by privacy settings',
                  ),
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

class _MetricCard extends StatelessWidget {
  const _MetricCard({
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
        subtitle: Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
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

int _acceptedSharedSeconds(List<SharedSessionInvite> sessions) {
  return sessions
      .where((session) => session.status == SharedSessionInviteStatus.accepted)
      .fold<int>(
        0,
        (total, session) => total + session.workTimeSeconds.clamp(0, 86400),
      );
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

String _formatFocusTime(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  if (hours == 0 && minutes == 0) return '0m';
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

String _formatDate(BuildContext context, DateTime value) {
  return MaterialLocalizations.of(context).formatCompactDate(value);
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
