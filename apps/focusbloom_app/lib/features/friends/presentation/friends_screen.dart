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
  final _searchController = TextEditingController();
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

  Future<void> _addFriendByEmail() async {
    FocusScope.of(context).unfocus();
    final email = _searchController.text.trim();
    if (email.isEmpty) {
      setState(() {
        _searchMessage = 'Enter an email to add a friend.';
      });
      return;
    }

    final online = await AppConnectivityStore.instance.refreshNow();
    if (!online) {
      setState(() {
        _searchMessage =
            'Searching for friends requires an internet connection.';
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _searchMessage = null;
    });

    try {
      final result = await FriendsService.instance.searchUserByEmail(email);
      if (!mounted) return;
      if (result == null) {
        const message = 'No FocusBloom user found with that email.';
        setState(() {
          _searchMessage = message;
        });
        _showMessage(message);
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
          _searchMessage = blockedMessage;
        });
        _showMessage(blockedMessage);
        return;
      }

      await FriendsService.instance.sendFriendRequest(result.user);
      if (!mounted) return;
      const message = 'Friend request sent.';
      _searchController.clear();
      setState(() {
        _searchMessage = message;
      });
      _showMessage(message);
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
      setState(() {
        _searchMessage = null;
      });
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
                textInputAction: TextInputAction.send,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: 'Friend email',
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
                          key: const Key('friends_add_friend_button'),
                          tooltip: 'Add friend',
                          onPressed: _addFriendByEmail,
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                        ),
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _addFriendByEmail(),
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
            Expanded(
              child: _FriendsList(
                busyActionId: _busyActionId,
                onRemove: _remove,
              ),
            ),
          ],
        ),
      ),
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
          return const _EmptyFriendsState(
            icon: Icons.error_outline,
            message: 'Could not load friends.',
          );
        }
        final friends = snapshot.data ?? const <FriendListItem>[];
        if (friends.isEmpty) {
          return const _EmptyFriendsState(
            icon: Icons.people_outline,
            message: 'No friends yet.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
          itemCount: friends.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return _SectionHeader(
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
                leading: FriendAvatar(
                  skinPackageId: friend.skinPackageId,
                  size: 48,
                ),
                title: _PrimaryText(friend.displayLabel),
                subtitle: Text(
                  friend.displayLabel == friend.email
                      ? 'Friends since ${_formatDate(context, friend.sinceAt)}'
                      : '${friend.email} • Friends since ${_formatDate(context, friend.sinceAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                onTap: () => Navigator.of(
                  context,
                ).pushNamed(AppRoutes.friendDetail, arguments: friend),
              ),
            );
          },
        );
      },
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
