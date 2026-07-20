import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/data/history_service.dart';
import '../../../shared/models/focus_task.dart';
import '../models/shared_session_invite.dart';

enum SharedSessionActivityEvent { started, waiting, left, finished }

class SharedSessionActivityService {
  SharedSessionActivityService._();

  static final SharedSessionActivityService instance =
      SharedSessionActivityService._();

  CollectionReference<Map<String, dynamic>> get _invites =>
      FirebaseFirestore.instance.collection('sharedSessionInvites');

  CollectionReference<Map<String, dynamic>> get _sharedSessions =>
      FirebaseFirestore.instance.collection('sharedSessions');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  String get _label {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final email = user?.email?.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'Someone';
  }

  Stream<int> watchActualSharedSecondsWithFriend(String friendUid) {
    final uid = _uid;
    final normalizedFriendUid = friendUid.trim();
    if (uid == null ||
        uid.isEmpty ||
        normalizedFriendUid.isEmpty ||
        normalizedFriendUid == uid) {
      return Stream<int>.value(0);
    }
    return _sharedSessions
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
          var totalSeconds = 0;
          for (final doc in snapshot.docs) {
            final data = doc.data();
            final members = _readSessionMembers(data['members']);
            if (!members.containsKey(normalizedFriendUid)) continue;
            totalSeconds += _readSharedFocusSeconds(
              data['sharedFocusSecondsByMember'],
              uid,
              normalizedFriendUid,
            );
          }
          return totalSeconds;
        });
  }

  Future<void> announce({
    required FocusTask task,
    required SharedSessionActivityEvent event,
    int? totalSeconds,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;

    final sharedSessionId = task.sharedSessionId;
    final sharedSessionSnapshot =
        sharedSessionId == null || sharedSessionId.isEmpty
        ? null
        : await _sharedSessions.doc(sharedSessionId).get();
    final snapshot = await _invites
        .where('participantIds', arrayContains: uid)
        .get();
    final activeDocs = <DocumentSnapshot<Map<String, dynamic>>>[
      ...snapshot.docs.where((doc) {
        final data = doc.data();
        final status = data['status'] as String?;
        return status != 'rejected' && status != 'canceled';
      }),
    ];
    final matchingSessionKeys = <String>{};
    for (final doc in activeDocs) {
      final data = doc.data();
      if (data == null) continue;
      final status = data['status'] as String?;
      final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
      final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      final receiverTaskId = (data['receiverTaskId'] as String?)?.trim() ?? '';
      if (senderUid == uid && ownerTaskId == task.id) {
        matchingSessionKeys.add(_sessionKey(senderUid, ownerTaskId));
      } else if (status == 'accepted' &&
          receiverUid == uid &&
          receiverTaskId == task.id) {
        matchingSessionKeys.add(_sessionKey(senderUid, ownerTaskId));
      } else if (task.sharedSessionInviteId != null &&
          doc.id == task.sharedSessionInviteId) {
        matchingSessionKeys.add(_sessionKey(senderUid, ownerTaskId));
      }
    }
    final matchingDocs = <DocumentSnapshot<Map<String, dynamic>>>[
      ...activeDocs.where((doc) {
        final data = doc.data();
        if (data == null) return false;
        final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
        final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
        return matchingSessionKeys.contains(
          _sessionKey(senderUid, ownerTaskId),
        );
      }),
    ];
    final inviteId = task.sharedSessionInviteId;
    if (inviteId != null &&
        inviteId.isNotEmpty &&
        !matchingDocs.any((doc) => doc.id == inviteId)) {
      final inviteSnapshot = await _invites.doc(inviteId).get();
      if (inviteSnapshot.exists) {
        matchingDocs.add(inviteSnapshot);
      }
    }
    final hasSharedSession =
        sharedSessionSnapshot != null && sharedSessionSnapshot.exists;
    if (matchingDocs.isEmpty && !hasSharedSession) return;

    if (hasSharedSession) {
      await _applySharedSessionActivity(
        sharedSessionSnapshot.reference,
        uid: uid,
        event: event,
      );
    }
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in matchingDocs) {
      batch.set(
        doc.reference,
        _payload(
          uid: uid,
          event: event,
          participantStatuses: doc.data()?['participantStatuses'],
        ),
        SetOptions(merge: true),
      );
    }
    if (matchingDocs.isNotEmpty) {
      await batch.commit();
    }
    await HistoryService.instance.logSharedSessionActivity(
      taskId: task.id,
      taskTitle: task.title,
      actorLabel: _label,
      action: event.name,
    );
  }

  Future<void> _applySharedSessionActivity(
    DocumentReference<Map<String, dynamic>> sessionRef, {
    required String uid,
    required SharedSessionActivityEvent event,
  }) async {
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(sessionRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;
      final now = Timestamp.now();
      final members = _readSessionMembers(data['members']);
      final currentMember = members[uid] ?? const <String, dynamic>{};
      final currentFocusStartedAt = _readTimestamp(
        currentMember['focusStartedAt'],
      );
      final payload = _sharedSessionPayload(
        data: data,
        uid: uid,
        event: event,
        now: now,
        focusStartedAt: currentFocusStartedAt,
      );
      transaction.set(sessionRef, payload, SetOptions(merge: true));
    });
  }

  Map<String, dynamic> _payload({
    required String uid,
    required SharedSessionActivityEvent event,
    required dynamic participantStatuses,
  }) {
    final now = FieldValue.serverTimestamp();
    final text = switch (event) {
      SharedSessionActivityEvent.started => '$_label started focusing.',
      SharedSessionActivityEvent.waiting => '$_label paused focusing.',
      SharedSessionActivityEvent.left => '$_label left the session.',
      SharedSessionActivityEvent.finished => '$_label finished the session.',
    };
    final activeParticipantUpdate = switch (event) {
      SharedSessionActivityEvent.started => FieldValue.arrayUnion(<String>[
        uid,
      ]),
      SharedSessionActivityEvent.waiting ||
      SharedSessionActivityEvent.left ||
      SharedSessionActivityEvent.finished => FieldValue.arrayRemove(<String>[
        uid,
      ]),
    };
    final nextParticipantStatuses = _readParticipantStatuses(
      participantStatuses,
    );
    nextParticipantStatuses[uid] = _statusForEvent(event).firestoreValue;
    return {
      'activeParticipantUids': activeParticipantUpdate,
      'participantStatuses': nextParticipantStatuses,
      'lastActivityText': text,
      'lastActivityUserUid': uid,
      'lastActivityType': event.name,
      'lastActivityAt': now,
      'updatedAt': now,
    };
  }

  Map<String, dynamic> _sharedSessionPayload({
    required Map<String, dynamic> data,
    required String uid,
    required SharedSessionActivityEvent event,
    required Timestamp now,
    required DateTime? focusStartedAt,
  }) {
    final payload = _payload(
      uid: uid,
      event: event,
      participantStatuses: const <String, String>{},
    );
    final status = _statusForEvent(event).firestoreValue;
    final focusStartedAtUpdate = event == SharedSessionActivityEvent.started
        ? (focusStartedAt == null ? now : Timestamp.fromDate(focusStartedAt))
        : null;
    return <String, dynamic>{
      ...payload,
      'activeMemberIds': payload['activeParticipantUids'],
      ..._sharedFocusOverlapPayload(
        data: data,
        uid: uid,
        event: event,
        now: now,
        focusStartedAt: focusStartedAt,
      ),
      'members': {
        uid: {
          'uid': uid,
          'status': status,
          'focusStartedAt': focusStartedAtUpdate,
          'updatedAt': FieldValue.serverTimestamp(),
        },
      },
    };
  }

  Map<String, dynamic> _sharedFocusOverlapPayload({
    required Map<String, dynamic> data,
    required String uid,
    required SharedSessionActivityEvent event,
    required Timestamp now,
    required DateTime? focusStartedAt,
  }) {
    if (event == SharedSessionActivityEvent.started || focusStartedAt == null) {
      return const <String, dynamic>{};
    }
    final nowDate = now.toDate();
    final members = _readSessionMembers(data['members']);
    final incrementsByMember = <String, Map<String, dynamic>>{};
    for (final entry in members.entries) {
      final otherUid = entry.key.trim();
      if (otherUid.isEmpty || otherUid == uid) continue;
      final otherStartedAt = _readTimestamp(entry.value['focusStartedAt']);
      if (otherStartedAt == null) continue;
      final overlapStart = focusStartedAt.isAfter(otherStartedAt)
          ? focusStartedAt
          : otherStartedAt;
      final seconds = nowDate.difference(overlapStart).inSeconds;
      if (seconds <= 0) continue;
      final safeSeconds = seconds.clamp(0, 24 * 60 * 60);
      incrementsByMember.putIfAbsent(uid, () => <String, dynamic>{})[otherUid] =
          FieldValue.increment(safeSeconds);
      incrementsByMember.putIfAbsent(otherUid, () => <String, dynamic>{})[uid] =
          FieldValue.increment(safeSeconds);
    }
    if (incrementsByMember.isEmpty) return const <String, dynamic>{};
    return <String, dynamic>{'sharedFocusSecondsByMember': incrementsByMember};
  }

  String _sessionKey(String senderUid, String ownerTaskId) {
    return '${senderUid.trim()}::${ownerTaskId.trim()}';
  }

  SharedSessionParticipantStatus _statusForEvent(
    SharedSessionActivityEvent event,
  ) {
    return switch (event) {
      SharedSessionActivityEvent.started =>
        SharedSessionParticipantStatus.focusing,
      SharedSessionActivityEvent.waiting =>
        SharedSessionParticipantStatus.joined,
      SharedSessionActivityEvent.left => SharedSessionParticipantStatus.joined,
      SharedSessionActivityEvent.finished =>
        SharedSessionParticipantStatus.finished,
    };
  }

  Map<String, String> _readParticipantStatuses(dynamic value) {
    if (value is! Map) return <String, String>{};
    final statuses = <String, String>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      final status = entry.value is String
          ? SharedSessionParticipantStatusX.fromFirestore(
              entry.value as String,
            ).firestoreValue
          : SharedSessionParticipantStatus.joined.firestoreValue;
      if (uid.isEmpty) continue;
      statuses[uid] = status;
    }
    return statuses;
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

  DateTime? _readTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return null;
  }

  int _readSharedFocusSeconds(dynamic value, String uid, String friendUid) {
    if (value is! Map) return 0;
    final currentMap = value[uid];
    if (currentMap is Map) {
      final seconds = currentMap[friendUid];
      if (seconds is num) return seconds.toInt().clamp(0, 1 << 31);
    }
    final friendMap = value[friendUid];
    if (friendMap is Map) {
      final seconds = friendMap[uid];
      if (seconds is num) return seconds.toInt().clamp(0, 1 << 31);
    }
    return 0;
  }
}
