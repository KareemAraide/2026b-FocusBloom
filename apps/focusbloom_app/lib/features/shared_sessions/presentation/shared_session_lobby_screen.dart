import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/data/task_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/timer_launch_request.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/focus_mode_task_control.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';
import '../../../shared/state/focus_mode_store.dart';
import '../data/shared_session_timer_service.dart';
import '../models/shared_session_invite.dart';
import '../models/shared_session_lobby_request.dart';
import '../models/shared_session_timer.dart';

class SharedSessionLobbyScreen extends StatefulWidget {
  const SharedSessionLobbyScreen({required this.request, super.key});

  final SharedSessionLobbyRequest request;

  @override
  State<SharedSessionLobbyScreen> createState() =>
      _SharedSessionLobbyScreenState();
}

class _SharedSessionLobbyScreenState extends State<SharedSessionLobbyScreen> {
  FocusTask? _task;
  String? _sessionId;
  bool _loading = true;
  bool _busy = false;
  bool _navigatedToTimer = false;
  Timer? _presenceTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLobby());
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    final sessionId = _sessionId;
    if (!_navigatedToTimer && sessionId != null && sessionId.isNotEmpty) {
      unawaited(SharedSessionTimerService.instance.leaveLobby(sessionId));
    }
    super.dispose();
  }

  Future<void> _loadLobby() async {
    try {
      await FocusModeStore.instance.applyDefaultsFromUserSettings();
      final task = await TaskService.instance.getTaskById(
        widget.request.taskId,
      );
      if (task == null) {
        if (!mounted) return;
        setState(() {
          _loading = false;
        });
        _showMessage('This task no longer exists.');
        return;
      }
      final sessionId = await SharedSessionTimerService.instance
          .openLobbyForTask(task);
      if (!mounted) return;
      FocusModeStore.instance.setEnabled(task.focusModeDefaultEnabled);
      setState(() {
        _task = task;
        _sessionId = sessionId;
        _loading = false;
      });
      _startPresenceHeartbeat(sessionId);
    } on SharedSessionTimerException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
      _showMessage(error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
      _showMessage('Could not open shared lobby.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _startPresenceHeartbeat(String sessionId) {
    _presenceTimer?.cancel();
    unawaited(SharedSessionTimerService.instance.touchPresence(sessionId));
    _presenceTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(SharedSessionTimerService.instance.touchPresence(sessionId));
    });
  }

  Future<void> _setReady(bool ready) async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    setState(() {
      _busy = true;
    });
    try {
      await SharedSessionTimerService.instance.setReady(
        sessionId: sessionId,
        ready: ready,
      );
    } catch (_) {
      if (mounted) _showMessage('Could not update ready status.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _start({required bool startAnyway}) async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    setState(() {
      _busy = true;
    });
    try {
      await SharedSessionTimerService.instance.startTimer(
        sessionId: sessionId,
        startAnyway: startAnyway,
      );
    } on SharedSessionTimerException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('Could not start shared timer.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _cancelOrLeave(SharedSessionTimerSnapshot? session) async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    setState(() {
      _busy = true;
    });
    try {
      if (session?.canManageLobby(_currentUid) ?? false) {
        await SharedSessionTimerService.instance.cancelLobby(sessionId);
      } else {
        await SharedSessionTimerService.instance.leaveLobby(sessionId);
      }
      if (mounted) Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) _showMessage('Could not leave the lobby.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  String get _currentUid {
    return FirebaseAuth.instance.currentUser?.uid ?? '';
  }

  void _handleSessionUpdate(SharedSessionTimerSnapshot? session) {
    final task = _task;
    if (_navigatedToTimer || session == null || task == null) return;
    if (session.status != SharedSessionTimerStatus.running &&
        session.status != SharedSessionTimerStatus.paused) {
      return;
    }
    _navigatedToTimer = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focusStore = FocusModeStore.instance;
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.timer,
        arguments: TimerLaunchRequest(
          taskId: task.id,
          taskTitle: task.title,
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessionId = _sessionId;
    return AppScaffold(
      title: 'Shared Lobby',
      currentRoute: AppRoutes.timer,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : sessionId == null
            ? const _LobbyEmptyState()
            : StreamBuilder<SharedSessionTimerSnapshot?>(
                stream: SharedSessionTimerService.instance.watchSession(
                  sessionId,
                ),
                builder: (context, snapshot) {
                  final session = snapshot.data;
                  _handleSessionUpdate(session);
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      session == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (session == null) return const _LobbyEmptyState();
                  return _LobbyContent(
                    session: session,
                    busy: _busy,
                    onReadyChanged: _setReady,
                    onStartAll: () => _start(startAnyway: false),
                    onStartAnyway: () => _start(startAnyway: true),
                    onCancelOrLeave: () => _cancelOrLeave(session),
                    onOpenFocusModeSettings: _openFocusModeSettingsSheet,
                  );
                },
              ),
      ),
    );
  }

  Future<void> _openFocusModeSettingsSheet() async {
    final store = FocusModeStore.instance;
    await showFocusModeTaskSettingsSheet(
      context: context,
      store: store,
      enabled: store.enabled,
      onEnabledChanged: store.setEnabled,
    );
  }
}

