import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/state/app_connectivity_store.dart';
import '../data/friends_service.dart';
import '../models/friend_models.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

enum _FriendsView { friends, pending }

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
              child: _view == _FriendsView.friends
                  ? _FriendsList(busyActionId: _busyActionId, onRemove: _remove)
                  : _PendingRequestsList(
                      busyActionId: _busyActionId,
                      onAccept: _accept,
                      onReject: _reject,
                      onCancel: _cancel,
                    ),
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
            final friendsCount = friendsSnapshot.data?.length;
            final pendingCount = requestsSnapshot.data?.length;
            return SizedBox(
              width: double.infinity,
              child: SegmentedButton<_FriendsView>(
                segments: [
                  ButtonSegment<_FriendsView>(
                    value: _FriendsView.friends,
                    icon: const Icon(Icons.people_outline),
                    label: Text(_labelWithCount('Friends', friendsCount)),
                  ),
                  ButtonSegment<_FriendsView>(
                    value: _FriendsView.pending,
                    icon: const Icon(Icons.pending_actions_outlined),
                    label: Text(_labelWithCount('Pending', pendingCount)),
                  ),
                ],
                selected: <_FriendsView>{view},
                onSelectionChanged: (selection) => onChanged(selection.first),
              ),
            );
          },
        );
      },
    );
  }

  String _labelWithCount(String label, int? count) {
    if (count == null || count <= 0) return label;
    return '$label $count';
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
          itemCount: friends.length,
          itemBuilder: (context, index) {
            final friend = friends[index];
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
