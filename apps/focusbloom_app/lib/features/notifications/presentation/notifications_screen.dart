import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../../friends/data/friends_service.dart';
import '../../friends/models/friend_models.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/models/shared_session_lobby_request.dart';
import '../../shared_sessions/models/shared_session_invite.dart';
import '../../shared_sessions/models/shared_session_timer.dart';
import '../data/notifications_service.dart';
import '../models/app_notification.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String? _busyActionId;
  final Set<String> _locallyHiddenNotificationIds = <String>{};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<bool> _runAction({
    required String id,
    required Future<void> Function() action,
    required String successMessage,
  }) async {
    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      _showMessage('Notification actions require an internet connection.');
      return false;
    }

    setState(() {
      _busyActionId = id;
    });

    try {
      await action();
      if (!mounted) return false;
      _showMessage(successMessage);
      return true;
    } on FriendActionException catch (error) {
      if (!mounted) return false;
      _showMessage(error.message);
    } on SharedSessionInviteException catch (error) {
      if (!mounted) return false;
      _showMessage(error.message);
    } on FirebaseException catch (error) {
      if (!mounted) return false;
      _showMessage(error.message ?? 'Notification action failed.');
    } catch (_) {
      if (!mounted) return false;
      _showMessage('Notification action failed.');
    } finally {
      if (mounted) {
        setState(() {
          _busyActionId = null;
        });
      }
    }
    return false;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _acceptFriendRequest(FriendRequestItem request) async {
    final notificationId = 'friend-request-${request.id}';
    setState(() {
      _locallyHiddenNotificationIds.add(notificationId);
    });
    final saved = await _runAction(
      id: 'accept-friend-${request.id}',
      action: () => FriendsService.instance.acceptRequest(request.id),
      successMessage: 'Friend request accepted.',
    );
    if (!saved && mounted) {
      setState(() {
        _locallyHiddenNotificationIds.remove(notificationId);
      });
    }
  }

  Future<void> _declineFriendRequest(FriendRequestItem request) async {
    final notificationId = 'friend-request-${request.id}';
    setState(() {
      _locallyHiddenNotificationIds.add(notificationId);
    });
    final saved = await _runAction(
      id: 'decline-friend-${request.id}',
      action: () => FriendsService.instance.rejectRequest(request.id),
      successMessage: 'Friend request declined.',
    );
    if (!saved && mounted) {
      setState(() {
        _locallyHiddenNotificationIds.remove(notificationId);
      });
    }
  }

  Future<void> _acceptSharedSessionInvite(SharedSessionInvite invite) async {
    final notificationId = 'shared-session-invite-${invite.id}';
    setState(() {
      _locallyHiddenNotificationIds.add(notificationId);
    });
    final saved = await _runAction(
      id: 'accept-session-${invite.id}',
      action: () => SharedSessionInviteService.instance.acceptInvite(invite.id),
      successMessage: 'Shared session joined.',
    );
    if (!saved && mounted) {
      setState(() {
        _locallyHiddenNotificationIds.remove(notificationId);
      });
    }
  }

  Future<void> _declineSharedSessionInvite(SharedSessionInvite invite) async {
    final notificationId = 'shared-session-invite-${invite.id}';
    setState(() {
      _locallyHiddenNotificationIds.add(notificationId);
    });
    final saved = await _runAction(
      id: 'decline-session-${invite.id}',
      action: () => SharedSessionInviteService.instance.rejectInvite(invite.id),
      successMessage: 'Shared session declined.',
    );
    if (!saved && mounted) {
      setState(() {
        _locallyHiddenNotificationIds.remove(notificationId);
      });
    }
  }

  void _openSharedSession(SharedSessionTimerSnapshot session) {
    final taskId = _taskIdForCurrentUser(session);
    if (taskId.isEmpty) {
      _showMessage('Could not find your task for this shared session.');
      return;
    }
    if (session.status == SharedSessionTimerStatus.lobby) {
      Navigator.of(context).pushNamed(
        AppRoutes.sharedSessionLobby,
        arguments: SharedSessionLobbyRequest(taskId: taskId),
      );
      return;
    }
    final focusStore = FocusModeStore.instance;
    Navigator.of(context).pushNamed(
      AppRoutes.timer,
      arguments: TimerLaunchRequest(
        taskId: taskId,
        taskTitle: session.title,
        sharedSessionId: session.sessionId,
        sharedTimer: true,
        totalSeconds: session.totalSeconds,
        startImmediately: true,
        focusModeEnabled: focusStore.enabled,
        focusModeStrictMode: focusStore.strictMode,
        focusModeUseDoNotDisturb: focusStore.useDoNotDisturb,
        focusModeTargetRingerMode: focusStore.targetRingerMode.platformValue,
        focusModeBlockedApps: focusStore.blockedApps,
      ),
    );
  }

  String _taskIdForCurrentUser(SharedSessionTimerSnapshot session) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final member = session.memberFor(uid);
    if (member != null && member.taskId.isNotEmpty) return member.taskId;
    if (session.ownerUid == uid) return session.ownerTaskId;
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Notifications',
      currentRoute: AppRoutes.notifications,
      showNotificationsAction: false,
      body: SafeArea(
        child: StreamBuilder<List<AppNotification>>(
          stream: NotificationsService.instance.watchPendingNotifications(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return const _NotificationsEmptyState(
                icon: Icons.error_outline,
                message: 'Could not load notifications.',
              );
            }

            final notifications = (snapshot.data ?? const <AppNotification>[])
                .where(
                  (notification) =>
                      !_locallyHiddenNotificationIds.contains(notification.id),
                )
                .toList(growable: false);
            final friendRequests = notifications
                .whereType<FriendRequestNotification>()
                .toList(growable: false);
            final sharedSessionRequests = notifications
                .whereType<SharedSessionInvitationNotification>()
                .toList(growable: false);
            final openSharedSessions = notifications
                .whereType<OpenSharedSessionNotification>()
                .toList(growable: false);
            final sharedSessionCount =
                sharedSessionRequests.length + openSharedSessions.length;

            return Column(
              children: [
                _NotificationsTabBar(
                  controller: _tabController,
                  friendRequestCount: friendRequests.length,
                  sharedSessionCount: sharedSessionCount,
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _NotificationList(
                        emptyIcon: Icons.person_add_disabled_outlined,
                        emptyMessage: 'No friend requests',
                        children: [
                          for (final notification in friendRequests)
                            _FriendRequestNotificationCard(
                              request: notification.request,
                              busyActionId: _busyActionId,
                              onAccept: _acceptFriendRequest,
                              onDecline: _declineFriendRequest,
                            ),
                        ],
                      ),
                      _NotificationList(
                        emptyIcon: Icons.groups_2_outlined,
                        emptyMessage: 'No shared session requests',
                        children: [
                          for (final notification in sharedSessionRequests)
                            _SharedSessionNotificationCard(
                              invite: notification.invite,
                              busyActionId: _busyActionId,
                              onAccept: _acceptSharedSessionInvite,
                              onDecline: _declineSharedSessionInvite,
                            ),
                          for (final notification in openSharedSessions)
                            _OpenSharedSessionNotificationCard(
                              session: notification.session,
                              onOpen: _openSharedSession,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NotificationsTabBar extends StatelessWidget {
  const _NotificationsTabBar({
    required this.controller,
    required this.friendRequestCount,
    required this.sharedSessionCount,
  });

  final TabController controller;
  final int friendRequestCount;
  final int sharedSessionCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
        child: TabBar(
          controller: controller,
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          labelColor: colors.onSurface,
          unselectedLabelColor: colors.onSurfaceVariant,
          labelStyle: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
          unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          tabs: [
            Tab(
              child: _NotificationTabLabel(
                label: 'Friend Requests',
                count: friendRequestCount,
              ),
            ),
            Tab(
              child: _NotificationTabLabel(
                label: 'Shared Sessions',
                count: sharedSessionCount,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTabLabel extends StatelessWidget {
  const _NotificationTabLabel({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Container(
            key: ValueKey(count),
            constraints: const BoxConstraints(minWidth: 20),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: count > 0
                  ? colors.primaryContainer
                  : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$count',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: count > 0
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NotificationList extends StatelessWidget {
  const _NotificationList({
    required this.emptyIcon,
    required this.emptyMessage,
    required this.children,
  });

  final IconData emptyIcon;
  final String emptyMessage;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return _NotificationsEmptyState(icon: emptyIcon, message: emptyMessage);
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      itemCount: children.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) => children[index],
    );
  }
}

class _FriendRequestNotificationCard extends StatelessWidget {
  const _FriendRequestNotificationCard({
    required this.request,
    required this.busyActionId,
    required this.onAccept,
    required this.onDecline,
  });

  final FriendRequestItem request;
  final String? busyActionId;
  final ValueChanged<FriendRequestItem> onAccept;
  final ValueChanged<FriendRequestItem> onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final acceptBusy = busyActionId == 'accept-friend-${request.id}';
    final declineBusy = busyActionId == 'decline-friend-${request.id}';
    return _NotificationCard(
      leading: _NotificationAvatar(
        label: request.displayLabel,
        icon: Icons.person_add_alt_1_outlined,
      ),
      title: request.displayLabel,
      subtitle: request.displayLabel == request.otherEmail
          ? 'Sent you a friend request'
          : '${request.otherEmail} sent you a friend request',
      meta: 'Friend request • ${_formatDate(context, request.createdAt)}',
      accentColor: colors.primary,
      actions: _NotificationActions(
        acceptBusy: acceptBusy,
        declineBusy: declineBusy,
        onAccept: () => onAccept(request),
        onDecline: () => onDecline(request),
      ),
    );
  }
}

class _SharedSessionNotificationCard extends StatelessWidget {
  const _SharedSessionNotificationCard({
    required this.invite,
    required this.busyActionId,
    required this.onAccept,
    required this.onDecline,
  });

  final SharedSessionInvite invite;
  final String? busyActionId;
  final ValueChanged<SharedSessionInvite> onAccept;
  final ValueChanged<SharedSessionInvite> onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final acceptBusy = busyActionId == 'accept-session-${invite.id}';
    final declineBusy = busyActionId == 'decline-session-${invite.id}';
    return _NotificationCard(
      leading: _NotificationAvatar(
        label: invite.senderEmail,
        icon: Icons.groups_2_outlined,
      ),
      title: invite.taskTitle,
      subtitle: 'From ${invite.senderEmail}',
      meta:
          '${_formatSessionTime(context, invite)} • ${_formatDuration(invite.workTimeSeconds)}',
      accentColor: colors.tertiary,
      actions: _NotificationActions(
        acceptBusy: acceptBusy,
        declineBusy: declineBusy,
        onAccept: () => onAccept(invite),
        onDecline: () => onDecline(invite),
      ),
    );
  }
}

class _OpenSharedSessionNotificationCard extends StatelessWidget {
  const _OpenSharedSessionNotificationCard({
    required this.session,
    required this.onOpen,
  });

  final SharedSessionTimerSnapshot session;
  final ValueChanged<SharedSessionTimerSnapshot> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLobby = session.status == SharedSessionTimerStatus.lobby;
    final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final currentMember = session.memberFor(currentUid);
    final alreadyFocusing =
        currentMember?.status == SharedSessionParticipantStatus.focusing;
    final actionLabel = isLobby
        ? 'Join lobby'
        : alreadyFocusing
        ? 'Open timer'
        : 'Rejoin';
    final visibleMembers = session.members
        .where((member) => member.status != SharedSessionParticipantStatus.left)
        .toList(growable: false);
    final activeLobbyCount = visibleMembers
        .where((member) => member.online && !member.isOffline)
        .length;
    final readyCount = visibleMembers
        .where((member) => member.ready && !member.isOffline)
        .length;
    final participantText =
        '$activeLobbyCount/${visibleMembers.length} in lobby • $readyCount ready';
    return _NotificationCard(
      leading: _NotificationAvatar(
        label: session.title,
        icon: isLobby ? Icons.groups_2_outlined : Icons.timer_outlined,
      ),
      title: session.title,
      subtitle: isLobby
          ? 'Waiting to start a shared focus session'
          : 'Shared timer is ${session.status == SharedSessionTimerStatus.paused ? 'paused' : 'running'}',
      meta: isLobby
          ? participantText
          : '${_formatDuration(session.remainingSecondsAt(DateTime.now()))} left',
      accentColor: colors.primary,
      actions: Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          onPressed: () => onOpen(session),
          icon: Icon(isLobby ? Icons.login_rounded : Icons.play_arrow_rounded),
          label: Text(actionLabel),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.accentColor,
    required this.actions,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final String meta;
  final Color accentColor;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.75)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 3,
              height: 64,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 10),
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  actions,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationAvatar extends StatelessWidget {
  const _NotificationAvatar({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = _initialFor(label);
    return CircleAvatar(
      backgroundColor: colors.secondaryContainer,
      foregroundColor: colors.onSecondaryContainer,
      child: initial == '?'
          ? Icon(icon, size: 20)
          : Text(initial, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

class _NotificationActions extends StatelessWidget {
  const _NotificationActions({
    required this.acceptBusy,
    required this.declineBusy,
    required this.onAccept,
    required this.onDecline,
  });

  final bool acceptBusy;
  final bool declineBusy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          onPressed: acceptBusy || declineBusy ? null : onAccept,
          icon: acceptBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check, size: 18),
          label: const Text('Accept'),
        ),
        TextButton.icon(
          onPressed: acceptBusy || declineBusy ? null : onDecline,
          icon: declineBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.close, size: 18),
          label: const Text('Decline'),
        ),
      ],
    );
  }
}

class _NotificationsEmptyState extends StatelessWidget {
  const _NotificationsEmptyState({required this.icon, required this.message});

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

String _initialFor(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed[0].toUpperCase();
}

String _formatDate(BuildContext context, DateTime value) {
  return MaterialLocalizations.of(context).formatCompactDate(value);
}

String _formatSessionTime(BuildContext context, SharedSessionInvite invite) {
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatCompactDate(invite.scheduledStartAt);
  final start = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(invite.scheduledStartAt),
  );
  return '$date at $start';
}

String _formatDuration(int seconds) {
  final minutes = (seconds / 60).round().clamp(1, 24 * 60);
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final remainingMinutes = minutes % 60;
  if (remainingMinutes == 0) return '${hours}h';
  return '${hours}h ${remainingMinutes}m';
}
