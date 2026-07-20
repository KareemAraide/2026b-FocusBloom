import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/rewards/life_momentum_calculator.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
import 'shared_live_session_service.dart';
import '../models/shared_session_invite.dart';
import '../models/shared_session_timer.dart';

class SharedSessionTimerException implements Exception {
  const SharedSessionTimerException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SharedSessionTimerService {
  SharedSessionTimerService._();

  static final SharedSessionTimerService instance =
      SharedSessionTimerService._();

  static const Object _keepActiveStartedAt = Object();

  CollectionReference<Map<String, dynamic>> get _sharedSessions =>
      FirebaseFirestore.instance.collection('sharedSessions');

  CollectionReference<Map<String, dynamic>> get _sharedSessionInvites =>
      FirebaseFirestore.instance.collection('sharedSessionInvites');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  String? get _email => FirebaseAuth.instance.currentUser?.email?.trim();

  String? get _displayName =>
      FirebaseAuth.instance.currentUser?.displayName?.trim();

  Stream<SharedSessionTimerSnapshot?> watchSession(String sessionId) {
    final normalized = sessionId.trim();
    if (normalized.isEmpty) {
      return Stream<SharedSessionTimerSnapshot?>.value(null);
    }
    return SharedLiveSessionService.instance.watchSession(normalized);
  }

  Stream<List<SharedSessionTimerSnapshot>> watchOpenLobbyNotifications() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<SharedSessionTimerSnapshot>>.value(
        const <SharedSessionTimerSnapshot>[],
      );
    }
    return Stream<List<SharedSessionTimerSnapshot>>.multi((listener) {
      var isClosed = false;
      var watchedSessionIds = const <String>{};
      var memberSessionIds = const <String>{};
      var inviteSessionIds = const <String>{};
      final liveSessions = <String, SharedSessionTimerSnapshot>{};
      final loadedLiveSessionIds = <String>{};
      final liveSubscriptions =
          <String, StreamSubscription<SharedSessionTimerSnapshot?>>{};

      void emit() {
        if (isClosed) return;
        if (!loadedLiveSessionIds.containsAll(watchedSessionIds)) return;
        final sessions =
            liveSessions.values
                .where(
                  (session) =>
                      _isVisibleSharedSessionNotification(session, uid),
                )
                .toList(growable: false)
              ..sort((a, b) => a.title.compareTo(b.title));
        listener.add(sessions);
      }

      Future<void> replaceLiveSubscriptions(Set<String> sessionIds) async {
        if (_sameStringSet(watchedSessionIds, sessionIds)) return;
        watchedSessionIds = sessionIds;
        for (final entry in liveSubscriptions.entries.toList(growable: false)) {
          if (sessionIds.contains(entry.key)) continue;
          await entry.value.cancel();
          liveSubscriptions.remove(entry.key);
          loadedLiveSessionIds.remove(entry.key);
          liveSessions.remove(entry.key);
        }

        for (final sessionId in sessionIds) {
          if (liveSubscriptions.containsKey(sessionId)) continue;
          liveSubscriptions[sessionId] = SharedLiveSessionService.instance
              .watchSession(sessionId)
              .listen((session) {
                loadedLiveSessionIds.add(sessionId);
                if (session == null) {
                  liveSessions.remove(sessionId);
                } else {
                  liveSessions[sessionId] = session;
                }
                emit();
              }, onError: listener.addError);
        }

        emit();
      }

      void updateWatchedSessions() {
        final sessionIds = <String>{...memberSessionIds, ...inviteSessionIds};
        unawaited(replaceLiveSubscriptions(sessionIds));
      }

      final firestoreSubscription = _sharedSessions
          .where('memberIds', arrayContains: uid)
          .snapshots()
          .listen((snapshot) {
            final sessionIds = <String>{};
            for (final doc in snapshot.docs) {
              final session = SharedSessionTimerSnapshot.fromDoc(doc);
              if (session.status != SharedSessionTimerStatus.lobby &&
                  session.status != SharedSessionTimerStatus.running &&
                  session.status != SharedSessionTimerStatus.paused) {
                continue;
              }
              final member = session.memberFor(uid);
              if (member == null && session.ownerUid != uid) continue;
              if (member?.status == SharedSessionParticipantStatus.declined ||
                  member?.status == SharedSessionParticipantStatus.left) {
                continue;
              }
              sessionIds.add(doc.id);
            }
            memberSessionIds = sessionIds;
            updateWatchedSessions();
          }, onError: listener.addError);

      final inviteSubscription = _sharedSessionInvites
          .where('participantIds', arrayContains: uid)
          .snapshots()
          .listen((snapshot) {
            inviteSessionIds = snapshot.docs
                .map((doc) => doc.data())
                .where(
                  (data) =>
                      (data['status'] as String?)?.trim() ==
                      SharedSessionInviteStatus.accepted.firestoreValue,
                )
                .map(
                  (data) => (data['sharedSessionId'] as String?)?.trim() ?? '',
                )
                .where((id) => id.isNotEmpty)
                .toSet();
            updateWatchedSessions();
          }, onError: listener.addError);

      listener.onCancel = () async {
        isClosed = true;
        await firestoreSubscription.cancel();
        await inviteSubscription.cancel();
        for (final subscription in liveSubscriptions.values) {
          await subscription.cancel();
        }
      };
    });
  }

  Stream<List<SharedSessionTimerSnapshot>> watchOpenSessionsForCurrentUser() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<SharedSessionTimerSnapshot>>.value(
        const <SharedSessionTimerSnapshot>[],
      );
    }
    return Stream<List<SharedSessionTimerSnapshot>>.multi((listener) {
      var memberSessions = const <SharedSessionTimerSnapshot>[];
      var inviteSessions = const <SharedSessionTimerSnapshot>[];
      var hasMemberValue = false;
      var hasInviteValue = false;
      var isClosed = false;

      void emitIfReady() {
        if (isClosed || !hasMemberValue || !hasInviteValue) return;
        listener.add(_mergeOpenSessions(memberSessions, inviteSessions));
      }

      final memberSubscription = _watchOpenSessionsByMemberIds(uid).listen((
        sessions,
      ) {
        memberSessions = sessions;
        hasMemberValue = true;
        emitIfReady();
      }, onError: listener.addError);
      final inviteSubscription = _watchOpenSessionsByAcceptedInvites(uid)
          .listen((sessions) {
            inviteSessions = sessions;
            hasInviteValue = true;
            emitIfReady();
          }, onError: listener.addError);

      listener.onCancel = () async {
        isClosed = true;
        await memberSubscription.cancel();
        await inviteSubscription.cancel();
      };
    });
  }

  Stream<List<SharedSessionTimerSnapshot>> _watchOpenSessionsByMemberIds(
    String uid,
  ) {
    return _sharedSessions
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
          final sessions = <SharedSessionTimerSnapshot>[];
          for (final doc in snapshot.docs) {
            final session = SharedSessionTimerSnapshot.fromDoc(doc);
            final member = session.memberFor(uid);
            if (member == null && session.ownerUid != uid) continue;
            if (member?.status == SharedSessionParticipantStatus.declined ||
                member?.status == SharedSessionParticipantStatus.left) {
              continue;
            }
            if (session.status == SharedSessionTimerStatus.lobby ||
                session.status == SharedSessionTimerStatus.running ||
                session.status == SharedSessionTimerStatus.paused) {
              sessions.add(session);
            }
          }
          sessions.sort((a, b) => a.title.compareTo(b.title));
          return sessions;
        });
  }

  Stream<List<SharedSessionTimerSnapshot>> _watchOpenSessionsByAcceptedInvites(
    String uid,
  ) {
    return Stream<List<SharedSessionTimerSnapshot>>.multi((listener) {
      StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
      inviteSubscription;
      final sessionSubscriptions =
          <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
      final sessionsById = <String, SharedSessionTimerSnapshot>{};
      var watchedSessionIds = const <String>{};
      var isClosed = false;

      void emit() {
        if (isClosed) return;
        final sessions = sessionsById.values.toList(growable: false)
          ..sort((a, b) => a.title.compareTo(b.title));
        listener.add(sessions);
      }

      Future<void> replaceSessionSubscriptions(Set<String> sessionIds) async {
        if (_sameStringSet(watchedSessionIds, sessionIds)) return;
        watchedSessionIds = sessionIds;
        for (final subscription in sessionSubscriptions) {
          await subscription.cancel();
        }
        sessionSubscriptions.clear();
        sessionsById.clear();

        if (sessionIds.isEmpty) {
          emit();
          return;
        }

        final sessionIdList = sessionIds.toList(growable: false)..sort();
        for (var index = 0; index < sessionIdList.length; index += 10) {
          final chunk = sessionIdList
              .skip(index)
              .take(10)
              .toList(growable: false);
          final subscription = _sharedSessions
              .where(FieldPath.documentId, whereIn: chunk)
              .snapshots()
              .listen((snapshot) {
                for (final sessionId in chunk) {
                  sessionsById.remove(sessionId);
                }
                for (final doc in snapshot.docs) {
                  final session = SharedSessionTimerSnapshot.fromDoc(doc);
                  if (!_isOpenForNotifications(session, uid)) continue;
                  sessionsById[session.sessionId] = session;
                }
                emit();
              }, onError: listener.addError);
          sessionSubscriptions.add(subscription);
        }
      }

      inviteSubscription = _sharedSessionInvites
          .where('participantIds', arrayContains: uid)
          .snapshots()
          .listen((snapshot) {
            final sessionIds = snapshot.docs
                .map((doc) => doc.data())
                .where(
                  (data) =>
                      (data['status'] as String?)?.trim() ==
                      SharedSessionInviteStatus.accepted.firestoreValue,
                )
                .map(
                  (data) => (data['sharedSessionId'] as String?)?.trim() ?? '',
                )
                .where((id) => id.isNotEmpty)
                .toSet();
            unawaited(replaceSessionSubscriptions(sessionIds));
          }, onError: listener.addError);

      listener.onCancel = () async {
        isClosed = true;
        await inviteSubscription?.cancel();
        for (final subscription in sessionSubscriptions) {
          await subscription.cancel();
        }
      };
    });
  }

  List<SharedSessionTimerSnapshot> _mergeOpenSessions(
    List<SharedSessionTimerSnapshot> first,
    List<SharedSessionTimerSnapshot> second,
  ) {
    final byId = <String, SharedSessionTimerSnapshot>{};
    for (final session in first) {
      byId[session.sessionId] = session;
    }
    for (final session in second) {
      byId[session.sessionId] = session;
    }
    final sessions = byId.values.toList(growable: false)
      ..sort((a, b) => a.title.compareTo(b.title));
    return sessions;
  }

  bool _sameStringSet(Set<String> first, Set<String> second) {
    if (first.length != second.length) return false;
    for (final value in first) {
      if (!second.contains(value)) return false;
    }
    return true;
  }

  bool _isOpenForNotifications(SharedSessionTimerSnapshot session, String uid) {
    final member = session.memberFor(uid);
    if (member == null && session.ownerUid != uid) return false;
    if (member?.status == SharedSessionParticipantStatus.declined ||
        member?.status == SharedSessionParticipantStatus.left) {
      return false;
    }
    return session.status == SharedSessionTimerStatus.lobby ||
        session.status == SharedSessionTimerStatus.running ||
        session.status == SharedSessionTimerStatus.paused;
  }

  bool _isVisibleSharedSessionNotification(
    SharedSessionTimerSnapshot session,
    String uid,
  ) {
    final currentMember = session.memberFor(uid);
    if (currentMember == null && session.ownerUid != uid) {
      return false;
    }
    if (currentMember?.status == SharedSessionParticipantStatus.declined ||
        currentMember?.status == SharedSessionParticipantStatus.left) {
      return false;
    }

    if (session.status == SharedSessionTimerStatus.running ||
        session.status == SharedSessionTimerStatus.paused) {
      return session.members.any((member) {
        return member.status == SharedSessionParticipantStatus.focusing;
      });
    }

    if (session.status != SharedSessionTimerStatus.lobby) return false;
    if (currentMember != null &&
        currentMember.online &&
        !currentMember.isOffline) {
      return false;
    }
    return session.members.any((member) {
      if (member.uid == uid) return false;
      if (!member.online || member.isOffline) return false;
      return member.status != SharedSessionParticipantStatus.declined &&
          member.status != SharedSessionParticipantStatus.left &&
          member.status != SharedSessionParticipantStatus.finished;
    });
  }

  Future<String?> findSessionIdForTask(FocusTask task) async {
    final uid = _requireUid();
    final directId = task.sharedSessionId?.trim();
    if (directId != null && directId.isNotEmpty) {
      final snapshot = await _sharedSessions.doc(directId).get();
      if (snapshot.exists) return directId;
    }

    final ownerUid = task.sharedSessionOwnerUid?.trim();
    final originalTaskId = task.sharedSessionOriginalTaskId?.trim();
    if (ownerUid != null &&
        ownerUid.isNotEmpty &&
        originalTaskId != null &&
        originalTaskId.isNotEmpty) {
      final deterministicId = '${ownerUid}_$originalTaskId';
      final snapshot = await _sharedSessions.doc(deterministicId).get();
      if (snapshot.exists) return deterministicId;
    }

    final query = await _sharedSessions
        .where('memberIds', arrayContains: uid)
        .get();
    for (final doc in query.docs) {
      final data = doc.data();
      final ownerTaskId = (data['ownerTaskId'] as String?)?.trim() ?? '';
      final owner = (data['ownerUid'] as String?)?.trim() ?? '';
      final members = _readSessionMembers(data['members']);
      final memberTaskId = (members[uid]?['taskId'] as String?)?.trim() ?? '';
      if ((owner == uid && ownerTaskId == task.id) || memberTaskId == task.id) {
        return doc.id;
      }
    }
    return null;
  }

  Future<SharedSessionTimerSnapshot?> getSessionForTask(FocusTask task) async {
    final sessionId = await findSessionIdForTask(task);
    if (sessionId == null || sessionId.isEmpty) return null;
    await SharedLiveSessionService.instance.stopIfNoActiveParticipants(
      sessionId,
    );
    final liveSession = await SharedLiveSessionService.instance.getSession(
      sessionId,
    );
    if (liveSession != null) return liveSession;
    final snapshot = await _sharedSessions.doc(sessionId).get();
    if (!snapshot.exists) return null;
    return SharedSessionTimerSnapshot.fromDoc(snapshot);
  }

  Future<String> openLobbyForTask(FocusTask task) async {
    final uid = _requireUid();
    final sessionId = await findSessionIdForTask(task);
    if (sessionId == null || sessionId.isEmpty) {
      throw const SharedSessionTimerException(
        'Could not find the shared session for this task.',
      );
    }
    final sessionRef = _sharedSessions.doc(sessionId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(sessionRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const SharedSessionTimerException(
          'This shared session no longer exists.',
        );
      }
      _assertMember(data, uid);
      final members = _readSessionMembers(data['members']);
      final activeMemberIds =
          members.entries
              .where((entry) => !_isHistoricalStatus(entry.value['status']))
              .map((entry) => entry.key)
              .where((memberUid) => memberUid.isNotEmpty)
              .toSet()
            ..add(uid);
      final status = SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      );
      if (status == SharedSessionTimerStatus.running ||
          status == SharedSessionTimerStatus.paused) {
        final now = Timestamp.now();
        final members = _readSessionMembers(data['members']);
        final member = members[uid] ?? const <String, dynamic>{};
        final startedWith = _readStringList(
          data['lobby'] is Map
              ? (data['lobby'] as Map)['startedWithUids']
              : null,
        ).toSet()..add(uid);
        transaction.set(sessionRef, {
          'lobby': {
            'startedWithUids': startedWith.toList(growable: false)..sort(),
          },
          'activeMemberIds': status == SharedSessionTimerStatus.running
              ? FieldValue.arrayUnion(<String>[uid])
              : FieldValue.arrayRemove(<String>[uid]),
          'activeParticipantUids': status == SharedSessionTimerStatus.running
              ? FieldValue.arrayUnion(<String>[uid])
              : FieldValue.arrayRemove(<String>[uid]),
          ..._memberPatch(
            uid,
            status: status == SharedSessionTimerStatus.running
                ? 'in_timer'
                : 'paused',
            activeStartedAt: status == SharedSessionTimerStatus.running
                ? _readTimestamp(member['activeStartedAt']) == null
                      ? now
                      : Timestamp.fromDate(
                          _readTimestamp(member['activeStartedAt'])!,
                        )
                : null,
          ),
        }, SetOptions(merge: true));
        return;
      }
      transaction.set(sessionRef, {
        'status': SharedSessionTimerStatus.lobby.firestoreValue,
        'lobby': {
          'createdByUid': uid,
          'readyUids': FieldValue.arrayRemove(<String>[uid]),
          'startedWithUids': <String>[],
          'startAnyway': false,
          'openedAt': FieldValue.serverTimestamp(),
        },
        'timer': {
          'totalSeconds': task.workTimeSeconds,
          'remainingSecondsSnapshot': task.workTimeSeconds,
          'startedAt': null,
          'pausedAt': null,
          'stopMode': null,
          'lastActionByUid': uid,
        },
        ..._memberPatch(uid, status: 'pending_ready'),
        'memberIds': activeMemberIds.toList(growable: false)..sort(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
    final sessionSnapshot = await sessionRef.get();
    final sessionData = sessionSnapshot.data();
    if (sessionData != null) {
      await SharedLiveSessionService.instance.openLobby(
        sessionId: sessionId,
        task: task,
        members: _readSessionMembers(sessionData['members']),
        ownerUid: (sessionData['ownerUid'] as String?)?.trim() ?? uid,
        canInviteeEdit: sessionData['canInviteeEdit'] == true,
      );
    }
    return sessionId;
  }

  Future<void> setReady({
    required String sessionId,
    required bool ready,
  }) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.setReady(
      sessionId: sessionId,
      ready: ready,
    );
    await _sharedSessions.doc(sessionId).set({
      'lobby': {
        'readyUids': ready
            ? FieldValue.arrayUnion(<String>[uid])
            : FieldValue.arrayRemove(<String>[uid]),
      },
      ..._memberPatch(uid, status: ready ? 'ready' : 'pending_ready'),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> leaveLobby(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.leaveLobby(sessionId);
    await _sharedSessions.doc(sessionId).set({
      'lobby': {
        'readyUids': FieldValue.arrayRemove(<String>[uid]),
      },
      ..._memberPatch(uid, status: 'joined'),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> touchPresence(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.touchPresence(sessionId);
    await _sharedSessions.doc(sessionId).set({
      'members': {
        uid: {
          'uid': uid,
          if (_email != null && _email!.isNotEmpty) 'email': _email,
          if (_displayName != null && _displayName!.isNotEmpty)
            'displayName': _displayName,
          'skinPackageId': AppSettingsStore
              .instance
              .settings
              .selectedSkinPackageId
              .trim(),
          'avatarState': _currentAvatarState.name,
          'lastSeenAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> cancelLobby(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.cancelLobby(sessionId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final ref = _sharedSessions.doc(sessionId);
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;
      if (!_canManageLobby(data, uid)) {
        throw const SharedSessionTimerException(
          'You do not have permission to cancel this lobby.',
        );
      }
      transaction.set(ref, {
        'status': SharedSessionTimerStatus.canceled.firestoreValue,
        'timer': {'lastActionByUid': uid},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<void> startTimer({
    required String sessionId,
    required bool startAnyway,
  }) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.startTimer(
      sessionId: sessionId,
      startAnyway: startAnyway,
    );
    await _setFirestoreSessionStatus(
      sessionId,
      status: SharedSessionTimerStatus.running,
      lastActionByUid: uid,
    );
  }

  Future<void> markJoinedTimer(String sessionId) async {
    final uid = _requireUid();
    var taskId = '';
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final ref = _sharedSessions.doc(sessionId);
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;
      _assertMember(data, uid);
      final status = SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      );
      final running = status == SharedSessionTimerStatus.running;
      final members = _readSessionMembers(data['members']);
      final member = members[uid] ?? const <String, dynamic>{};
      taskId = (member['taskId'] as String?)?.trim() ?? '';
      final startedWith = _readStringList(
        data['lobby'] is Map ? (data['lobby'] as Map)['startedWithUids'] : null,
      ).toSet()..add(uid);
      transaction.set(ref, {
        'lobby': {
          'startedWithUids': startedWith.toList(growable: false)..sort(),
        },
        'activeMemberIds': running
            ? FieldValue.arrayUnion(<String>[uid])
            : FieldValue.arrayRemove(<String>[uid]),
        'activeParticipantUids': running
            ? FieldValue.arrayUnion(<String>[uid])
            : FieldValue.arrayRemove(<String>[uid]),
        ..._memberPatch(
          uid,
          status: running ? 'in_timer' : 'paused',
          activeStartedAt:
              running && _readTimestamp(member['activeStartedAt']) == null
              ? Timestamp.now()
              : null,
        ),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
    if (taskId.isNotEmpty) {
      await SharedLiveSessionService.instance.joinTimer(
        sessionId: sessionId,
        taskId: taskId,
      );
    }
  }

  Future<SharedSessionTimerSnapshot?> leaveTimer(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.leaveTimer(sessionId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final ref = _sharedSessions.doc(sessionId);
      final snapshot = await transaction.get(ref);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;
      _assertMember(data, uid);
      final now = Timestamp.now();
      final members = _readSessionMembers(data['members']);
      final member = members[uid] ?? const <String, dynamic>{};
      final accumulated = _accumulatedActiveSeconds(member, now);
      final status = SharedSessionTimerStatusX.fromFirestore(
        data['status'] as String?,
      );
      final activeMemberIds = _readStringList(data['activeMemberIds']).toSet()
        ..remove(uid);
      final update = <String, dynamic>{
        'activeMemberIds': FieldValue.arrayRemove(<String>[uid]),
        'activeParticipantUids': FieldValue.arrayRemove(<String>[uid]),
        ..._memberPatch(
          uid,
          status: 'joined',
          accumulatedActiveSeconds: accumulated,
          activeStartedAt: null,
        ),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (activeMemberIds.isEmpty &&
          (status == SharedSessionTimerStatus.running ||
              status == SharedSessionTimerStatus.paused)) {
        update.addAll({
          'status': SharedSessionTimerStatus.stopped.firestoreValue,
          'timer': {
            'remainingSecondsSnapshot': _remainingSeconds(data, now),
            'startedAt': null,
            'pausedAt': null,
            'stopMode': 'all_left',
            'lastActionByUid': uid,
          },
        });
      }
      transaction.set(ref, update, SetOptions(merge: true));
    });
    return SharedLiveSessionService.instance.getSession(sessionId);
  }

  Future<void> pauseTimer(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.pauseTimer(sessionId);
    await _setFirestoreSessionStatus(
      sessionId,
      status: SharedSessionTimerStatus.paused,
      lastActionByUid: uid,
    );
  }

  Future<void> resumeTimer(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.resumeTimer(sessionId);
    await _setFirestoreSessionStatus(
      sessionId,
      status: SharedSessionTimerStatus.running,
      lastActionByUid: uid,
    );
  }

  Future<void> stopTimer({
    required String sessionId,
    required bool complete,
  }) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.stopTimer(
      sessionId: sessionId,
      complete: complete,
    );
    await _setFirestoreSessionStatus(
      sessionId,
      status: complete
          ? SharedSessionTimerStatus.completed
          : SharedSessionTimerStatus.stopped,
      lastActionByUid: uid,
      stopMode: complete ? 'completed' : 'stopped_open',
    );
  }

  Future<void> completeNaturally(String sessionId) async {
    final uid = _requireUid();
    await SharedLiveSessionService.instance.completeNaturally(sessionId);
    await _setFirestoreSessionStatus(
      sessionId,
      status: SharedSessionTimerStatus.completed,
      lastActionByUid: uid,
      stopMode: 'completed_naturally',
    );
  }

  Future<void> _setFirestoreSessionStatus(
    String sessionId, {
    required SharedSessionTimerStatus status,
    required String lastActionByUid,
    String? stopMode,
  }) {
    return _sharedSessions.doc(sessionId).set({
      'status': status.firestoreValue,
      'timer': {'lastActionByUid': lastActionByUid, 'stopMode': ?stopMode},
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Map<String, dynamic> _memberPatch(
    String uid, {
    required String status,
    int? accumulatedActiveSeconds,
    Object? activeStartedAt = _keepActiveStartedAt,
  }) {
    return {
      'members': {
        uid: _memberData(
          uid,
          status: status,
          accumulatedActiveSeconds: accumulatedActiveSeconds,
          activeStartedAt: activeStartedAt,
        ),
      },
    };
  }

  Map<String, dynamic> _memberData(
    String uid, {
    required String status,
    int? accumulatedActiveSeconds,
    Object? activeStartedAt = _keepActiveStartedAt,
  }) {
    final data = <String, dynamic>{
      'uid': uid,
      if (uid == _uid && (_email?.isNotEmpty ?? false)) 'email': _email,
      if (uid == _uid && (_displayName?.isNotEmpty ?? false))
        'displayName': _displayName,
      if (uid == _uid)
        'skinPackageId': AppSettingsStore
            .instance
            .settings
            .selectedSkinPackageId
            .trim(),
      if (uid == _uid) 'avatarState': _currentAvatarState.name,
      'status': status,
      'lastSeenAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (accumulatedActiveSeconds != null) {
      data['accumulatedActiveSeconds'] = accumulatedActiveSeconds;
    }
    if (activeStartedAt != _keepActiveStartedAt) {
      data['activeStartedAt'] = activeStartedAt;
    }
    return data;
  }

  int _accumulatedActiveSeconds(Map<String, dynamic> member, Timestamp now) {
    final previous = member['accumulatedActiveSeconds'] is num
        ? (member['accumulatedActiveSeconds'] as num).toInt()
        : 0;
    final activeStartedAt = _readTimestamp(member['activeStartedAt']);
    if (activeStartedAt == null) return previous.clamp(0, 24 * 60 * 60);
    final delta = now.toDate().difference(activeStartedAt).inSeconds;
    return (previous + delta.clamp(0, 24 * 60 * 60)).clamp(0, 24 * 60 * 60);
  }

  int _remainingSeconds(Map<String, dynamic> data, Timestamp now) {
    final timer = data['timer'] is Map
        ? Map<String, dynamic>.from(data['timer'] as Map)
        : const <String, dynamic>{};
    final totalSeconds = timer['totalSeconds'] is num
        ? (timer['totalSeconds'] as num).toInt()
        : data['workTimeSeconds'] is num
        ? (data['workTimeSeconds'] as num).toInt()
        : 30 * 60;
    final snapshot = timer['remainingSecondsSnapshot'] is num
        ? (timer['remainingSecondsSnapshot'] as num).toInt()
        : totalSeconds;
    final status = SharedSessionTimerStatusX.fromFirestore(
      data['status'] as String?,
    );
    final startedAt = _readTimestamp(timer['startedAt']);
    if (status != SharedSessionTimerStatus.running || startedAt == null) {
      return snapshot.clamp(0, totalSeconds);
    }
    final elapsed = now.toDate().difference(startedAt).inSeconds;
    return (snapshot - elapsed).clamp(0, totalSeconds);
  }

  DateTime? _readTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return null;
  }

  AvatarVisualState get _currentAvatarState {
    final mood = AvatarStateStore.instance.mood;
    if (mood == AvatarMood.idle &&
        AppLifeStore.instance.life <
            LifeMomentumCalculator.sadAvatarLifeThreshold) {
      return AvatarVisualState.sad;
    }
    return switch (AvatarStateStore.instance.mood) {
      AvatarMood.focused => AvatarVisualState.focused,
      AvatarMood.happy => AvatarVisualState.celebrating,
      AvatarMood.sad => AvatarVisualState.sad,
      AvatarMood.idle => AvatarVisualState.idle,
    };
  }

  String _requireUid() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw const SharedSessionTimerException('User is not authenticated.');
    }
    return uid;
  }

  void _assertMember(Map<String, dynamic> data, String uid) {
    final memberIds = _readStringList(data['memberIds']);
    if (!memberIds.contains(uid)) {
      throw const SharedSessionTimerException(
        'You are not part of this shared session.',
      );
    }
  }

  bool _canManageLobby(Map<String, dynamic> data, String uid) {
    if (uid.isEmpty) return false;
    if ((data['ownerUid'] as String?)?.trim() == uid) return true;
    if (data['canInviteeEdit'] != true) return false;
    final members = _readSessionMembers(data['members']);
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
        status == 'deleted' ||
        status == 'left';
  }

  List<String> _readStringList(dynamic value) {
    return (value as List<dynamic>?)
            ?.whereType<String>()
            .map((uid) => uid.trim())
            .where((uid) => uid.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
  }

  Map<String, Map<String, dynamic>> _readSessionMembers(dynamic value) {
    if (value is! Map) return const <String, Map<String, dynamic>>{};
    final members = <String, Map<String, dynamic>>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      final member = entry.value;
      if (uid.isEmpty || member is! Map) continue;
      members[uid] = Map<String, dynamic>.from(member);
    }
    return members;
  }
}
