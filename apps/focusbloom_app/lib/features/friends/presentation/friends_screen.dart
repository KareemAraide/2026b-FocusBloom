import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../data/friends_service.dart';
import '../models/friend_models.dart';
import 'friend_avatar.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _friendSearchController = TextEditingController();
  String _friendSearchQuery = '';
  String? _busyActionId;

  @override
  void initState() {
    super.initState();
    unawaited(FriendsService.instance.ensureCurrentUserProfile());
  }

  @override
  void dispose() {
    _friendSearchController.dispose();
    super.dispose();
  }

  Future<void> _remove(FriendListItem friend) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Remove Friend'),
          content: Text('Remove ${friend.displayLabel} from your friends?'),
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

    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      _showMessage('Friend actions require an internet connection.');
      return;
    }

    setState(() {
      _busyActionId = 'remove-${friend.uid}';
    });

    try {
      await FriendsService.instance.removeFriend(friend.uid);
      if (!mounted) return;
      _showMessage('Friend removed.');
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

  Future<void> _acceptRequest(FriendRequestItem request) async {
    await _runFriendAction(
      busyActionId: 'accept-${request.id}',
      action: () => FriendsService.instance.acceptRequest(request.id),
      successMessage: 'Friend request accepted.',
    );
  }

  Future<void> _declineRequest(FriendRequestItem request) async {
    await _runFriendAction(
      busyActionId: 'decline-${request.id}',
      action: () => FriendsService.instance.rejectRequest(request.id),
      successMessage: 'Friend request declined.',
    );
  }

  Future<void> _cancelRequest(FriendRequestItem request) async {
    await _runFriendAction(
      busyActionId: 'cancel-${request.id}',
      action: () => FriendsService.instance.cancelRequest(request.id),
      successMessage: 'Friend request canceled.',
    );
  }

  Future<void> _runFriendAction({
    required String busyActionId,
    required Future<void> Function() action,
    required String successMessage,
  }) async {
    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      _showMessage('Friend actions require an internet connection.');
      return;
    }

    setState(() {
      _busyActionId = busyActionId;
    });

    try {
      await action();
      if (!mounted) return;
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

  void _updateFriendSearch(String value) {
    setState(() {
      _friendSearchQuery = value.trim();
    });
  }

  void _clearFriendSearch() {
    _friendSearchController.clear();
    _updateFriendSearch('');
  }

  Future<void> _openAddFriendDialog() async {
    final message = await showDialog<String>(
      context: context,
      builder: (_) => const _AddFriendByEmailDialog(),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Friends',
      currentRoute: AppRoutes.friends,
      floatingActionButton: FloatingActionButton(
        key: const Key('friends_add_friend_button'),
        tooltip: 'Add friend',
        onPressed: _openAddFriendDialog,
        child: const Icon(Icons.person_add_alt_1_outlined),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                key: const Key('friends_filter_field'),
                controller: _friendSearchController,
                textInputAction: TextInputAction.search,
                keyboardType: TextInputType.text,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Search Friends',
                  hintText: 'Name or email',
                  prefixIcon: const Icon(Icons.search_outlined),
                  suffixIcon: _friendSearchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: _clearFriendSearch,
                          icon: const Icon(Icons.close),
                        ),
                  border: const OutlineInputBorder(),
                ),
                onChanged: _updateFriendSearch,
              ),
            ),
            Expanded(
              child: _FriendsList(
                busyActionId: _busyActionId,
                onRemove: _remove,
                onAcceptRequest: _acceptRequest,
                onDeclineRequest: _declineRequest,
                onCancelRequest: _cancelRequest,
                searchQuery: _friendSearchQuery,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddFriendByEmailDialog extends StatefulWidget {
  const _AddFriendByEmailDialog();

  @override
  State<_AddFriendByEmailDialog> createState() =>
      _AddFriendByEmailDialogState();
}

class _AddFriendByEmailDialogState extends State<_AddFriendByEmailDialog> {
  final _emailController = TextEditingController();
  String? _message;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() {
        _message = 'Enter an email to add a friend.';
      });
      return;
    }

    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      setState(() {
        _message = 'Adding friends requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _message = null;
    });

    try {
      final result = await FriendsService.instance.searchUserByEmail(email);
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _message = 'No FocusBloom user found with that email.';
        });
        return;
      }

      final blockedMessage = switch (result.status) {
        FriendRelationshipStatus.self =>
          'You cannot send a request to yourself.',
        FriendRelationshipStatus.friend => 'You are already friends.',
        FriendRelationshipStatus.outgoingPending =>
          'Friend request already sent.',
        FriendRelationshipStatus.incomingPending =>
          'This user already sent you a request. Check notifications.',
        FriendRelationshipStatus.none => null,
      };
      if (blockedMessage != null) {
        setState(() {
          _message = blockedMessage;
        });
        return;
      }

      await FriendsService.instance.sendFriendRequest(result.user);
      if (!mounted) return;
      Navigator.of(context).pop('Friend request sent.');
    } on FriendActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message ?? 'Could not add friend.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Could not add friend.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Add Friend'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('friends_add_email_field'),
              controller: _emailController,
              autofocus: true,
              enabled: !_isSubmitting,
              textInputAction: TextInputAction.send,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Friend Email',
                hintText: 'friend@example.com',
                prefixIcon: Icon(Icons.mail_outline),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _isSubmitting ? null : _submit(),
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _isSubmitting ? null : _submit,
          icon: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.person_add_alt_1_outlined),
          label: const Text('Add'),
        ),
      ],
    );
  }
}

