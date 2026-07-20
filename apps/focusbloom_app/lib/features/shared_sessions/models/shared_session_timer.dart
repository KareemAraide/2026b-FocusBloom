import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import 'shared_session_invite.dart';

enum SharedSessionTimerStatus {
  idle,
  lobby,
  running,
  paused,
  completed,
  stopped,
  canceled,
}

extension SharedSessionTimerStatusX on SharedSessionTimerStatus {
  String get firestoreValue => switch (this) {
    SharedSessionTimerStatus.idle => 'idle',
    SharedSessionTimerStatus.lobby => 'lobby',
    SharedSessionTimerStatus.running => 'running',
    SharedSessionTimerStatus.paused => 'paused',
    SharedSessionTimerStatus.completed => 'completed',
    SharedSessionTimerStatus.stopped => 'stopped',
    SharedSessionTimerStatus.canceled => 'canceled',
  };

  static SharedSessionTimerStatus fromFirestore(String? value) {
    return switch (value) {
      'lobby' => SharedSessionTimerStatus.lobby,
      'running' => SharedSessionTimerStatus.running,
      'paused' => SharedSessionTimerStatus.paused,
      'completed' => SharedSessionTimerStatus.completed,
      'stopped' => SharedSessionTimerStatus.stopped,
      'canceled' => SharedSessionTimerStatus.canceled,
      _ => SharedSessionTimerStatus.idle,
    };
  }
}

class SharedSessionLobbyMember {
  const SharedSessionLobbyMember({
    required this.uid,
    required this.name,
    required this.taskId,
    this.email,
    this.skinPackageId,
    this.avatarState,
    required this.status,
    required this.ready,
    this.online = false,
    required this.inStartedGroup,
    required this.accumulatedActiveSeconds,
    this.activeStartedAt,
    this.lastSeenAt,
  });

  final String uid;
  final String name;
  final String taskId;
  final String? email;
  final String? skinPackageId;
  final AvatarVisualState? avatarState;
  final SharedSessionParticipantStatus status;
  final bool ready;
  final bool online;
  final bool inStartedGroup;
  final int accumulatedActiveSeconds;
  final DateTime? activeStartedAt;
  final DateTime? lastSeenAt;

