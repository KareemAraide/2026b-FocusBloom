import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/rewards/life_momentum_calculator.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import '../models/shared_session_invite.dart';
import '../models/shared_session_timer.dart';

class SharedLiveSessionService {
  SharedLiveSessionService._();

  static final SharedLiveSessionService instance = SharedLiveSessionService._();

  static const String databaseUrl =
      'https://focusbloom-236272-2026b-default-rtdb.europe-west1.firebasedatabase.app';

  static const int offlineThresholdMs = 45000;

  StreamSubscription<DatabaseEvent>? _serverOffsetSubscription;
  int _serverOffsetMs = 0;

  FirebaseDatabase get _database => FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: databaseUrl,
  );

  DatabaseReference get _root => _database.ref('liveSharedSessions');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  String? get _email => FirebaseAuth.instance.currentUser?.email?.trim();

  String? get _displayName =>
      FirebaseAuth.instance.currentUser?.displayName?.trim();

  Stream<SharedSessionTimerSnapshot?> watchSession(String sessionId) {
    _startServerOffsetListener();
    final normalized = sessionId.trim();
    if (normalized.isEmpty) {
      return Stream<SharedSessionTimerSnapshot?>.value(null);
    }
    return _root.child(normalized).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is! Map) return null;
      return _sessionFromLiveMap(normalized, Map<String, dynamic>.from(value));
    });
  }

  Future<SharedSessionTimerSnapshot?> getSession(String sessionId) async {
    _startServerOffsetListener();
    final normalized = sessionId.trim();
    if (normalized.isEmpty) return null;
    final snapshot = await _root.child(normalized).get();
    final value = snapshot.value;
    if (value is! Map) return null;
    return _sessionFromLiveMap(normalized, Map<String, dynamic>.from(value));
  }

  Future<void> stopIfNoActiveParticipants(String sessionId) async {
    final uid = _requireUid();
    await _root.child(sessionId).runTransaction((value) {
      final data = _asStringMap(value);
      if (data == null) return Transaction.abort();
      final status = SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      );
      if (status != SharedSessionTimerStatus.running &&
          status != SharedSessionTimerStatus.paused) {
        return Transaction.success(data);
      }
      final members = _readMembers(data['members']);
      if (_hasActiveTimerParticipant(members)) {
        return Transaction.success(data);
      }
      _stopBecauseAllParticipantsLeft(data, uid, _serverNowMs());
      return Transaction.success(data);
    });
  }

  Future<void> openLobby({
    required String sessionId,
    required FocusTask task,
    required Map<String, Map<String, dynamic>> members,
    required String ownerUid,
    required bool canInviteeEdit,
  }) async {
    _startServerOffsetListener();
    final uid = _requireUid();
    final ref = _root.child(sessionId);
    final memberPayload = <String, dynamic>{};
    for (final entry in members.entries) {
      final memberUid = entry.key.trim();
      if (memberUid.isEmpty || _isHistoricalStatus(entry.value['status'])) {
        continue;
      }
      final existing = entry.value;
      memberPayload[memberUid] = {
        'uid': memberUid,
        'taskId': (existing['taskId'] as String?)?.trim() ?? '',
        'email': (existing['email'] as String?)?.trim() ?? '',
        'displayName': (existing['displayName'] as String?)?.trim() ?? '',
        'skinPackageId': (existing['skinPackageId'] as String?)?.trim() ?? '',
        'avatarState': (existing['avatarState'] as String?)?.trim() ?? 'idle',
        'ready': false,
        'online': false,
        'status': SharedSessionParticipantStatus.joined.firestoreValue,
        'accumulatedActiveMs': existing['accumulatedActiveSeconds'] is num
            ? (existing['accumulatedActiveSeconds'] as num).toInt() * 1000
            : 0,
        'lastSeenMs': existing['lastSeenAt'] is int
            ? existing['lastSeenAt']
            : 0,
      };
    }
    memberPayload[uid] = {
      ...Map<String, dynamic>.from(
        memberPayload[uid] as Map? ?? const <String, dynamic>{},
      ),
      ..._currentMemberPayload(
        taskId: task.id,
        status: 'pending_ready',
        ready: false,
        online: true,
      ),
    };

    await ref.update({
      'sessionId': sessionId,
      'ownerUid': ownerUid,
      'ownerTaskId': task.sharedSessionOriginalTaskId?.trim().isNotEmpty == true
          ? task.sharedSessionOriginalTaskId!.trim()
          : task.id,
      'title': task.title,
      'totalMs': task.workTimeSeconds * 1000,
      'baseRemainingMs': task.workTimeSeconds * 1000,
      'runningStartedAtMs': null,
      'pausedAtMs': null,
      'status': SharedSessionTimerStatus.lobby.firestoreValue,
      'canInviteeEdit': canInviteeEdit,
      'revision': ServerValue.increment(1),
      'lastActionByUid': uid,
      'updatedAtMs': ServerValue.timestamp,
      'members': memberPayload,
    });
    await _connectPresence(sessionId, taskId: task.id, status: 'pending_ready');
  }

  Future<void> connectPresence({
    required String sessionId,
    required String taskId,
    required String status,
  }) {
    return _connectPresence(sessionId, taskId: taskId, status: status);
  }

  Future<void> _connectPresence(
    String sessionId, {
    required String taskId,
    required String status,
  }) async {
    final uid = _requireUid();
    final memberRef = _root.child(sessionId).child('members').child(uid);
    await memberRef.onDisconnect().update({
      'online': false,
      'ready': false,
      'inSession': false,
      'status': SharedSessionParticipantStatus.joined.firestoreValue,
      'activeStartedAtMs': null,
      'lastSeenMs': ServerValue.timestamp,
      'updatedAtMs': ServerValue.timestamp,
    });
    await memberRef.update(
      _currentMemberPayload(taskId: taskId, status: status, online: true),
    );
  }

  Future<void> setReady({
    required String sessionId,
    required bool ready,
  }) async {
    final uid = _requireUid();
    await _root.child(sessionId).child('members').child(uid).update({
      'ready': ready,
      'online': true,
      'status': ready ? 'ready' : 'pending_ready',
      'avatarState': _currentAvatarState.name,
      'skinPackageId': AppSettingsStore.instance.settings.selectedSkinPackageId,
      'lastSeenMs': ServerValue.timestamp,
      'updatedAtMs': ServerValue.timestamp,
    });
  }

  Future<void> leaveLobby(String sessionId) async {
    final uid = _requireUid();
    await _root.child(sessionId).child('members').child(uid).update({
      'ready': false,
      'online': false,
      'status': SharedSessionParticipantStatus.joined.firestoreValue,
      'lastSeenMs': ServerValue.timestamp,
      'updatedAtMs': ServerValue.timestamp,
    });
  }

  Future<void> touchPresence(String sessionId) async {
    final uid = _requireUid();
    await _root.child(sessionId).child('members').child(uid).update({
      'online': true,
      'avatarState': _currentAvatarState.name,
      'skinPackageId': AppSettingsStore.instance.settings.selectedSkinPackageId,
      'lastSeenMs': ServerValue.timestamp,
      'updatedAtMs': ServerValue.timestamp,
    });
  }

  Future<void> cancelLobby(String sessionId) async {
    final uid = _requireUid();
    await _root.child(sessionId).runTransaction((value) {
      final data = _asStringMap(value);
      if (data == null) return Transaction.abort();
      if (!_canManage(data, uid)) return Transaction.abort();
      data['status'] = SharedSessionTimerStatus.canceled.firestoreValue;
      data['lastActionByUid'] = uid;
      data['updatedAtMs'] = ServerValue.timestamp;
      data['revision'] = _readInt(data['revision']) + 1;
      return Transaction.success(data);
    });
  }

  Future<void> startTimer({
    required String sessionId,
    required bool startAnyway,
  }) async {
    final uid = _requireUid();
    await _root.child(sessionId).runTransaction((value) {
      final data = _asStringMap(value);
      if (data == null) return Transaction.abort();
      if (!_canManage(data, uid)) return Transaction.abort();
      final now = _serverNowMs();
      final members = _readMembers(data['members']);
      final activeMembers = members.entries
          .where((entry) => !_isHistoricalStatus(entry.value['status']))
          .toList(growable: false);
      final readyOnline = activeMembers
          .where(
            (entry) =>
                entry.value['ready'] == true && entry.value['online'] == true,
          )
          .map((entry) => entry.key)
          .toSet();
      if (!startAnyway &&
          activeMembers.any((entry) => !readyOnline.contains(entry.key))) {
        return Transaction.abort();
      }
      final startedWith = startAnyway
          ? <String>{uid, ...readyOnline}
          : readyOnline;
      if (startedWith.isEmpty) startedWith.add(uid);
      final totalMs = _readInt(data['totalMs']);
      final baseRemainingMs = _readInt(
        data['baseRemainingMs'],
        fallback: totalMs,
      );
      final updatedMembers = <String, dynamic>{};
      for (final entry in members.entries) {
        final member = Map<String, dynamic>.from(entry.value);
        if (startedWith.contains(entry.key)) {
          member['status'] =
              SharedSessionParticipantStatus.focusing.firestoreValue;
          member['inSession'] = true;
          member['ready'] = true;
          member['activeStartedAtMs'] = now;
          member['lastSeenMs'] = now;
        } else {
          member['inSession'] = false;
          member['ready'] = false;
        }
        updatedMembers[entry.key] = member;
      }
      data['status'] = SharedSessionTimerStatus.running.firestoreValue;
      data['baseRemainingMs'] = baseRemainingMs;
      data['runningStartedAtMs'] = now;
      data['pausedAtMs'] = null;
      data['startedWithUids'] = startedWith.toList(growable: false)..sort();
      data['lastActionByUid'] = uid;
      data['updatedAtMs'] = ServerValue.timestamp;
      data['revision'] = _readInt(data['revision']) + 1;
      data['members'] = updatedMembers;
      return Transaction.success(data);
    });
  }

  Future<void> joinTimer({
    required String sessionId,
    required String taskId,
  }) async {
    final uid = _requireUid();
    await _connectPresence(sessionId, taskId: taskId, status: 'focusing');
    await _root.child(sessionId).runTransaction((value) {
      final data = _asStringMap(value);
      if (data == null) return Transaction.abort();
      final now = _serverNowMs();
      final status = (data['status'] as String?)?.trim() ?? '';
      final members = _readMembers(data['members']);
      final member = Map<String, dynamic>.from(
        members[uid] ?? const <String, dynamic>{},
      );
      member.addAll(_currentMemberPayload(taskId: taskId, online: true));
      if (status == SharedSessionTimerStatus.running.firestoreValue) {
        member['status'] =
            SharedSessionParticipantStatus.focusing.firestoreValue;
        member['inSession'] = true;
        member['activeStartedAtMs'] = now;
      } else if (status == SharedSessionTimerStatus.paused.firestoreValue) {
        member['status'] = 'paused';
        member['inSession'] = true;
        member['activeStartedAtMs'] = null;
      }
      members[uid] = member;
      data['members'] = members;
      data['updatedAtMs'] = ServerValue.timestamp;
      return Transaction.success(data);
    });
  }

  Future<void> leaveTimer(String sessionId) async {
    final uid = _requireUid();
    await _root.child(sessionId).runTransaction((value) {
      final data = _asStringMap(value);
      if (data == null) return Transaction.abort();
      final now = _serverNowMs();
      final members = _readMembers(data['members']);
      final member = Map<String, dynamic>.from(
        members[uid] ?? const <String, dynamic>{},
      );
      member['accumulatedActiveMs'] = _accumulatedMs(member, now);
      member['activeStartedAtMs'] = null;
      member['inSession'] = false;
      member['ready'] = false;
      member['status'] = SharedSessionParticipantStatus.joined.firestoreValue;
      member['lastSeenMs'] = ServerValue.timestamp;
      member['updatedAtMs'] = ServerValue.timestamp;
      members[uid] = member;
      data['members'] = members;
      final status = SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      );
      if ((status == SharedSessionTimerStatus.running ||
              status == SharedSessionTimerStatus.paused) &&
          !_hasActiveTimerParticipant(members)) {
        _stopBecauseAllParticipantsLeft(data, uid, now);
      }
      data['updatedAtMs'] = ServerValue.timestamp;
      return Transaction.success(data);
    });
  }

  Future<void> pauseTimer(String sessionId) async {
    await _transitionTimer(sessionId, SharedSessionTimerStatus.paused);
  }

  Future<void> resumeTimer(String sessionId) async {
    await _transitionTimer(sessionId, SharedSessionTimerStatus.running);
  }

  Future<void> stopTimer({
    required String sessionId,
    required bool complete,
  }) async {
    await _transitionTimer(
      sessionId,
      complete
          ? SharedSessionTimerStatus.completed
          : SharedSessionTimerStatus.stopped,
      stopMode: complete ? 'completed' : 'stopped_open',
    );
  }

  Future<void> completeNaturally(String sessionId) async {
    await _transitionTimer(
      sessionId,
      SharedSessionTimerStatus.completed,
      stopMode: 'completed_naturally',
    );
  }

  Future<void> _transitionTimer(
    String sessionId,
    SharedSessionTimerStatus nextStatus, {
    String? stopMode,
  }) async {
    final uid = _requireUid();
    await _root.child(sessionId).runTransaction((value) {
      final data = _asStringMap(value);
      if (data == null) return Transaction.abort();
      final currentStatus = SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      );
      if (currentStatus == SharedSessionTimerStatus.completed ||
          currentStatus == SharedSessionTimerStatus.stopped ||
          currentStatus == SharedSessionTimerStatus.canceled) {
        return Transaction.abort();
      }
      final now = _serverNowMs();
      final totalMs = _readInt(data['totalMs']);
      final currentRemainingMs = _remainingMs(data, now);
      final members = _readMembers(data['members']);
      final updatedMembers = <String, dynamic>{};
      for (final entry in members.entries) {
        final member = Map<String, dynamic>.from(entry.value);
        if (_isHistoricalStatus(member['status'])) {
          updatedMembers[entry.key] = member;
          continue;
        }
        if (currentStatus == SharedSessionTimerStatus.running) {
          member['accumulatedActiveMs'] = _accumulatedMs(member, now);
        }
        if (nextStatus == SharedSessionTimerStatus.running) {
          if (member['inSession'] == true) {
            member['status'] =
                SharedSessionParticipantStatus.focusing.firestoreValue;
            member['activeStartedAtMs'] = now;
          }
        } else if (nextStatus == SharedSessionTimerStatus.paused) {
          if (member['inSession'] == true) {
            member['status'] = 'paused';
          }
          member['activeStartedAtMs'] = null;
        } else if (nextStatus == SharedSessionTimerStatus.completed ||
            nextStatus == SharedSessionTimerStatus.stopped) {
          member['status'] = nextStatus == SharedSessionTimerStatus.completed
              ? SharedSessionParticipantStatus.finished.firestoreValue
              : 'stopped';
          member['activeStartedAtMs'] = null;
          member['inSession'] = false;
        }
        updatedMembers[entry.key] = member;
      }
      data['status'] = nextStatus.firestoreValue;
      data['baseRemainingMs'] = currentRemainingMs.clamp(0, totalMs);
      data['runningStartedAtMs'] =
          nextStatus == SharedSessionTimerStatus.running ? now : null;
      data['pausedAtMs'] = nextStatus == SharedSessionTimerStatus.paused
          ? now
          : null;
      data['stopMode'] = stopMode;
      data['lastActionByUid'] = uid;
      data['updatedAtMs'] = ServerValue.timestamp;
      data['revision'] = _readInt(data['revision']) + 1;
      data['members'] = updatedMembers;
      return Transaction.success(data);
    });
  }

  SharedSessionTimerSnapshot _sessionFromLiveMap(
    String sessionId,
    Map<String, dynamic> data,
  ) {
    final status = SharedSessionTimerStatusX.fromFirestore(
      data['status'] as String?,
    );
    final totalMs = _readInt(data['totalMs'], fallback: 30 * 60 * 1000);
    final baseRemainingMs = _readInt(
      data['baseRemainingMs'],
      fallback: totalMs,
    );
    final members = _readMembers(data['members']);
    final readyUids = <String>[];
    final startedWithUids = _readStringList(data['startedWithUids']);
    final lobbyMembers = <SharedSessionLobbyMember>[];
    for (final entry in members.entries) {
      final uid = entry.key;
      final member = entry.value;
      final ready = member['ready'] == true;
      if (ready) readyUids.add(uid);
      lobbyMembers.add(
        SharedSessionLobbyMember(
          uid: uid,
          name: _memberName(member),
          taskId: (member['taskId'] as String?)?.trim() ?? '',
          email: (member['email'] as String?)?.trim(),
          skinPackageId: (member['skinPackageId'] as String?)?.trim(),
          avatarState: _readAvatarState(member['avatarState']),
          status: SharedSessionParticipantStatusX.fromFirestore(
            member['status'] as String?,
          ),
          ready: ready && member['online'] == true,
          online: member['online'] == true,
          inStartedGroup:
              startedWithUids.isEmpty || startedWithUids.contains(uid),
          accumulatedActiveSeconds:
              (_readInt(member['accumulatedActiveMs']) / 1000).floor(),
          activeStartedAt: _readEpochMs(member['activeStartedAtMs']),
          lastSeenAt: _readEpochMs(member['lastSeenMs']),
        ),
      );
    }
    lobbyMembers.sort((a, b) {
      if (a.ready != b.ready) return a.ready ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return SharedSessionTimerSnapshot(
      sessionId: sessionId,
      ownerUid: (data['ownerUid'] as String?)?.trim() ?? '',
      ownerTaskId: (data['ownerTaskId'] as String?)?.trim() ?? '',
      title: (data['title'] as String?)?.trim().isNotEmpty == true
          ? (data['title'] as String).trim()
          : 'Shared session',
      totalSeconds: (totalMs / 1000).ceil().clamp(1, 24 * 60 * 60),
      canInviteeEdit: data['canInviteeEdit'] == true,
      status: status,
      readyUids: readyUids,
      startedWithUids: startedWithUids,
      members: lobbyMembers,
      remainingSecondsSnapshot: (baseRemainingMs / 1000).ceil(),
      startedAt: _readEpochMs(data['runningStartedAtMs']),
      pausedAt: _readEpochMs(data['pausedAtMs']),
      stopMode: (data['stopMode'] as String?)?.trim(),
      lastActionByUid: (data['lastActionByUid'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> _currentMemberPayload({
    String? taskId,
    String? status,
    bool? ready,
    bool? online,
  }) {
    return {
      'uid': _uid,
      'taskId': ?taskId,
      ..._optionalStringField('email', _email),
      ..._optionalStringField('displayName', _displayName),
      'skinPackageId': AppSettingsStore.instance.settings.selectedSkinPackageId,
      'avatarState': _currentAvatarState.name,
      'status': ?status,
      'ready': ?ready,
      'online': ?online,
      'lastSeenMs': ServerValue.timestamp,
      'updatedAtMs': ServerValue.timestamp,
    };
  }

  int _remainingMs(Map<String, dynamic> data, int nowMs) {
    final totalMs = _readInt(data['totalMs'], fallback: 30 * 60 * 1000);
    final base = _readInt(data['baseRemainingMs'], fallback: totalMs);
    final status = SharedSessionTimerStatusX.fromFirestore(
      data['status'] as String?,
    );
    if (status != SharedSessionTimerStatus.running) {
      return base.clamp(0, totalMs);
    }
    final startedAt = _readInt(data['runningStartedAtMs']);
    if (startedAt <= 0) return base.clamp(0, totalMs);
    return (base - (nowMs - startedAt)).clamp(0, totalMs);
  }

  int _accumulatedMs(Map<String, dynamic> member, int nowMs) {
    final previous = _readInt(member['accumulatedActiveMs']);
    final startedAt = _readInt(member['activeStartedAtMs']);
    if (startedAt <= 0) return previous;
    return (previous + (nowMs - startedAt).clamp(0, 24 * 60 * 60 * 1000)).clamp(
      0,
      24 * 60 * 60 * 1000,
    );
  }

  bool _hasActiveTimerParticipant(Map<String, Map<String, dynamic>> members) {
    return members.values.any((member) {
      if (_isHistoricalStatus(member['status'])) return false;
      return member['inSession'] == true;
    });
  }

  void _stopBecauseAllParticipantsLeft(
    Map<String, dynamic> data,
    String lastActionByUid,
    int nowMs,
  ) {
    final totalMs = _readInt(data['totalMs'], fallback: 30 * 60 * 1000);
    final remainingMs = _remainingMs(data, nowMs).clamp(0, totalMs);
    data['status'] = SharedSessionTimerStatus.stopped.firestoreValue;
    data['baseRemainingMs'] = remainingMs;
    data['runningStartedAtMs'] = null;
    data['pausedAtMs'] = null;
    data['stopMode'] = 'all_left';
    data['lastActionByUid'] = lastActionByUid;
    data['revision'] = _readInt(data['revision']) + 1;
  }

  void _startServerOffsetListener() {
    if (_serverOffsetSubscription != null) return;
    _serverOffsetSubscription = _database
        .ref('.info/serverTimeOffset')
        .onValue
        .listen((event) {
          final value = event.snapshot.value;
          if (value is num) {
            _serverOffsetMs = value.toInt();
          }
        });
  }

  int _serverNowMs() => DateTime.now().millisecondsSinceEpoch + _serverOffsetMs;

  String _requireUid() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('User is not authenticated.');
    }
    return uid;
  }

  bool _canManage(Map<String, dynamic> data, String uid) {
    if ((data['ownerUid'] as String?)?.trim() == uid) return true;
    if (data['canInviteeEdit'] != true) return false;
    final members = _readMembers(data['members']);
    final member = members[uid];
    if (member == null) return false;
    return !_isHistoricalStatus(member['status']);
  }

  bool _isHistoricalStatus(dynamic value) {
    final status = value is String ? value.trim() : '';
    return status == 'declined' ||
        status == 'rejected' ||
        status == 'canceled' ||
        status == 'removed' ||
        status == 'deleted';
  }

  Map<String, dynamic>? _asStringMap(Object? value) {
    if (value is! Map) return null;
    return Map<String, dynamic>.from(value);
  }

  Map<String, Map<String, dynamic>> _readMembers(dynamic value) {
    if (value is! Map) return const <String, Map<String, dynamic>>{};
    final members = <String, Map<String, dynamic>>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      if (uid.isEmpty || entry.value is! Map) continue;
      members[uid] = Map<String, dynamic>.from(entry.value as Map);
    }
    return members;
  }

  List<String> _readStringList(dynamic value) {
    return (value as List<dynamic>?)
            ?.whereType<String>()
            .map((uid) => uid.trim())
            .where((uid) => uid.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
  }

  int _readInt(dynamic value, {int fallback = 0}) {
    if (value is num) return value.toInt();
    return fallback;
  }

  Map<String, dynamic> _optionalStringField(String key, String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return const <String, dynamic>{};
    return <String, dynamic>{key: text};
  }

  DateTime? _readEpochMs(dynamic value) {
    final ms = _readInt(value);
    if (ms <= 0) return null;
    final localEquivalentMs =
        DateTime.now().millisecondsSinceEpoch - (_serverNowMs() - ms);
    return DateTime.fromMillisecondsSinceEpoch(localEquivalentMs);
  }

  String _memberName(Map<String, dynamic> member) {
    final displayName = (member['displayName'] as String?)?.trim();
    if (displayName != null && displayName.isNotEmpty) return displayName;
    final email = (member['email'] as String?)?.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'FocusBloom user';
  }

  AvatarVisualState? _readAvatarState(dynamic value) {
    final text = value is String ? value.trim() : '';
    if (text.isEmpty) return null;
    for (final state in AvatarVisualState.values) {
      if (state.name == text) return state;
    }
    return null;
  }

  AvatarVisualState get _currentAvatarState {
    final mood = AvatarStateStore.instance.mood;
    if (mood == AvatarMood.idle &&
        AppLifeStore.instance.life <
            LifeMomentumCalculator.sadAvatarLifeThreshold) {
      return AvatarVisualState.sad;
    }
    return switch (mood) {
      AvatarMood.focused => AvatarVisualState.focused,
      AvatarMood.happy => AvatarVisualState.celebrating,
      AvatarMood.sad => AvatarVisualState.sad,
      AvatarMood.idle => AvatarVisualState.idle,
    };
  }
}