class _FriendsList extends StatelessWidget {
  const _FriendsList({
    required this.busyActionId,
    required this.onRemove,
    required this.onAcceptRequest,
    required this.onDeclineRequest,
    required this.onCancelRequest,
    required this.searchQuery,
  });

  final String? busyActionId;
  final ValueChanged<FriendListItem> onRemove;
  final ValueChanged<FriendRequestItem> onAcceptRequest;
  final ValueChanged<FriendRequestItem> onDeclineRequest;
  final ValueChanged<FriendRequestItem> onCancelRequest;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FriendRequestItem>>(
      stream: FriendsService.instance.watchPendingRequests(),
      builder: (context, requestSnapshot) {
        return StreamBuilder<List<FriendListItem>>(
          stream: FriendsService.instance.watchFriends(),
          builder: (context, friendSnapshot) {
            final isLoading =
                requestSnapshot.connectionState == ConnectionState.waiting ||
                friendSnapshot.connectionState == ConnectionState.waiting;
            if (isLoading &&
                !requestSnapshot.hasData &&
                !friendSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (requestSnapshot.hasError || friendSnapshot.hasError) {
              return const _EmptyFriendsState(
                icon: Icons.error_outline,
                message: 'Could not load friends.',
              );
            }

            final pendingRequests = _filterFriendRequests(
              requestSnapshot.data ?? const <FriendRequestItem>[],
              searchQuery,
            );
            final visibleFriends = _filterFriends(
              friendSnapshot.data ?? const <FriendListItem>[],
              searchQuery,
            );
            final hasQuery = searchQuery.trim().isNotEmpty;
            if (pendingRequests.isEmpty && visibleFriends.isEmpty) {
              return _EmptyFriendsState(
                icon: hasQuery
                    ? Icons.search_off_outlined
                    : Icons.people_outline,
                message: hasQuery
                    ? 'No friends or requests match your search.'
                    : 'No friends or pending requests yet.',
              );
            }

            final children = <Widget>[
              if (pendingRequests.isNotEmpty) ...[
                _SectionHeader(
                  icon: Icons.person_add_alt_1_outlined,
                  label: 'Pending Requests',
                  count: pendingRequests.length,
                ),
                for (final request in pendingRequests)
                  _PendingRequestCard(
                    request: request,
                    busyActionId: busyActionId,
                    onAccept: onAcceptRequest,
                    onDecline: onDeclineRequest,
                    onCancel: onCancelRequest,
                  ),
              ],
              if (visibleFriends.isNotEmpty) ...[
                _SectionHeader(
                  icon: Icons.people_outline,
                  label: 'Friends',
                  count: visibleFriends.length,
                ),
                for (final friend in visibleFriends)
                  _FriendListCard(
                    friend: friend,
                    isBusy: busyActionId == 'remove-${friend.uid}',
                    onRemove: onRemove,
                  ),
              ],
            ];

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              itemCount: children.length,
              itemBuilder: (context, index) => children[index],
            );
          },
        );
      },
    );
  }
}

