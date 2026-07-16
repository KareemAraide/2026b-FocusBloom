import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/data/category_service.dart';
import '../../../shared/data/cached_realtime_stream.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/task_notification_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../models/shared_session_invite.dart';

class SharedSessionInviteException implements Exception {
  const SharedSessionInviteException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SharedSessionInviteSelection {
  const SharedSessionInviteSelection({
    required this.friendUids,
    required this.inviteeCanEdit,
  });

  final List<String> friendUids;
  final bool inviteeCanEdit;
}

class SharedSessionInviteService {
  SharedSessionInviteService._();

  static final SharedSessionInviteService instance =
      SharedSessionInviteService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _invites =>
      FirebaseFirestore.instance.collection('sharedSessionInvites');

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  String? get _email => FirebaseAuth.instance.currentUser?.email?.trim();

  String? _invitesStreamUid;
  CachedRealtimeStream<List<SharedSessionInvite>>? _invitesStreamCache;

  Stream<List<SharedSessionInvite>> watchInvites() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      return Stream<List<SharedSessionInvite>>.value(
        const <SharedSessionInvite>[],
      );
    }
    if (_invitesStreamUid != uid) {
      _invitesStreamCache?.dispose();
      _invitesStreamUid = uid;
      _invitesStreamCache = CachedRealtimeStream<List<SharedSessionInvite>>(
        () => _watchInvitesForUid(uid),
      );
    }
    return _invitesStreamCache!.stream;
  }

  Stream<List<SharedSessionInvite>> _watchInvitesForUid(String uid) {
    return _invites.where('participantIds', arrayContains: uid).snapshots().map(
      (snapshot) {
        final invites = snapshot.docs
            .map(
              (doc) => SharedSessionInvite.fromDoc(doc: doc, currentUid: uid),
            )
            .toList(growable: false);
        return invites..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      },
    );
  }

  Stream<int> watchIncomingPendingInviteCount() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return Stream<int>.value(0);
    return watchInvites().map((invites) {
      return invites
          .where(
            (invite) =>
                invite.receiverUid == uid &&
                invite.status == SharedSessionInviteStatus.pending,
          )
          .length;
    });
  }

  Future<void> sendInvitesForTask({
    required String taskId,
    required TaskDraft draft,
    required List<String> friendUids,
  }) async {
    final currentUid = _requireUid();
    final currentEmail = _requireEmail();
    final uniqueFriendUids = friendUids
        .map((uid) => uid.trim())
        .where((uid) => uid.isNotEmpty && uid != currentUid)
        .toSet()
        .toList(growable: false);
    if (uniqueFriendUids.isEmpty) return;

    final existingInviteSnapshot = await _invites
        .where('participantIds', arrayContains: currentUid)
        .get();
    final existingReceiverUids = existingInviteSnapshot.docs
        .map((doc) => doc.data())
        .where(
          (data) =>
              data['senderUid'] == currentUid &&
              data['taskId'] == taskId &&
              _isActiveInviteStatus(data['status'] as String?),
        )
        .map((data) => (data['receiverUid'] as String?)?.trim() ?? '')
        .where((uid) => uid.isNotEmpty)
        .toSet();

    final batch = FirebaseFirestore.instance.batch();
    var hasInvite = false;
    final inviteIds = <String>[];
    final participantUids = <String>{currentUid};
    for (final friendUid in uniqueFriendUids) {
      if (existingReceiverUids.contains(friendUid)) continue;
      final friendDoc = await _users
          .doc(currentUid)
          .collection('friends')
          .doc(friendUid)
          .get();
      final friendData = friendDoc.data();
      if (friendData?['status'] != 'confirmed') continue;

      final receiverEmail =
          (friendData?['email'] as String?)?.trim().isNotEmpty == true
          ? (friendData!['email'] as String).trim()
          : 'FocusBloom user';
      final inviteRef = _invites.doc();
      inviteIds.add(inviteRef.id);
      participantUids.add(friendUid);
      batch.set(inviteRef, {
        'senderUid': currentUid,
        'senderEmail': currentEmail,
        'receiverUid': friendUid,
        'receiverEmail': receiverEmail,
        'taskId': taskId,
        'taskTitle': draft.title.trim(),
        'taskDescription': draft.description.trim(),
        'workTimeSeconds': draft.workTimeSeconds,
        'workTimeMinutes': draft.workTimeMinutes,
        'categoryId': draft.categoryId,
        'deadlineAt': draft.deadlineAt == null
            ? null
            : Timestamp.fromDate(draft.deadlineAt!),
        'canInviteeEdit': draft.sharedSessionInviteeCanEdit,
        'scheduledStartAt': Timestamp.fromDate(draft.startAt),
        'scheduledEndAt': Timestamp.fromDate(draft.endAt),
        'status': SharedSessionInviteStatus.pending.firestoreValue,
        'participantIds': <String>[currentUid, friendUid],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      hasInvite = true;
    }
    if (!hasInvite) return;
    batch.set(
      _users.doc(currentUid).collection('tasks').doc(taskId),
      {
        'sharedSessionOwnerUid': currentUid,
        'sharedSessionCanEdit': true,
        'sharedSessionParticipantUids': FieldValue.arrayUnion(
          participantUids.toList(growable: false),
        ),
        'sharedSessionInviteIds': FieldValue.arrayUnion(inviteIds),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  Future<SharedSessionInviteSelection> getOutgoingInviteSelectionForTask(
    String taskId,
  ) async {
    final normalizedTaskId = taskId.trim();
    if (normalizedTaskId.isEmpty) {
      return const SharedSessionInviteSelection(
        friendUids: <String>[],
        inviteeCanEdit: false,
      );
    }
    final currentUid = _requireUid();
    final snapshot = await _invites
        .where('participantIds', arrayContains: currentUid)
        .get();
    final friendUids = <String>[];
    var inviteeCanEdit = false;
    for (final doc in snapshot.docs) {
      final data = doc.data();
      if (data['senderUid'] != currentUid) continue;
      if (data['taskId'] != normalizedTaskId) continue;
      if (!_isActiveInviteStatus(data['status'] as String?)) continue;
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      if (receiverUid.isEmpty) continue;
      friendUids.add(receiverUid);
      inviteeCanEdit = inviteeCanEdit || data['canInviteeEdit'] == true;
    }
    return SharedSessionInviteSelection(
      friendUids: friendUids.toSet().toList(growable: false),
      inviteeCanEdit: inviteeCanEdit,
    );
  }

  Future<void> syncInvitesForTask({
    required String taskId,
    required TaskDraft draft,
    required List<String> friendUids,
  }) async {
    final normalizedTaskId = taskId.trim();
    if (normalizedTaskId.isEmpty) return;
    await sendInvitesForTask(
      taskId: normalizedTaskId,
      draft: draft,
      friendUids: friendUids,
    );
  }

  Future<void> acceptInvite(String inviteId) async {
    final currentUid = _requireUid();
    await CategoryService.instance.ensureDefaultCategory();
    String? createdTaskId;
    TaskDraft? createdDraft;

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final inviteRef = _invites.doc(inviteId);
      final snapshot = await transaction.get(inviteRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const SharedSessionInviteException(
          'This shared session invite no longer exists.',
        );
      }
      if (data['receiverUid'] != currentUid) {
        throw const SharedSessionInviteException(
          'Only the invited friend can accept this invite.',
        );
      }
      if (data['status'] != SharedSessionInviteStatus.pending.firestoreValue) {
        throw const SharedSessionInviteException(
          'This invite is no longer pending.',
        );
      }

      final startAt =
          (data['scheduledStartAt'] as Timestamp?)?.toDate() ?? DateTime.now();
      final endAt =
          (data['scheduledEndAt'] as Timestamp?)?.toDate() ??
          startAt.add(const Duration(minutes: 30));
      final workTimeSeconds = data['workTimeSeconds'] is num
          ? (data['workTimeSeconds'] as num).toInt()
          : endAt.difference(startAt).inSeconds.clamp(1, 24 * 60 * 60);
      final title = (data['taskTitle'] as String?)?.trim().isNotEmpty == true
          ? (data['taskTitle'] as String).trim()
          : 'Shared session';
      final description = (data['taskDescription'] as String?)?.trim() ?? '';
      final deadlineAt = (data['deadlineAt'] as Timestamp?)?.toDate();
      final taskRef = _users.doc(currentUid).collection('tasks').doc();
      createdTaskId = taskRef.id;
      createdDraft = TaskDraft(
        title: title,
        description: description,
        startAt: startAt,
        endAt: endAt,
        workTimeSeconds: workTimeSeconds,
        categoryId: kDefaultCategoryId,
        deadlineAt: deadlineAt,
      );
      final now = FieldValue.serverTimestamp();
      transaction.set(taskRef, {
        'title': title,
        'description': description,
        'startAt': Timestamp.fromDate(startAt),
        'endAt': Timestamp.fromDate(endAt),
        'workTimeSeconds': workTimeSeconds,
        'workTimeMinutes': (workTimeSeconds / 60).ceil(),
        'categoryId': kDefaultCategoryId,
        'deadlineAt': deadlineAt == null
            ? null
            : Timestamp.fromDate(deadlineAt),
        'completed': false,
        'completedAt': null,
        'sharedSessionInviteId': inviteId,
        'sharedSessionOriginalTaskId':
            (data['taskId'] as String?)?.trim() ?? '',
        'sharedSessionOwnerUid': (data['senderUid'] as String?)?.trim() ?? '',
        'sharedSessionOwnerEmail':
            (data['senderEmail'] as String?)?.trim() ?? 'FocusBloom user',
        'sharedSessionCanEdit': data['canInviteeEdit'] == true,
        'createdAt': now,
        'updatedAt': now,
      });
      transaction.set(inviteRef, {
        'status': SharedSessionInviteStatus.accepted.firestoreValue,
        'receiverTaskId': taskRef.id,
        'updatedAt': now,
        'acceptedAt': now,
      }, SetOptions(merge: true));
    });

    await HistoryService.instance.logTaskCreated(
      taskId: createdTaskId ?? inviteId,
      draft:
          createdDraft ??
          TaskDraft(
            title: 'Shared session',
            description: '',
            startAt: DateTime.now(),
            endAt: DateTime.now().add(const Duration(minutes: 30)),
            workTimeSeconds: 30 * 60,
            categoryId: kDefaultCategoryId,
          ),
    );
    unawaited(TaskNotificationService.instance.resyncForCurrentUser());
  }

  Future<void> rejectInvite(String inviteId) async {
    await _updateReceiverStatus(
      inviteId: inviteId,
      next: SharedSessionInviteStatus.rejected,
    );
  }

  Future<void> _updateReceiverStatus({
    required String inviteId,
    required SharedSessionInviteStatus next,
  }) async {
    final currentUid = _requireUid();
    final inviteRef = _invites.doc(inviteId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(inviteRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const SharedSessionInviteException(
          'This shared session invite no longer exists.',
        );
      }
      if (data['receiverUid'] != currentUid) {
        throw const SharedSessionInviteException(
          'Only the invited friend can update this invite.',
        );
      }
      if (data['status'] != SharedSessionInviteStatus.pending.firestoreValue) {
        throw const SharedSessionInviteException(
          'This invite is no longer pending.',
        );
      }
      transaction.set(inviteRef, {
        'status': next.firestoreValue,
        'updatedAt': FieldValue.serverTimestamp(),
        if (next == SharedSessionInviteStatus.accepted)
          'acceptedAt': FieldValue.serverTimestamp(),
        if (next == SharedSessionInviteStatus.rejected)
          'rejectedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  String _requireUid() {
    final uid = _uid;
    if (uid == null || uid.isEmpty) {
      throw const SharedSessionInviteException('User is not authenticated.');
    }
    return uid;
  }

  String _requireEmail() {
    final email = _email;
    if (email == null || email.isEmpty) {
      throw const SharedSessionInviteException('Current account has no email.');
    }
    return email;
  }

  bool _isActiveInviteStatus(String? status) {
    return status == SharedSessionInviteStatus.pending.firestoreValue ||
        status == SharedSessionInviteStatus.accepted.firestoreValue;
  }
}
