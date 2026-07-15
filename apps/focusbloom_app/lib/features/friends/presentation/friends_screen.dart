import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/screens/task_editor_screen.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../../shared_sessions/data/shared_session_invite_service.dart';
import '../../shared_sessions/models/shared_session_invite.dart';
import '../data/friends_service.dart';
import '../models/friend_models.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

enum _FriendsView { friends, pending, sharedSessions }

class _FriendsScreenState extends State<FriendsScreen> {
  final _searchController = TextEditingController();
  _FriendsView _view = _FriendsView.friends;
  FriendSearchResult? _searchResult;
  String? _searchMessage;
  bool _isSearching = false;
  String? _busyActionId;

  @override
  void initState() {
    super.initState();
    unawaited(FriendsService.instance.ensureCurrentUserProfile());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    final email = _searchController.text.trim();
    if (email.isEmpty) {
      setState(() {
        _searchMessage = 'Enter an email to search.';
        _searchResult = null;
      });
      return;
    }

    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      setState(() {
        _searchMessage =
            'Searching for friends requires an internet connection.';
        _searchResult = null;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchMessage = null;
      _searchResult = null;
    });

    try {
      final result = await FriendsService.instance.searchUserByEmail(email);
      if (!mounted) return;
      setState(() {
        _searchResult = result;
        _searchMessage = result == null ? 'No FocusBloom user found.' : null;
      });
    } on FriendActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _searchMessage = error.message;
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _searchMessage = error.message ?? 'Could not search users.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchMessage = 'Could not search users.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  Future<void> _runAction({
    required String id,
    required Future<void> Function() action,
    required String successMessage,
  }) async {
    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      _showMessage('Friend actions require an internet connection.');
      return;
    }

    setState(() {
      _busyActionId = id;
    });

    try {
      await action();
      if (!mounted) return;
      setState(() {
        _searchResult = null;
        _searchMessage = null;
      });
      _showMessage(successMessage);
    } on FriendActionException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Friend action failed.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Friend action failed.');
    } finally {
      if (mounted) {
        setState(() {
          _busyActionId = null;
        });
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _sendRequest(FriendSearchResult result) async {
    await _runAction(
      id: 'send-${result.user.uid}',
      action: () => FriendsService.instance.sendFriendRequest(result.user),
      successMessage: 'Friend request sent.',
    );
  }

  Future<void> _accept(FriendRequestItem request) async {
    await _runAction(
      id: 'accept-${request.id}',
      action: () => FriendsService.instance.acceptRequest(request.id),
      successMessage: 'Friend request accepted.',
    );
  }

  Future<void> _reject(FriendRequestItem request) async {
    await _runAction(
      id: 'reject-${request.id}',
      action: () => FriendsService.instance.rejectRequest(request.id),
      successMessage: 'Friend request rejected.',
    );
  }

  Future<void> _cancel(FriendRequestItem request) async {
    await _runAction(
      id: 'cancel-${request.id}',
      action: () => FriendsService.instance.cancelRequest(request.id),
      successMessage: 'Friend request canceled.',
    );
  }

  Future<void> _remove(FriendListItem friend) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Remove Friend'),
          content: Text('Remove ${friend.email} from your friends?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.person_remove_outlined),
              label: const Text('Remove'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;

    await _runAction(
      id: 'remove-${friend.uid}',
      action: () => FriendsService.instance.removeFriend(friend.uid),
      successMessage: 'Friend removed.',
    );
  }

  Future<void> _acceptSharedSession(SharedSessionInvite invite) async {
    await _runAction(
      id: 'accept-session-${invite.id}',
      action: () => SharedSessionInviteService.instance.acceptInvite(invite.id),
      successMessage: 'Shared session accepted.',
    );
  }

  Future<void> _rejectSharedSession(SharedSessionInvite invite) async {
    await _runAction(
      id: 'reject-session-${invite.id}',
      action: () => SharedSessionInviteService.instance.rejectInvite(invite.id),
      successMessage: 'Shared session rejected.',
    );
  }

  Future<void> _editSharedSession(SharedSessionInvite invite) async {
    if (invite.direction == SharedSessionInviteDirection.incoming &&
        !invite.canInviteeEdit) {
      _showMessage('This shared session cannot be edited.');
      return;
    }
    final taskId = _localTaskIdForInvite(invite);
    if (taskId == null || taskId.isEmpty) {
      _showMessage('Accept this shared session before editing it.');
      return;
    }
    var inviteSelection = const SharedSessionInviteSelection(
      friendUids: <String>[],
      inviteeCanEdit: false,
    );
    try {
      inviteSelection = await SharedSessionInviteService.instance
          .getOutgoingInviteSelectionForTask(taskId);
    } catch (_) {
      inviteSelection = SharedSessionInviteSelection(
        friendUids: invite.direction == SharedSessionInviteDirection.outgoing
            ? <String>[invite.receiverUid]
            : const <String>[],
        inviteeCanEdit: false,
      );
    }
    if (!mounted) return;

    final draft = await showTaskEditorScreen(
      context: context,
      initialStartAt: invite.scheduledStartAt,
      allowFriendSharing: true,
      initialDraft: TaskDraft(
        title: invite.taskTitle,
        description: invite.taskDescription,
        startAt: invite.scheduledStartAt,
        endAt: invite.scheduledEndAt,
        workTimeSeconds: invite.workTimeSeconds,
        categoryId: invite.categoryId,
        deadlineAt: invite.deadlineAt,
        sharedFriendUids: inviteSelection.friendUids,
        sharedSessionInviteeCanEdit: inviteSelection.inviteeCanEdit,
      ),
    );
    if (draft == null) return;

    await _runAction(
      id: 'edit-session-${invite.id}',
      action: () async {
        await TaskService.instance.updateTask(taskId: taskId, draft: draft);
        try {
          await SharedSessionInviteService.instance.syncInvitesForTask(
            taskId: taskId,
            draft: draft,
            friendUids: draft.sharedFriendUids,
          );
        } catch (_) {
          throw const FriendActionException(
            'Task updated, but shared friends could not be changed.',
          );
        }
      },
      successMessage: 'Shared session updated.',
    );
  }

  Future<void> _joinSharedSession(SharedSessionInvite invite) async {
    final taskId = _localTaskIdForInvite(invite);
    if (taskId == null || taskId.isEmpty) {
      _showMessage('Accept this shared session before joining it.');
      return;
    }
    await Navigator.of(context).pushNamed(
      AppRoutes.timer,
      arguments: TimerLaunchRequest(
        taskId: taskId,
        taskTitle: invite.taskTitle,
        totalSeconds: invite.workTimeSeconds,
        startImmediately: true,
        focusModeEnabled: false,
      ),
    );
  }

  String? _localTaskIdForInvite(SharedSessionInvite invite) {
    if (invite.direction == SharedSessionInviteDirection.incoming) {
      return invite.receiverTaskId;
    }
    return invite.taskId;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppScaffold(
      title: 'Friends',
      currentRoute: AppRoutes.friends,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                key: const Key('friends_search_field'),
                controller: _searchController,
                textInputAction: TextInputAction.search,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: 'Search by email',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _isSearching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          key: const Key('friends_search_button'),
                          tooltip: 'Search',
                          onPressed: _search,
                          icon: const Icon(Icons.arrow_forward),
                        ),
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _search(),
              ),
            ),
            if (_searchMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _searchMessage!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (_searchResult != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: _SearchResultTile(
                  result: _searchResult!,
                  isBusy: _busyActionId == 'send-${_searchResult!.user.uid}',
                  onSendRequest: () => _sendRequest(_searchResult!),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: _FriendsViewSelector(
                view: _view,
                onChanged: (next) {
                  setState(() {
                    _view = next;
                  });
                },
              ),
            ),
            Expanded(
              child: switch (_view) {
                _FriendsView.friends => _FriendsList(
                  busyActionId: _busyActionId,
                  onRemove: _remove,
                ),
                _FriendsView.pending => _PendingRequestsList(
                  busyActionId: _busyActionId,
                  onAccept: _accept,
                  onReject: _reject,
                  onCancel: _cancel,
                ),
                _FriendsView.sharedSessions => _SharedSessionsList(
                  busyActionId: _busyActionId,
                  onAccept: _acceptSharedSession,
                  onReject: _rejectSharedSession,
                  onEdit: _editSharedSession,
                  onJoin: _joinSharedSession,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({
    required this.result,
    required this.isBusy,
    required this.onSendRequest,
  });

  final FriendSearchResult result;
  final bool isBusy;
  final VoidCallback onSendRequest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSend = result.status == FriendRelationshipStatus.none;
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text(_initialFor(result.user.email))),
        title: _EmailText(result.user.email),
        subtitle: Text(result.status.label),
        trailing: canSend
            ? FilledButton.icon(
                key: const Key('friends_send_request_button'),
                onPressed: isBusy ? null : onSendRequest,
                icon: isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Add'),
              )
            : Icon(
                _statusIcon(result.status),
                color: theme.colorScheme.primary,
              ),
      ),
    );
  }
}

class _FriendsViewSelector extends StatelessWidget {
  const _FriendsViewSelector({required this.view, required this.onChanged});

  final _FriendsView view;
  final ValueChanged<_FriendsView> onChanged;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FriendListItem>>(
      stream: FriendsService.instance.watchFriends(),
      builder: (context, friendsSnapshot) {
        return StreamBuilder<List<FriendRequestItem>>(
          stream: FriendsService.instance.watchPendingRequests(),
          builder: (context, requestsSnapshot) {
            return StreamBuilder<List<SharedSessionInvite>>(
              stream: SharedSessionInviteService.instance.watchInvites(),
              builder: (context, sessionSnapshot) {
                final incomingFriendCount =
                    requestsSnapshot.data
                        ?.where(
                          (request) =>
                              request.direction ==
                              FriendRequestDirection.incoming,
                        )
                        .length ??
                    0;
                final incomingSessionCount =
                    sessionSnapshot.data
                        ?.where(
                          (invite) =>
                              invite.direction ==
                                  SharedSessionInviteDirection.incoming &&
                              invite.status ==
                                  SharedSessionInviteStatus.pending,
                        )
                        .length ??
                    0;
                return SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<_FriendsView>(
                    segments: [
                      ButtonSegment<_FriendsView>(
                        value: _FriendsView.friends,
                        icon: const Icon(Icons.people_outline),
                        label: const Text('Friends'),
                      ),
                      ButtonSegment<_FriendsView>(
                        value: _FriendsView.pending,
                        icon: const Icon(Icons.pending_actions_outlined),
                        label: _SegmentLabel(
                          label: 'Pending',
                          showDot: incomingFriendCount > 0,
                        ),
                      ),
                      ButtonSegment<_FriendsView>(
                        value: _FriendsView.sharedSessions,
                        icon: const Icon(Icons.groups_2_outlined),
                        label: _SegmentLabel(
                          label: 'Shared',
                          showDot: incomingSessionCount > 0,
                        ),
                      ),
                    ],
                    selected: <_FriendsView>{view},
                    onSelectionChanged: (selection) =>
                        onChanged(selection.first),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel({required this.label, required this.showDot});

  final String label;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        if (showDot) ...[
          const SizedBox(width: 5),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.error,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ],
    );
  }
}

class _FriendsList extends StatelessWidget {
  const _FriendsList({required this.busyActionId, required this.onRemove});

  final String? busyActionId;
  final ValueChanged<FriendListItem> onRemove;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FriendListItem>>(
      stream: FriendsService.instance.watchFriends(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _EmptyFriendsState(
            icon: Icons.error_outline,
            message: 'Could not load friends.',
          );
        }
        final friends = snapshot.data ?? const <FriendListItem>[];
        if (friends.isEmpty) {
          return const _EmptyFriendsState(
            icon: Icons.people_outline,
            message: 'No confirmed friends yet.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          itemCount: friends.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return _PendingSectionHeader(
                icon: Icons.people_outline,
                label: 'Friends',
                count: friends.length,
              );
            }
            final friend = friends[index - 1];
            final isBusy = busyActionId == 'remove-${friend.uid}';
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(child: Text(_initialFor(friend.email))),
                title: _EmailText(friend.email),
                subtitle: Text(
                  'Friends since ${_formatDate(context, friend.sinceAt)}',
                ),
                trailing: IconButton(
                  tooltip: 'Remove friend',
                  onPressed: isBusy ? null : () => onRemove(friend),
                  icon: isBusy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.person_remove_outlined),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SharedSessionsList extends StatelessWidget {
  const _SharedSessionsList({
    required this.busyActionId,
    required this.onAccept,
    required this.onReject,
    required this.onEdit,
    required this.onJoin,
  });

  final String? busyActionId;
  final ValueChanged<SharedSessionInvite> onAccept;
  final ValueChanged<SharedSessionInvite> onReject;
  final ValueChanged<SharedSessionInvite> onEdit;
  final ValueChanged<SharedSessionInvite> onJoin;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SharedSessionInvite>>(
      stream: SharedSessionInviteService.instance.watchInvites(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const _EmptyFriendsState(
            icon: Icons.error_outline,
            message: 'Could not load shared sessions.',
          );
        }
        final invites = snapshot.data ?? const <SharedSessionInvite>[];
        if (invites.isEmpty) {
          return const _EmptyFriendsState(
            icon: Icons.groups_2_outlined,
            message: 'No shared sessions yet.',
          );
        }
        final incomingPending = invites
            .where(
              (invite) =>
                  invite.direction == SharedSessionInviteDirection.incoming &&
                  invite.status == SharedSessionInviteStatus.pending,
            )
            .toList(growable: false);
        final sentPending = invites
            .where(
              (invite) =>
                  invite.direction == SharedSessionInviteDirection.outgoing &&
                  invite.status == SharedSessionInviteStatus.pending,
            )
            .toList(growable: false);
        final accepted = invites
            .where(
              (invite) => invite.status == SharedSessionInviteStatus.accepted,
            )
            .toList(growable: false);
        final rejected = invites
            .where(
              (invite) => invite.status == SharedSessionInviteStatus.rejected,
            )
            .toList(growable: false);

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            if (incomingPending.isNotEmpty) ...[
              _PendingSectionHeader(
                icon: Icons.notifications_active_outlined,
                label: 'Session invites',
                count: incomingPending.length,
              ),
              ...incomingPending.map(
                (invite) => _buildInviteCard(context, invite),
              ),
            ],
            if (sentPending.isNotEmpty) ...[
              _PendingSectionHeader(
                icon: Icons.outgoing_mail,
                label: 'Sent invites',
                count: sentPending.length,
              ),
              ...sentPending.map((invite) => _buildInviteCard(context, invite)),
            ],
            if (accepted.isNotEmpty) ...[
              _PendingSectionHeader(
                icon: Icons.check_circle_outline,
                label: 'Accepted sessions',
                count: accepted.length,
              ),
              ...accepted.map((invite) => _buildInviteCard(context, invite)),
            ],
            if (rejected.isNotEmpty) ...[
              _PendingSectionHeader(
                icon: Icons.block_outlined,
                label: 'Rejected invites',
                count: rejected.length,
              ),
              ...rejected.map((invite) => _buildInviteCard(context, invite)),
            ],
          ],
        );
      },
    );
  }

  Widget _buildInviteCard(BuildContext context, SharedSessionInvite invite) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isIncoming =
        invite.direction == SharedSessionInviteDirection.incoming;
    final isPending = invite.status == SharedSessionInviteStatus.pending;
    final isAccepted = invite.status == SharedSessionInviteStatus.accepted;
    final canEdit = !isIncoming || (isAccepted && invite.canInviteeEdit);
    final canJoin = isAccepted && invite.activeParticipantUids.isNotEmpty;
    final acceptBusy = busyActionId == 'accept-session-${invite.id}';
    final rejectBusy = busyActionId == 'reject-session-${invite.id}';
    final editBusy = busyActionId == 'edit-session-${invite.id}';
    final partnerEmail = isIncoming ? invite.senderEmail : invite.receiverEmail;
    final activeCount = invite.activeParticipantUids.length;
    final directionLabel = isIncoming ? 'From' : 'To';
    final statusText = isAccepted && activeCount == 1
        ? 'Live • 1 focusing'
        : isAccepted && activeCount > 1
        ? 'Live • $activeCount focusing'
        : isPending && isIncoming
        ? 'Invite received'
        : isPending
        ? 'Waiting'
        : invite.status.label;
    final statusColor = switch (invite.status) {
      SharedSessionInviteStatus.accepted =>
        activeCount > 0 ? colors.primary : colors.secondary,
      SharedSessionInviteStatus.pending => colors.tertiary,
      SharedSessionInviteStatus.rejected => colors.error,
      SharedSessionInviteStatus.canceled => colors.outline,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.75)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 3,
              height: 54,
              decoration: BoxDecoration(
                color: statusColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SharedSessionStatusLine(
                    label: statusText,
                    color: statusColor,
                    accessory: invite.canInviteeEdit ? 'Editable' : 'View only',
                  ),
                  const SizedBox(height: 5),
                  Text(
                    invite.taskTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_formatSessionTime(context, invite)} • $directionLabel $partnerEmail',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (invite.lastActivityText != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      invite.lastActivityText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isIncoming && isPending)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Reject shared session',
                    onPressed: rejectBusy ? null : () => onReject(invite),
                    icon: rejectBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.close),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Accept shared session',
                    onPressed: acceptBusy ? null : () => onAccept(invite),
                    icon: acceptBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                  ),
                ],
              )
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canJoin)
                    FilledButton.tonalIcon(
                      onPressed: () => onJoin(invite),
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('Join'),
                    ),
                  if (canEdit)
                    IconButton(
                      tooltip: 'Edit shared session',
                      onPressed: editBusy ? null : () => onEdit(invite),
                      icon: editBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.edit_outlined),
                    )
                  else if (!canJoin)
                    Icon(
                      _statusIconForInvite(invite.status),
                      color: colors.onSurfaceVariant,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SharedSessionStatusLine extends StatelessWidget {
  const _SharedSessionStatusLine({
    required this.label,
    required this.color,
    required this.accessory,
  });

  final String label;
  final Color color;
  final String accessory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          accessory,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _PendingRequestsList extends StatelessWidget {
  const _PendingRequestsList({
    required this.busyActionId,
    required this.onAccept,
    required this.onReject,
    required this.onCancel,
  });

  final String? busyActionId;
  final ValueChanged<FriendRequestItem> onAccept;
  final ValueChanged<FriendRequestItem> onReject;
  final ValueChanged<FriendRequestItem> onCancel;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FriendRequestItem>>(
      stream: FriendsService.instance.watchPendingRequests(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const _EmptyFriendsState(
            icon: Icons.error_outline,
            message: 'Could not load pending requests.',
          );
        }
        final requests = snapshot.data ?? const <FriendRequestItem>[];
        if (requests.isEmpty) {
          return const _EmptyFriendsState(
            icon: Icons.pending_actions_outlined,
            message: 'No pending requests.',
          );
        }
        final incoming = requests
            .where(
              (request) => request.direction == FriendRequestDirection.incoming,
            )
            .toList(growable: false);
        final outgoing = requests
            .where(
              (request) => request.direction == FriendRequestDirection.outgoing,
            )
            .toList(growable: false);
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            if (incoming.isNotEmpty) ...[
              _PendingSectionHeader(
                icon: Icons.mark_email_unread_outlined,
                label: 'Received requests',
                count: incoming.length,
              ),
              ...incoming.map((request) => _buildRequestCard(context, request)),
            ],
            if (outgoing.isNotEmpty) ...[
              _PendingSectionHeader(
                icon: Icons.outgoing_mail,
                label: 'Sent requests',
                count: outgoing.length,
              ),
              ...outgoing.map((request) => _buildRequestCard(context, request)),
            ],
          ],
        );
      },
    );
  }