class _PendingRequestCard extends StatelessWidget {
  const _PendingRequestCard({
    required this.request,
    required this.busyActionId,
    required this.onAccept,
    required this.onDecline,
    required this.onCancel,
  });

  final FriendRequestItem request;
  final String? busyActionId;
  final ValueChanged<FriendRequestItem> onAccept;
  final ValueChanged<FriendRequestItem> onDecline;
  final ValueChanged<FriendRequestItem> onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIncoming = request.direction == FriendRequestDirection.incoming;
    final displayName = request.displayLabel;
    final showEmail = displayName != request.otherEmail;
    final acceptBusy = busyActionId == 'accept-${request.id}';
    final declineBusy = busyActionId == 'decline-${request.id}';
    final cancelBusy = busyActionId == 'cancel-${request.id}';
    final isBusy = acceptBusy || declineBusy || cancelBusy;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            FriendAvatar(friendUid: request.otherUid, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PrimaryText(displayName),
                  const SizedBox(height: 3),
                  if (showEmail) ...[
                    Text(
                      request.otherEmail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    isIncoming ? 'Wants to be friends' : 'Request sent',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isIncoming) ...[
              IconButton.filledTonal(
                tooltip: 'Accept request',
                onPressed: isBusy ? null : () => onAccept(request),
                icon: acceptBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
              ),
              IconButton(
                tooltip: 'Decline request',
                onPressed: isBusy ? null : () => onDecline(request),
                icon: declineBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.close),
              ),
            ] else
              IconButton(
                tooltip: 'Cancel request',
                onPressed: isBusy ? null : () => onCancel(request),
                icon: cancelBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.undo_outlined),
              ),
          ],
        ),
      ),
    );
  }
}

List<FriendRequestItem> _filterFriendRequests(
  List<FriendRequestItem> requests,
  String query,
) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) return requests;
  return requests
      .where((request) {
        final displayName = request.displayLabel.toLowerCase();
        final email = request.otherEmail.toLowerCase();
        final status = request.direction == FriendRequestDirection.incoming
            ? 'incoming'
            : 'request sent';
        return displayName.contains(normalizedQuery) ||
            email.contains(normalizedQuery) ||
            status.contains(normalizedQuery);
      })
      .toList(growable: false);
}

List<FriendListItem> _filterFriends(
  List<FriendListItem> friends,
  String query,
) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) return friends;
  return friends
      .where((friend) {
        final displayName = friend.displayLabel.toLowerCase();
        final email = friend.email.toLowerCase();
        return displayName.contains(normalizedQuery) ||
            email.contains(normalizedQuery);
      })
      .toList(growable: false);
}

class _FriendListCard extends StatelessWidget {
  const _FriendListCard({
    required this.friend,
    required this.isBusy,
    required this.onRemove,
  });

  final FriendListItem friend;
  final bool isBusy;
  final ValueChanged<FriendListItem> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showEmail = friend.displayLabel != friend.email;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(
          context,
        ).pushNamed(AppRoutes.friendDetail, arguments: friend),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              FriendAvatar(
                friendUid: friend.uid,
                skinPackageId: friend.skinPackageId,
                size: 52,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PrimaryText(friend.displayLabel),
                    const SizedBox(height: 3),
                    if (showEmail) ...[
                      Text(
                        friend.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      'Friends since ${_formatDate(context, friend.sinceAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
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
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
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

class _PrimaryText extends StatelessWidget {
  const _PrimaryText(this.value);

  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

String _formatDate(BuildContext context, DateTime value) {
  return MaterialLocalizations.of(context).formatCompactDate(value);
}
