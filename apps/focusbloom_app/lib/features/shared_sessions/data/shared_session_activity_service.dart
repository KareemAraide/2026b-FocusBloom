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

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  String get _label {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final email = user?.email?.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'Someone';
  }

  Future<void> announce({
    required FocusTask task,
    required SharedSessionActivityEvent event,
    int? totalSeconds,
  }) async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;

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
    if (matchingDocs.isEmpty) return;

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
    await batch.commit();
    await HistoryService.instance.logSharedSessionActivity(
      taskId: task.id,
      taskTitle: task.title,
      actorLabel: _label,
      action: event.name,
    );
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
      SharedSessionActivityEvent.left => SharedSessionParticipantStatus.left,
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
}