  Widget _buildRequestCard(BuildContext context, FriendRequestItem request) {
    final isIncoming = request.direction == FriendRequestDirection.incoming;
    final acceptBusy = busyActionId == 'accept-${request.id}';
    final rejectBusy = busyActionId == 'reject-${request.id}';
    final cancelBusy = busyActionId == 'cancel-${request.id}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(
            isIncoming ? Icons.person_add_alt_1_outlined : Icons.outgoing_mail,
          ),
        ),
        title: _EmailText(request.otherEmail),
        subtitle: Text(
          isIncoming
              ? 'Incoming request'
              : 'Sent ${_formatDate(context, request.createdAt)}',
        ),
        trailing: isIncoming
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Accept',
                    onPressed: acceptBusy ? null : () => onAccept(request),
                    icon: acceptBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                  ),
                  IconButton(
                    tooltip: 'Reject',
                    onPressed: rejectBusy ? null : () => onReject(request),
                    icon: rejectBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.close),
                  ),
                ],
              )
            : IconButton(
                tooltip: 'Cancel request',
                onPressed: cancelBusy ? null : () => onCancel(request),
                icon: cancelBusy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cancel_schedule_send_outlined),
              ),
      ),
    );
  }
}

class _PendingSectionHeader extends StatelessWidget {
  const _PendingSectionHeader({
    required this.icon,
    required this.label,
    required this.count,
  });

  final IconData icon;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            count.toString(),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyFriendsState extends StatelessWidget {
  const _EmptyFriendsState({required this.icon, required this.message});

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

class _EmailText extends StatelessWidget {
  const _EmailText(this.email);

  final String email;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      email,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

String _initialFor(String email) {
  final trimmed = email.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed[0].toUpperCase();
}

IconData _statusIcon(FriendRelationshipStatus status) {
  return switch (status) {
    FriendRelationshipStatus.self => Icons.account_circle_outlined,
    FriendRelationshipStatus.none => Icons.person_add_alt_1_outlined,
    FriendRelationshipStatus.friend => Icons.people_alt_outlined,
    FriendRelationshipStatus.outgoingPending => Icons.schedule_send_outlined,
    FriendRelationshipStatus.incomingPending =>
      Icons.mark_email_unread_outlined,
  };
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

IconData _statusIconForInvite(SharedSessionInviteStatus status) {
  return switch (status) {
    SharedSessionInviteStatus.pending => Icons.schedule_outlined,
    SharedSessionInviteStatus.accepted => Icons.check_circle_outline,
    SharedSessionInviteStatus.rejected => Icons.block_outlined,
    SharedSessionInviteStatus.canceled => Icons.cancel_outlined,
  };
}