  SharedSessionLobbyMember copyWith({
    String? name,
    String? taskId,
    String? email,
    String? skinPackageId,
    AvatarVisualState? avatarState,
    SharedSessionParticipantStatus? status,
    bool? ready,
    bool? online,
    bool? inStartedGroup,
    int? accumulatedActiveSeconds,
    DateTime? activeStartedAt,
    DateTime? lastSeenAt,
  }) {
    return SharedSessionLobbyMember(
      uid: uid,
      name: name ?? this.name,
      taskId: taskId ?? this.taskId,
      email: email ?? this.email,
      skinPackageId: skinPackageId ?? this.skinPackageId,
      avatarState: avatarState ?? this.avatarState,
      status: status ?? this.status,
      ready: ready ?? this.ready,
      online: online ?? this.online,
      inStartedGroup: inStartedGroup ?? this.inStartedGroup,
      accumulatedActiveSeconds:
          accumulatedActiveSeconds ?? this.accumulatedActiveSeconds,
      activeStartedAt: activeStartedAt ?? this.activeStartedAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  bool get isOffline {
    if (!online) return true;
    final seenAt = lastSeenAt;
    if (seenAt == null) return false;
    return DateTime.now().difference(seenAt) > const Duration(seconds: 45);
  }

  String get statusLabel {
    if (isOffline) return 'Offline';
    if (status == SharedSessionParticipantStatus.focusing) {
      return 'Focusing';
    }
    if (status == SharedSessionParticipantStatus.left) {
      return 'Left';
    }
    if (status == SharedSessionParticipantStatus.finished) {
      return 'Finished';
    }
    return ready ? 'Ready' : 'Not ready';
  }

  int activeSecondsAt(DateTime now) {
    final activeStarted = activeStartedAt;
    if (activeStarted == null ||
        status != SharedSessionParticipantStatus.focusing) {
      return accumulatedActiveSeconds;
    }
    return (accumulatedActiveSeconds + now.difference(activeStarted).inSeconds)
        .clamp(0, 24 * 60 * 60);
  }
}

class SharedSessionTimerSnapshot {
  const SharedSessionTimerSnapshot({
    required this.sessionId,
    required this.ownerUid,
    required this.ownerTaskId,
    required this.title,
    required this.totalSeconds,
    required this.canInviteeEdit,
    required this.status,
    required this.readyUids,
    required this.startedWithUids,
    required this.members,
    required this.remainingSecondsSnapshot,
    this.startedAt,
    this.pausedAt,
    this.stopMode,
    this.lastActionByUid,
  });

  final String sessionId;
  final String ownerUid;
  final String ownerTaskId;
  final String title;
  final int totalSeconds;
  final bool canInviteeEdit;
  final SharedSessionTimerStatus status;
  final List<String> readyUids;
  final List<String> startedWithUids;
  final List<SharedSessionLobbyMember> members;
  final int remainingSecondsSnapshot;
  final DateTime? startedAt;
  final DateTime? pausedAt;
  final String? stopMode;
  final String? lastActionByUid;

  SharedSessionTimerSnapshot copyWith({
    List<SharedSessionLobbyMember>? members,
  }) {
    return SharedSessionTimerSnapshot(
      sessionId: sessionId,
      ownerUid: ownerUid,
      ownerTaskId: ownerTaskId,
      title: title,
      totalSeconds: totalSeconds,
      canInviteeEdit: canInviteeEdit,
      status: status,
      readyUids: readyUids,
      startedWithUids: startedWithUids,
      members: members ?? this.members,
      remainingSecondsSnapshot: remainingSecondsSnapshot,
      startedAt: startedAt,
      pausedAt: pausedAt,
      stopMode: stopMode,
      lastActionByUid: lastActionByUid,
    );
  }

  bool get isActiveTimer =>
      status == SharedSessionTimerStatus.running ||
      status == SharedSessionTimerStatus.paused;

  bool get isTerminal =>
      status == SharedSessionTimerStatus.completed ||
      status == SharedSessionTimerStatus.stopped ||
      status == SharedSessionTimerStatus.canceled;

  bool isOwner(String uid) => ownerUid == uid;

  bool canManageLobby(String uid) {
    if (uid.isEmpty) return false;
    if (isOwner(uid)) return true;
    final member = memberFor(uid);
    if (member == null) return false;
    return canInviteeEdit &&
        member.status != SharedSessionParticipantStatus.declined &&
        member.status != SharedSessionParticipantStatus.left;
  }

  bool isReady(String uid) => readyUids.contains(uid);

  bool isStartedParticipant(String uid) =>
      startedWithUids.isEmpty || startedWithUids.contains(uid);

  SharedSessionLobbyMember? memberFor(String uid) {
    for (final member in members) {
      if (member.uid == uid) return member;
    }
    return null;
  }

  int activeSecondsFor(String uid, DateTime now) {
    return memberFor(uid)?.activeSecondsAt(now) ?? 0;
  }

  int remainingSecondsAt(DateTime now) {
    final safeSnapshot = remainingSecondsSnapshot <= 0
        ? totalSeconds
        : remainingSecondsSnapshot;
    if (status != SharedSessionTimerStatus.running || startedAt == null) {
      return safeSnapshot.clamp(0, totalSeconds);
    }
    final elapsed = now.difference(startedAt!).inSeconds;
    return (safeSnapshot - elapsed).clamp(0, totalSeconds);
  }

  factory SharedSessionTimerSnapshot.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final timer = data['timer'] is Map
        ? Map<String, dynamic>.from(data['timer'] as Map)
        : const <String, dynamic>{};
    final lobby = data['lobby'] is Map
        ? Map<String, dynamic>.from(data['lobby'] as Map)
        : const <String, dynamic>{};
    final totalSeconds = timer['totalSeconds'] is num
        ? (timer['totalSeconds'] as num).toInt()
        : data['workTimeSeconds'] is num
        ? (data['workTimeSeconds'] as num).toInt()
        : 30 * 60;
    final readyUids = _readStringList(lobby['readyUids']);
    final startedWithUids = _readStringList(lobby['startedWithUids']);
    return SharedSessionTimerSnapshot(
      sessionId: doc.id,
      ownerUid: (data['ownerUid'] as String?)?.trim() ?? '',
      ownerTaskId: (data['ownerTaskId'] as String?)?.trim() ?? '',
      title: (data['title'] as String?)?.trim().isNotEmpty == true
          ? (data['title'] as String).trim()
          : 'Shared session',
      totalSeconds: totalSeconds.clamp(1, 24 * 60 * 60),
      canInviteeEdit: data['canInviteeEdit'] == true,
      status: SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      ),
      readyUids: readyUids,
      startedWithUids: startedWithUids,
      members: _readMembers(
        data['members'],
        readyUids: readyUids,
        startedWithUids: startedWithUids,
      ),
      remainingSecondsSnapshot: timer['remainingSecondsSnapshot'] is num
          ? (timer['remainingSecondsSnapshot'] as num).toInt()
          : totalSeconds,
      startedAt: _readTimestamp(timer['startedAt']),
      pausedAt: _readTimestamp(timer['pausedAt']),
      stopMode: (timer['stopMode'] as String?)?.trim(),
      lastActionByUid: (timer['lastActionByUid'] as String?)?.trim(),
    );
  }

