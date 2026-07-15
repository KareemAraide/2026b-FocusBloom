import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/data/history_service.dart';
import '../../../shared/models/focus_task.dart';

enum SharedSessionActivityEvent { started, left, finished }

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
    if (uid == null || uid.isEmpty || !task.isSharedSessionTask) return;

    final snapshot = await _invites
        .where('participantIds', arrayContains: uid)
        .get();
    final matchingDocs = snapshot.docs
        .where((doc) {
          final data = doc.data();
          if (data['status'] != 'accepted') return false;
          if (data['senderUid'] == uid && data['taskId'] == task.id) {
            return true;
          }
          if (data['receiverUid'] == uid && data['receiverTaskId'] == task.id) {
            return true;
          }
          if (task.sharedSessionInviteId != null &&
              doc.id == task.sharedSessionInviteId) {
            return true;
          }
          return false;
        })
        .toList(growable: false);
    if (matchingDocs.isEmpty) return;

    final batch = FirebaseFirestore.instance.batch();
    for (final doc in matchingDocs) {
      batch.set(
        doc.reference,
        _payload(uid: uid, event: event),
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
  }) {
    final now = FieldValue.serverTimestamp();
    final text = switch (event) {
      SharedSessionActivityEvent.started => '$_label started focusing.',
      SharedSessionActivityEvent.left => '$_label left the session.',
      SharedSessionActivityEvent.finished => '$_label finished the session.',
    };
    final activeParticipantUpdate = switch (event) {
      SharedSessionActivityEvent.started => FieldValue.arrayUnion(<String>[
        uid,
      ]),
      SharedSessionActivityEvent.left || SharedSessionActivityEvent.finished =>
        FieldValue.arrayRemove(<String>[uid]),
    };
    return {
      'activeParticipantUids': activeParticipantUpdate,
      'lastActivityText': text,
      'lastActivityUserUid': uid,
      'lastActivityType': event.name,
      'lastActivityAt': now,
      'updatedAt': now,
    };
  }
}
