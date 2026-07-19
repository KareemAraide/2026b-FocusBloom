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
    this.partnerPreviews = const <TaskSharedPartner>[],
  });

  final List<String> friendUids;
  final bool inviteeCanEdit;
  final List<TaskSharedPartner> partnerPreviews;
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

  String? get _displayName =>
      FirebaseAuth.instance.currentUser?.displayName?.trim();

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

  Stream<SharedSessionFocusCount> watchFocusCountForTask(String taskId) {
    final uid = _uid;
    final normalizedTaskId = taskId.trim();
    if (uid == null || uid.isEmpty || normalizedTaskId.isEmpty) {
      return Stream<SharedSessionFocusCount>.value(
        SharedSessionFocusCount.empty,
      );
    }
    return _watchVisibleInviteDocsForUid(uid).map((docs) {
      final sessionDocs = docs
          .where((doc) {
            return _isVisibleParticipantStatus(doc.data()['status'] as String?);
          })
          .toList(growable: false);
      final matchingSessionKeys = <String>{};
      for (final doc in sessionDocs) {
        final data = doc.data();
        final inviteStatus = data['status'] as String?;
        final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
        final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
        final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
        final receiverTaskId =
            (data['receiverTaskId'] as String?)?.trim() ?? '';
        final matchesTask =
            (senderUid == uid && ownerTaskId == normalizedTaskId) ||
            (inviteStatus ==
                    SharedSessionInviteStatus.accepted.firestoreValue &&
                receiverUid == uid &&
                receiverTaskId == normalizedTaskId);
        if (matchesTask) {
          matchingSessionKeys.add(_sessionKey(senderUid, ownerTaskId));
        }
      }
      if (matchingSessionKeys.isEmpty) return SharedSessionFocusCount.empty;

      final activeParticipantUids = <String>{};
      final participantsByUid = <String, SharedSessionParticipant>{};
      final participantStatusesByUid =
          <String, SharedSessionParticipantStatus>{};
      for (final doc in sessionDocs) {
        final data = doc.data();
        final inviteStatus = SharedSessionInviteStatusX.fromFirestore(
          data['status'] as String?,
        );
        final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
        final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
        final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
        if (!matchingSessionKeys.contains(
          _sessionKey(senderUid, ownerTaskId),
        )) {
          continue;
        }
        final participantProfiles = _readParticipantProfiles(
          data['participantProfiles'],
        );
        for (final entry in participantProfiles.entries) {
          final profile = entry.value;
          _upsertParticipant(
            participantsByUid,
            uid: entry.key,
            email: profile['email'],
            displayName: profile['displayName'],
            skinPackageId: profile['skinPackageId'],
          );
        }
        _upsertParticipant(
          participantsByUid,
          uid: senderUid,
          email: (data['senderEmail'] as String?)?.trim(),
          displayName: (data['senderDisplayName'] as String?)?.trim(),
        );
        _upsertParticipant(
          participantsByUid,
          uid: receiverUid,
          email: (data['receiverEmail'] as String?)?.trim(),
          displayName: (data['receiverDisplayName'] as String?)?.trim(),
        );
        for (final participantUid in _readStringList(data['participantIds'])) {
          _upsertParticipant(participantsByUid, uid: participantUid);
        }
        if (senderUid.isNotEmpty) {
          participantStatusesByUid.putIfAbsent(
            senderUid,
            () => SharedSessionParticipantStatus.joined,
          );
        }
        activeParticipantUids.addAll(
          _readStringList(data['activeParticipantUids']),
        );
        final participantStatuses = _readParticipantStatuses(
          data['participantStatuses'],
        );
        participantStatusesByUid.addAll(participantStatuses);
        _applyInviteParticipantStatuses(
          participantStatusesByUid,
          inviteStatus: inviteStatus,
          senderUid: senderUid,
          receiverUid: receiverUid,
        );
        final lastActivityUid =
            (data['lastActivityUserUid'] as String?)?.trim() ?? '';
        if (lastActivityUid.isNotEmpty &&
            !participantStatusesByUid.containsKey(lastActivityUid)) {
          participantStatusesByUid[lastActivityUid] =
              SharedSessionParticipantStatusX.fromFirestore(
                data['lastActivityType'] as String?,
              );
        }
      }
      if (participantsByUid.containsKey(uid)) {
        _upsertParticipant(
          participantsByUid,
          uid: uid,
          email: _email,
          displayName: _displayName,
        );
      }
      activeParticipantUids.removeWhere(
        (activeUid) => !participantsByUid.containsKey(activeUid),
      );
      final participants =
          participantsByUid.values
              .map((participant) {
                var status =
                    participantStatusesByUid[participant.uid] ??
                    SharedSessionParticipantStatus.joined;
                if (activeParticipantUids.contains(participant.uid)) {
                  status = SharedSessionParticipantStatus.focusing;
                } else if (status == SharedSessionParticipantStatus.focusing) {
                  status = SharedSessionParticipantStatus.joined;
                }
                return participant.copyWith(status: status);
              })
              .toList(growable: false)
            ..sort((a, b) {
              final statusComparison = _statusSortOrder(
                a.status,
              ).compareTo(_statusSortOrder(b.status));
              if (statusComparison != 0) return statusComparison;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
      return SharedSessionFocusCount(
        focusingCount: activeParticipantUids.length,
        participantCount: participantsByUid.length,
        participants: participants,
      );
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

    final QuerySnapshot<Map<String, dynamic>> existingInviteSnapshot;
    try {
      existingInviteSnapshot = await _invites
          .where('participantIds', arrayContains: currentUid)
          .get();
    } on FirebaseException catch (error) {
      throw SharedSessionInviteException(
        _firebaseErrorMessage(
          'Could not check existing shared session invites',
          error,
        ),
      );
    }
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
    final unconfirmedFriendUids = <String>[];
    final pendingInviteesByUid = <String, Map<String, dynamic>>{};
    for (final friendUid in uniqueFriendUids) {
      if (existingReceiverUids.contains(friendUid)) continue;
      final friendDoc = await _readConfirmedFriendDoc(
        currentUid: currentUid,
        friendUid: friendUid,
      );
      final friendData = friendDoc.data();
      if (friendData?['status'] != 'confirmed') {
        unconfirmedFriendUids.add(friendUid);
        continue;
      }
      pendingInviteesByUid[friendUid] = friendData!;
    }

    final sessionParticipantUids = <String>{
      currentUid,
      ...existingReceiverUids,
      ...pendingInviteesByUid.keys,
    }.toList(growable: false)..sort();

    for (final entry in pendingInviteesByUid.entries) {
      final friendUid = entry.key;
      final friendData = entry.value;

      final receiverEmail =
          (friendData['email'] as String?)?.trim().isNotEmpty == true
          ? (friendData['email'] as String).trim()
          : 'FocusBloom user';
      final receiverDisplayName = (friendData['displayName'] as String?)
          ?.trim();
      final senderDisplayName = _displayName;
      final inviteRef = _invites.doc();
      inviteIds.add(inviteRef.id);
      participantUids.add(friendUid);
      batch.set(inviteRef, {
        'senderUid': currentUid,
        'senderEmail': currentEmail,
        if (senderDisplayName != null && senderDisplayName.isNotEmpty)
          'senderDisplayName': senderDisplayName,
        'receiverUid': friendUid,
        'receiverEmail': receiverEmail,
        if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
          'receiverDisplayName': receiverDisplayName,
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
        'allParticipantIds': sessionParticipantUids,
        'participantStatuses': <String, String>{
          currentUid: SharedSessionParticipantStatus.joined.firestoreValue,
          friendUid: SharedSessionParticipantStatus.pending.firestoreValue,
        },
        'participantProfiles': <String, Map<String, String>>{
          currentUid: <String, String>{
            'email': currentEmail,
            if (senderDisplayName != null && senderDisplayName.isNotEmpty)
              'displayName': senderDisplayName,
          },
          friendUid: <String, String>{
            'email': receiverEmail,
            if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
              'displayName': receiverDisplayName,
          },
        },
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      hasInvite = true;
    }
    for (final doc in existingInviteSnapshot.docs) {
      final data = doc.data();
      if (data['senderUid'] != currentUid || data['taskId'] != taskId) {
        continue;
      }
      if (!_isActiveInviteStatus(data['status'] as String?)) continue;
      batch.set(doc.reference, {
        'allParticipantIds': sessionParticipantUids,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      hasInvite = true;
    }
    if (!hasInvite) {
      if (unconfirmedFriendUids.isNotEmpty) {
        throw const SharedSessionInviteException(
          'Shared invite could not be sent because the selected friend is not confirmed yet.',
        );
      }
      return;
    }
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
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw SharedSessionInviteException(
        _firebaseErrorMessage('Could not write shared session invite', error),
      );
    }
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
    final docs = await _fetchVisibleInviteDocsForUid(currentUid);
    final matchingSessionKeys = <String>{};
    final friendUids = <String>{};
    final partnerPreviewsByUid = <String, TaskSharedPartner>{};
    var inviteeCanEdit = false;
    for (final doc in docs) {
      final data = doc.data();
      if (!_isActiveInviteStatus(data['status'] as String?)) continue;
      final status = data['status'] as String?;
      final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
      final receiverTaskId = (data['receiverTaskId'] as String?)?.trim() ?? '';
      final matchesOwnerTask =
          senderUid == currentUid && ownerTaskId == normalizedTaskId;
      final matchesReceiverTask =
          status == SharedSessionInviteStatus.accepted.firestoreValue &&
          receiverUid == currentUid &&
          receiverTaskId == normalizedTaskId;
      if (!matchesOwnerTask && !matchesReceiverTask) continue;
      matchingSessionKeys.add(_sessionKey(senderUid, ownerTaskId));
      inviteeCanEdit = inviteeCanEdit || data['canInviteeEdit'] == true;
    }
    if (matchingSessionKeys.isNotEmpty) {
      for (final doc in docs) {
        final data = doc.data();
        if (!_isActiveInviteStatus(data['status'] as String?)) continue;
        final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
        final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
        final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
        if (!matchingSessionKeys.contains(
          _sessionKey(senderUid, ownerTaskId),
        )) {
          continue;
        }
        if (senderUid.isNotEmpty && senderUid != currentUid) {
          friendUids.add(senderUid);
          _upsertTaskPartnerPreview(
            partnerPreviewsByUid,
            uid: senderUid,
            email: (data['senderEmail'] as String?)?.trim(),
            displayName: (data['senderDisplayName'] as String?)?.trim(),
          );
        }
        if (receiverUid.isNotEmpty && receiverUid != currentUid) {
          friendUids.add(receiverUid);
          _upsertTaskPartnerPreview(
            partnerPreviewsByUid,
            uid: receiverUid,
            email: (data['receiverEmail'] as String?)?.trim(),
            displayName: (data['receiverDisplayName'] as String?)?.trim(),
          );
        }
        for (final participantUid in _readStringList(data['participantIds'])) {
          if (participantUid != currentUid) friendUids.add(participantUid);
        }
        final participantProfiles = _readParticipantProfiles(
          data['participantProfiles'],
        );
        for (final entry in participantProfiles.entries) {
          if (entry.key == currentUid) continue;
          friendUids.add(entry.key);
          final profile = entry.value;
          _upsertTaskPartnerPreview(
            partnerPreviewsByUid,
            uid: entry.key,
            email: profile['email'],
            displayName: profile['displayName'],
          );
        }
        inviteeCanEdit = inviteeCanEdit || data['canInviteeEdit'] == true;
      }
    }
    final partnerPreviews = partnerPreviewsByUid.values.toList(growable: false)
      ..sort(
        (a, b) => a.displayLabel.toLowerCase().compareTo(
          b.displayLabel.toLowerCase(),
        ),
      );
    return SharedSessionInviteSelection(
      friendUids: friendUids.toList(growable: false)..sort(),
      inviteeCanEdit: inviteeCanEdit,
      partnerPreviews: partnerPreviews,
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

  bool _isVisibleParticipantStatus(String? status) {
    return status == SharedSessionInviteStatus.pending.firestoreValue ||
        status == SharedSessionInviteStatus.accepted.firestoreValue;
  }

  String _sessionKey(String senderUid, String ownerTaskId) {
    return '${senderUid.trim()}::${ownerTaskId.trim()}';
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _fetchVisibleInviteDocsForUid(String uid) async {
    final docsById = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    final participantSnapshot = await _invites
        .where('participantIds', arrayContains: uid)
        .get();
    for (final doc in participantSnapshot.docs) {
      docsById[doc.id] = doc;
    }

    try {
      final sessionSnapshot = await _invites
          .where('allParticipantIds', arrayContains: uid)
          .get();
      for (final doc in sessionSnapshot.docs) {
        docsById[doc.id] = doc;
      }
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;
    }

    return docsById.values.toList(growable: false);
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _watchVisibleInviteDocsForUid(String uid) {
    final controller =
        StreamController<List<QueryDocumentSnapshot<Map<String, dynamic>>>>();
    final docsBySource =
        <String, Map<String, QueryDocumentSnapshot<Map<String, dynamic>>>>{
          'participantIds':
              <String, QueryDocumentSnapshot<Map<String, dynamic>>>{},
          'allParticipantIds':
              <String, QueryDocumentSnapshot<Map<String, dynamic>>>{},
        };
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? participantSub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sessionSub;

    void emit() {
      if (controller.isClosed) return;
      final docsById = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final sourceDocs in docsBySource.values) {
        docsById.addAll(sourceDocs);
      }
      controller.add(docsById.values.toList(growable: false));
    }

    void updateSource(
      String source,
      QuerySnapshot<Map<String, dynamic>> snapshot,
    ) {
      docsBySource[source] =
          <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
            for (final doc in snapshot.docs) doc.id: doc,
          };
      emit();
    }

    void addRequiredError(Object error, StackTrace stackTrace) {
      if (!controller.isClosed) controller.addError(error, stackTrace);
    }

    void addOptionalSessionError(Object error, StackTrace stackTrace) {
      if (error is FirebaseException && error.code == 'permission-denied') {
        return;
      }
      addRequiredError(error, stackTrace);
    }

    controller.onListen = () {
      participantSub = _invites
          .where('participantIds', arrayContains: uid)
          .snapshots()
          .listen(
            (snapshot) => updateSource('participantIds', snapshot),
            onError: addRequiredError,
          );
      sessionSub = _invites
          .where('allParticipantIds', arrayContains: uid)
          .snapshots()
          .listen(
            (snapshot) => updateSource('allParticipantIds', snapshot),
            onError: addOptionalSessionError,
          );
    };
    controller.onCancel = () async {
      await participantSub?.cancel();
      await sessionSub?.cancel();
    };

    return controller.stream;
  }

  void _upsertTaskPartnerPreview(
    Map<String, TaskSharedPartner> partnersByUid, {
    required String uid,
    String? email,
    String? displayName,
  }) {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) return;
    final normalizedEmail = email?.trim();
    final normalizedDisplayName = displayName?.trim();
    final existing = partnersByUid[normalizedUid];
    final nextEmail = normalizedEmail != null && normalizedEmail.isNotEmpty
        ? normalizedEmail
        : existing?.email ?? 'FocusBloom user';
    final nextDisplayName =
        normalizedDisplayName != null && normalizedDisplayName.isNotEmpty
        ? normalizedDisplayName
        : existing?.displayName;
    partnersByUid[normalizedUid] = TaskSharedPartner(
      uid: normalizedUid,
      email: nextEmail,
      displayName: nextDisplayName,
    );
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _readConfirmedFriendDoc({
    required String currentUid,
    required String friendUid,
  }) async {
    try {
      return await _users
          .doc(currentUid)
          .collection('friends')
          .doc(friendUid)
          .get();
    } on FirebaseException catch (error) {
      throw SharedSessionInviteException(
        _firebaseErrorMessage('Could not verify selected friend', error),
      );
    }
  }

  String _firebaseErrorMessage(String prefix, FirebaseException error) {
    final detail = error.message?.trim();
    if (detail == null || detail.isEmpty) {
      return '$prefix. Firebase error: ${error.code}.';
    }
    return '$prefix. Firebase error: ${error.code}: $detail';
  }

  List<String> _readStringList(dynamic value) {
    return (value as List<dynamic>?)
            ?.whereType<String>()
            .map((uid) => uid.trim())
            .where((uid) => uid.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
  }

  Map<String, SharedSessionParticipantStatus> _readParticipantStatuses(
    dynamic value,
  ) {
    if (value is! Map) return const <String, SharedSessionParticipantStatus>{};
    final statuses = <String, SharedSessionParticipantStatus>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      if (uid.isEmpty) continue;
      statuses[uid] = SharedSessionParticipantStatusX.fromFirestore(
        entry.value is String ? entry.value as String : null,
      );
    }
    return statuses;
  }

  void _applyInviteParticipantStatuses(
    Map<String, SharedSessionParticipantStatus> statusesByUid, {
    required SharedSessionInviteStatus inviteStatus,
    required String senderUid,
    required String receiverUid,
  }) {
    if (senderUid.isNotEmpty) {
      statusesByUid.putIfAbsent(
        senderUid,
        () => SharedSessionParticipantStatus.joined,
      );
    }
    if (receiverUid.isEmpty) return;
    if (inviteStatus == SharedSessionInviteStatus.pending) {
      statusesByUid[receiverUid] = SharedSessionParticipantStatus.pending;
      return;
    }
    final receiverStatus = statusesByUid[receiverUid];
    if (receiverStatus == null ||
        receiverStatus == SharedSessionParticipantStatus.pending) {
      statusesByUid[receiverUid] = SharedSessionParticipantStatus.joined;
    }
  }

  Map<String, Map<String, String?>> _readParticipantProfiles(dynamic value) {
    if (value is! Map) return const <String, Map<String, String?>>{};
    final profiles = <String, Map<String, String?>>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      final profile = entry.value;
      if (uid.isEmpty || profile is! Map) continue;
      profiles[uid] = <String, String?>{
        'email': profile['email'] is String
            ? (profile['email'] as String).trim()
            : null,
        'displayName': profile['displayName'] is String
            ? (profile['displayName'] as String).trim()
            : null,
        'skinPackageId': profile['skinPackageId'] is String
            ? (profile['skinPackageId'] as String).trim()
            : null,
      };
    }
    return profiles;
  }

  void _upsertParticipant(
    Map<String, SharedSessionParticipant> participantsByUid, {
    required String uid,
    String? email,
    String? displayName,
    String? skinPackageId,
  }) {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) return;
    final normalizedEmail = email?.trim();
    final normalizedDisplayName = displayName?.trim();
    final normalizedSkinPackageId = skinPackageId?.trim();
    final name =
        normalizedDisplayName != null && normalizedDisplayName.isNotEmpty
        ? normalizedDisplayName
        : normalizedEmail != null && normalizedEmail.isNotEmpty
        ? normalizedEmail
        : 'FocusBloom user';
    final existing = participantsByUid[normalizedUid];
    if (existing == null) {
      participantsByUid[normalizedUid] = SharedSessionParticipant(
        uid: normalizedUid,
        name: name,
        email: normalizedEmail?.isEmpty == true ? null : normalizedEmail,
        skinPackageId: normalizedSkinPackageId?.isEmpty == true
            ? null
            : normalizedSkinPackageId,
      );
      return;
    }
    participantsByUid[normalizedUid] = existing.copyWith(
      name: existing.name == 'FocusBloom user' ? name : existing.name,
      email:
          existing.email ??
          (normalizedEmail?.isEmpty == true ? null : normalizedEmail),
      skinPackageId:
          existing.skinPackageId ??
          (normalizedSkinPackageId?.isEmpty == true
              ? null
              : normalizedSkinPackageId),
    );
  }

  int _statusSortOrder(SharedSessionParticipantStatus status) {
    return switch (status) {
      SharedSessionParticipantStatus.focusing => 0,
      SharedSessionParticipantStatus.joined => 1,
      SharedSessionParticipantStatus.pending => 2,
      SharedSessionParticipantStatus.finished => 3,
      SharedSessionParticipantStatus.left => 4,
      SharedSessionParticipantStatus.declined => 5,
    };
  }
}