class _LobbyContent extends StatelessWidget {
  const _LobbyContent({
    required this.session,
    required this.busy,
    required this.onReadyChanged,
    required this.onStartAll,
    required this.onStartAnyway,
    required this.onCancelOrLeave,
    required this.onOpenFocusModeSettings,
  });

  final SharedSessionTimerSnapshot session;
  final bool busy;
  final ValueChanged<bool> onReadyChanged;
  final VoidCallback onStartAll;
  final VoidCallback onStartAnyway;
  final VoidCallback onCancelOrLeave;
  final VoidCallback onOpenFocusModeSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final canManageLobby = session.canManageLobby(currentUid);
    final ready = session.isReady(currentUid);
    final visibleMembers = session.members
        .where((member) => member.status != SharedSessionParticipantStatus.left)
        .toList(growable: false);
    final visibleMemberUids = visibleMembers
        .map((member) => member.uid)
        .toSet();
    final onlineReadyUids = visibleMembers
        .where((member) => member.ready && !member.isOffline)
        .map((member) => member.uid)
        .toSet();
    final readyCount = onlineReadyUids.where(visibleMemberUids.contains).length;
    final totalCount = visibleMembers.length;
    final allReady =
        totalCount > 0 &&
        visibleMembers.every((member) => member.ready && !member.isOffline);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      children: [
        Text(
          session.title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$readyCount/$totalCount ready',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final member in visibleMembers) ...[
                  _LobbyMemberTile(member: member),
                  if (member != visibleMembers.last) const Divider(height: 18),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        AnimatedBuilder(
          animation: FocusModeStore.instance,
          builder: (context, child) {
            final store = FocusModeStore.instance;
            return FocusModeTaskControl(
              enabled: store.enabled,
              blockedCount: store.blockedCount,
              strictMode: store.strictMode,
              useDoNotDisturb: store.useDoNotDisturb,
              targetRingerMode: store.targetRingerMode,
              locked: busy,
              onEnabledChanged: store.setEnabled,
              onOpenSettings: onOpenFocusModeSettings,
            );
          },
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy ? null : () => onReadyChanged(!ready),
          icon: Icon(ready ? Icons.undo_rounded : Icons.check_rounded),
          label: Text(ready ? 'Mark not ready' : 'I am ready'),
        ),
        if (canManageLobby) ...[
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: busy || !allReady ? null : onStartAll,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start shared timer'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: busy ? null : onStartAnyway,
            icon: const Icon(Icons.fast_forward_rounded),
            label: const Text('Start with ready participants'),
          ),
        ],
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: busy ? null : onCancelOrLeave,
          icon: Icon(
            canManageLobby ? Icons.close_rounded : Icons.logout_rounded,
          ),
          label: Text(canManageLobby ? 'Cancel lobby' : 'Leave lobby'),
        ),
      ],
    );
  }
}

class _LobbyMemberTile extends StatelessWidget {
  const _LobbyMemberTile({required this.member});

  final SharedSessionLobbyMember member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final email = member.email?.trim();
    return Row(
      children: [
        HomeAvatar(
          size: 48,
          showFrame: true,
          animateMotion: false,
          animateStateSwap: false,
          skinPackageId:
              member.skinPackageId ?? AvatarAssetCatalog.defaultSkinPackageId,
          stateOverride: member.avatarState ?? AvatarVisualState.idle,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                member.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (email != null &&
                  email.isNotEmpty &&
                  email.toLowerCase() != member.name.toLowerCase()) ...[
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        _LobbyStatusChip(member: member),
      ],
    );
  }
}

class _LobbyStatusChip extends StatelessWidget {
  const _LobbyStatusChip({required this.member});

  final SharedSessionLobbyMember member;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground, icon) = member.isOffline
        ? (
            colors.surfaceContainerHighest,
            colors.onSurfaceVariant,
            Icons.cloud_off_outlined,
          )
        : member.ready
        ? (
            colors.primaryContainer,
            colors.onPrimaryContainer,
            Icons.check_circle_outline,
          )
        : (
            colors.secondaryContainer,
            colors.onSecondaryContainer,
            Icons.schedule_rounded,
          );
    return Container(
      constraints: const BoxConstraints(maxWidth: 118),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              member.statusLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w900,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LobbyEmptyState extends StatelessWidget {
  const _LobbyEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('This shared lobby is not available.'),
      ),
    );
  }
}