  static List<SharedSessionLobbyMember> _readMembers(
    dynamic value, {
    required List<String> readyUids,
    required List<String> startedWithUids,
  }) {
    if (value is! Map) return const <SharedSessionLobbyMember>[];
    final members = <SharedSessionLobbyMember>[];
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      final member = entry.value;
      if (uid.isEmpty || member is! Map) continue;
      final statusText = (member['status'] as String?)?.trim();
      final status = SharedSessionParticipantStatusX.fromFirestore(statusText);
      if (status == SharedSessionParticipantStatus.declined ||
          statusText == 'removed' ||
          statusText == 'deleted') {
        continue;
      }
      final email = (member['email'] as String?)?.trim();
      final displayName = (member['displayName'] as String?)?.trim();
      members.add(
        SharedSessionLobbyMember(
          uid: uid,
          taskId: (member['taskId'] as String?)?.trim() ?? '',
          name: displayName == null || displayName.isEmpty
              ? email == null || email.isEmpty
                    ? 'FocusBloom user'
                    : email
              : displayName,
          email: email == null || email.isEmpty ? null : email,
          skinPackageId: (member['skinPackageId'] as String?)?.trim(),
          avatarState: _readAvatarState(member['avatarState']),
          status: status,
          ready: readyUids.contains(uid),
          online: member['online'] == true,
          inStartedGroup:
              startedWithUids.isEmpty || startedWithUids.contains(uid),
          accumulatedActiveSeconds: member['accumulatedActiveSeconds'] is num
              ? (member['accumulatedActiveSeconds'] as num).toInt()
              : 0,
          activeStartedAt: _readTimestamp(member['activeStartedAt']),
          lastSeenAt: _readTimestamp(member['lastSeenAt']),
        ),
      );
    }
    members.sort((a, b) {
      if (a.ready != b.ready) return a.ready ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return members;
  }

  static AvatarVisualState? _readAvatarState(dynamic value) {
    final text = value is String ? value.trim() : '';
    if (text.isEmpty) return null;
    for (final state in AvatarVisualState.values) {
      if (state.name == text) return state;
    }
    return null;
  }

  static DateTime? _readTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return null;
  }

  static List<String> _readStringList(dynamic value) {
    return (value as List<dynamic>?)
            ?.whereType<String>()
            .map((uid) => uid.trim())
            .where((uid) => uid.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
  }
}
