import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/data/category_service.dart';
import '../../../shared/data/cached_realtime_stream.dart';
import '../../../shared/data/history_service.dart';
import '../../../shared/data/task_notification_service.dart';
import '../../../shared/models/focus_task.dart';
import '../../../shared/models/task_category.dart';
import '../../../shared/rewards/life_momentum_calculator.dart';
import '../../../shared/state/app_life_store.dart';
import '../../../shared/state/app_settings_store.dart';
import '../../../shared/state/avatar_state_store.dart';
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
    this.pendingFriendUids = const <String>[],
    this.partners = const <TaskDraftSharedPartner>[],
    required this.inviteeCanEdit,
  });

  final List<String> friendUids;
  final List<String> pendingFriendUids;
  final List<TaskDraftSharedPartner> partners;
  final bool inviteeCanEdit;
}

class _SharedInviteData {
  const _SharedInviteData({required this.id, required this.data});

  final String id;
  final Map<String, dynamic> data;
}

class SharedSessionInviteService {
  SharedSessionInviteService._();

  static final SharedSessionInviteService instance =
      SharedSessionInviteService._();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  CollectionReference<Map<String, dynamic>> get _invites =>
      FirebaseFirestore.instance.collection('sharedSessionInvites');

  CollectionReference<Map<String, dynamic>> get _sharedSessions =>
      FirebaseFirestore.instance.collection('sharedSessions');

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
    return _watchInviteDocsForUid(uid).map((docs) {
      final invites = docs
          .map((doc) => SharedSessionInvite.fromDoc(doc: doc, currentUid: uid))
          .toList(growable: false);
      return invites..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _watchInviteDocsForUid(String uid) {
    late final StreamController<
      List<QueryDocumentSnapshot<Map<String, dynamic>>>
    >
    controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sentSubscription;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
    receivedSubscription;
    var sentDocs =
        const <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    var receivedDocs =
        const <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};

    List<QueryDocumentSnapshot<Map<String, dynamic>>> mergedDocs() {
      final merged = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
        ...sentDocs,
        ...receivedDocs,
      };
      return merged.values.toList(growable: false)
        ..sort((a, b) => _createdAtForDoc(b).compareTo(_createdAtForDoc(a)));
    }

    void emit() {
      if (!controller.isClosed) controller.add(mergedDocs());
    }

    controller =
        StreamController<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
          onListen: () {
            sentSubscription = _invites
                .where('senderUid', isEqualTo: uid)
                .snapshots()
                .listen((snapshot) {
                  sentDocs = _docsById(snapshot.docs);
                  emit();
                }, onError: controller.addError);
            receivedSubscription = _invites
                .where('receiverUid', isEqualTo: uid)
                .snapshots()
                .listen((snapshot) {
                  receivedDocs = _docsById(snapshot.docs);
                  emit();
                }, onError: controller.addError);
          },
          onCancel: () async {
            await sentSubscription?.cancel();
            await receivedSubscription?.cancel();
          },
        );
    return controller.stream;
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _getInviteDocsForUid(String uid) async {
    final sentSnapshot = await _invites
        .where('senderUid', isEqualTo: uid)
        .get();
    final receivedSnapshot = await _invites
        .where('receiverUid', isEqualTo: uid)
        .get();
    final merged = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
      ..._docsById(sentSnapshot.docs),
      ..._docsById(receivedSnapshot.docs),
    };
    return merged.values.toList(growable: false)
      ..sort((a, b) => _createdAtForDoc(b).compareTo(_createdAtForDoc(a)));
  }

  Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> _docsById(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    return <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
      for (final doc in docs) doc.id: doc,
    };
  }

  DateTime _createdAtForDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    return (doc.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime(0);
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

  Stream<List<SharedSessionInvite>> watchInvitesWithFriend(String friendUid) {
    final normalizedFriendUid = friendUid.trim();
    if (normalizedFriendUid.isEmpty) {
      return Stream<List<SharedSessionInvite>>.value(
        const <SharedSessionInvite>[],
      );
    }
    return watchInvites().map((invites) {
      return invites
          .where(
            (invite) =>
                invite.senderUid == normalizedFriendUid ||
                invite.receiverUid == normalizedFriendUid,
          )
          .toList(growable: false);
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
    late final StreamController<SharedSessionFocusCount> controller;
    StreamSubscription<SharedSessionFocusCount>? canonicalSub;
    StreamSubscription<SharedSessionFocusCount>? legacySub;
    var latestCanonical = SharedSessionFocusCount.empty;
    var latestLegacy = SharedSessionFocusCount.empty;

    void emit() {
      if (controller.isClosed) return;
      controller.add(
        latestCanonical.participantCount > 0 ? latestCanonical : latestLegacy,
      );
    }

    controller = StreamController<SharedSessionFocusCount>(
      onListen: () {
        canonicalSub =
            _watchCanonicalFocusCountForTask(
              uid: uid,
              taskId: normalizedTaskId,
            ).listen((focusCount) {
              latestCanonical = focusCount;
              emit();
            }, onError: controller.addError);
        legacySub = _watchLegacyFocusCountForTask(normalizedTaskId).listen((
          focusCount,
        ) {
          latestLegacy = focusCount;
          emit();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await canonicalSub?.cancel();
        await legacySub?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<SharedSessionFocusCount> _watchCanonicalFocusCountForTask({
    required String uid,
    required String taskId,
  }) {
    return _sharedSessions
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .asyncMap((snapshot) async {
          for (final doc in snapshot.docs) {
            final data = doc.data();
            final ownerUid = (data['ownerUid'] as String?)?.trim() ?? '';
            final ownerTaskId = (data['ownerTaskId'] as String?)?.trim() ?? '';
            final currentMember = _readSessionMembers(data['members'])[uid];
            final currentMemberTaskId =
                (currentMember?['taskId'] as String?)?.trim() ?? '';
            if ((ownerUid == uid && ownerTaskId == taskId) ||
                currentMemberTaskId == taskId) {
              return _focusCountFromSharedSessionData(
                data: data,
                currentUid: uid,
              );
            }
          }
          return SharedSessionFocusCount.empty;
        });
  }

  Future<SharedSessionFocusCount> _focusCountFromSharedSessionData({
    required Map<String, dynamic> data,
    required String currentUid,
  }) async {
    final members = _readSessionMembers(data['members']);
    final activeParticipantUids = <String>{
      ..._readStringList(data['activeMemberIds']),
      ..._readStringList(data['activeParticipantUids']),
    };
    final participantsByUid = <String, SharedSessionParticipant>{};
    final participantStatusesByUid = <String, SharedSessionParticipantStatus>{};
    for (final entry in members.entries) {
      final uid = entry.key;
      final member = entry.value;
      final rawStatus = (member['status'] as String?)?.trim();
      if (_isHistoricalMemberStatus(rawStatus)) continue;
      final status = SharedSessionParticipantStatusX.fromFirestore(rawStatus);
      participantStatusesByUid[uid] = status;
      _upsertParticipant(
        participantsByUid,
        uid: uid,
        email: (member['email'] as String?)?.trim(),
        displayName: (member['displayName'] as String?)?.trim(),
        skinPackageId: (member['skinPackageId'] as String?)?.trim(),
        avatarState: _readAvatarVisualState(member['avatarState']),
      );
    }
    if (participantsByUid.containsKey(currentUid)) {
      _upsertParticipant(
        participantsByUid,
        uid: currentUid,
        email: _email,
        displayName: _displayName,
        skinPackageId: AppSettingsStore.instance.settings.selectedSkinPackageId
            .trim(),
        avatarState: _currentAvatarVisualState,
      );
    }
    await _hydrateParticipantsFromPublicProfiles(participantsByUid);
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
  }

  Stream<SharedSessionFocusCount> _watchLegacyFocusCountForTask(String taskId) {
    final uid = _uid;
    final normalizedTaskId = taskId.trim();
    if (uid == null || uid.isEmpty || normalizedTaskId.isEmpty) {
      return Stream<SharedSessionFocusCount>.value(
        SharedSessionFocusCount.empty,
      );
    }
    return _watchInviteDocsForUid(uid).asyncMap((docs) async {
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
            avatarState: profile['avatarState'],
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
          skinPackageId: AppSettingsStore
              .instance
              .settings
              .selectedSkinPackageId
              .trim(),
          avatarState: _currentAvatarVisualState,
        );
      }
      await _hydrateParticipantsFromPublicProfiles(participantsByUid);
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

    final existingInviteSnapshot = await _invites
        .where('senderUid', isEqualTo: currentUid)
        .where('taskId', isEqualTo: taskId)
        .get();
    String? existingSharedSessionId;
    for (final doc in existingInviteSnapshot.docs) {
      final id = (doc.data()['sharedSessionId'] as String?)?.trim() ?? '';
      if (id.isEmpty) continue;
      existingSharedSessionId = id;
      break;
    }
    final sharedSessionRef = existingSharedSessionId == null
        ? _sharedSessions.doc()
        : _sharedSessions.doc(existingSharedSessionId);
    final sharedSessionId = sharedSessionRef.id;
    final existingSharedSessionSnapshot = existingSharedSessionId == null
        ? null
        : await sharedSessionRef.get();
    final existingSharedSessionMembers = _readSessionMembers(
      existingSharedSessionSnapshot?.data()?['members'],
    );
    final existingReceiverUids = existingInviteSnapshot.docs
        .map((doc) => doc.data())
        .where((data) => _isActiveInviteStatus(data['status'] as String?))
        .map((data) => (data['receiverUid'] as String?)?.trim() ?? '')
        .where((uid) => uid.isNotEmpty)
        .toSet();
    final existingReceiverStatuses = <String, String>{
      for (final doc in existingInviteSnapshot.docs)
        if (_isActiveInviteStatus(doc.data()['status'] as String?))
          ((doc.data()['receiverUid'] as String?)?.trim() ?? ''):
              (doc.data()['status'] as String?) ??
              SharedSessionInviteStatus.pending.firestoreValue,
    }..remove('');
    final existingReceiverTaskIds = <String, String>{
      for (final doc in existingInviteSnapshot.docs)
        if (_isActiveInviteStatus(doc.data()['status'] as String?) &&
            ((doc.data()['receiverTaskId'] as String?)?.trim().isNotEmpty ??
                false))
          ((doc.data()['receiverUid'] as String?)?.trim() ?? ''):
              (doc.data()['receiverTaskId'] as String).trim(),
    }..remove('');

    final batch = FirebaseFirestore.instance.batch();
    var hasInvite = false;
    final inviteIds = <String>[];
    final participantUids = <String>{currentUid};
    final rosterUids = <String>{
      for (final entry in existingSharedSessionMembers.entries)
        if (!_isHistoricalMemberStatus(
          (entry.value['status'] as String?)?.trim(),
        ))
          entry.key,
      currentUid,
    };
    final senderDisplayName = _displayName;
    final senderSkinPackageId = AppSettingsStore
        .instance
        .settings
        .selectedSkinPackageId
        .trim();
    final sessionParticipantStatuses = <String, String>{
      currentUid: SharedSessionParticipantStatus.joined.firestoreValue,
    };
    final sessionParticipantProfiles = <String, Map<String, String>>{
      currentUid: <String, String>{
        'email': currentEmail,
        if (senderDisplayName != null && senderDisplayName.isNotEmpty)
          'displayName': senderDisplayName,
        if (senderSkinPackageId.isNotEmpty)
          'skinPackageId': senderSkinPackageId,
        'avatarState': _currentAvatarVisualState.name,
      },
    };
    final sharedSessionMembers = <String, Map<String, dynamic>>{
      ...existingSharedSessionMembers,
      currentUid: <String, dynamic>{
        'uid': currentUid,
        'email': currentEmail,
        if (senderDisplayName != null && senderDisplayName.isNotEmpty)
          'displayName': senderDisplayName,
        if (senderSkinPackageId.isNotEmpty)
          'skinPackageId': senderSkinPackageId,
        'avatarState': _currentAvatarVisualState.name,
        'status': SharedSessionParticipantStatus.joined.firestoreValue,
        'taskId': taskId,
      },
    };
    final newInviteTargets = <String, Map<String, String>>{};
    for (final friendUid in uniqueFriendUids) {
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
      final receiverDisplayName = (friendData?['displayName'] as String?)
          ?.trim();
      final receiverSkinPackageId =
          (friendData?['selectedSkinPackageId'] as String?)?.trim();
      participantUids.add(friendUid);
      rosterUids.add(friendUid);
      sessionParticipantStatuses[friendUid] =
          existingReceiverStatuses[friendUid] ==
              SharedSessionInviteStatus.accepted.firestoreValue
          ? SharedSessionParticipantStatus.joined.firestoreValue
          : SharedSessionParticipantStatus.pending.firestoreValue;
      sessionParticipantProfiles[friendUid] = <String, String>{
        'email': receiverEmail,
        if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
          'displayName': receiverDisplayName,
        if (receiverSkinPackageId != null && receiverSkinPackageId.isNotEmpty)
          'skinPackageId': receiverSkinPackageId,
      };
      sharedSessionMembers[friendUid] = <String, dynamic>{
        'uid': friendUid,
        'email': receiverEmail,
        if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
          'displayName': receiverDisplayName,
        if (receiverSkinPackageId != null && receiverSkinPackageId.isNotEmpty)
          'skinPackageId': receiverSkinPackageId,
        'status':
            existingReceiverStatuses[friendUid] ==
                SharedSessionInviteStatus.accepted.firestoreValue
            ? SharedSessionParticipantStatus.joined.firestoreValue
            : SharedSessionParticipantStatus.pending.firestoreValue,
        if ((existingReceiverTaskIds[friendUid]?.isNotEmpty ?? false))
          'taskId': existingReceiverTaskIds[friendUid],
      };
      if (existingReceiverUids.contains(friendUid)) continue;
      newInviteTargets[friendUid] = <String, String>{
        'email': receiverEmail,
        if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
          'displayName': receiverDisplayName,
        if (receiverSkinPackageId != null && receiverSkinPackageId.isNotEmpty)
          'skinPackageId': receiverSkinPackageId,
      };
    }

    if (participantUids.length <= 1) return;
    final sharedTaskPayload = <String, dynamic>{
      'taskTitle': draft.title.trim(),
      'taskDescription': draft.description.trim(),
      'scheduledStartAt': Timestamp.fromDate(draft.startAt),
      'scheduledEndAt': Timestamp.fromDate(draft.endAt),
      'workTimeSeconds': draft.workTimeSeconds,
      'workTimeMinutes': draft.workTimeMinutes,
      'categoryId': draft.categoryId,
      'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
      'deadlineAt': draft.deadlineAt == null
          ? null
          : Timestamp.fromDate(draft.deadlineAt!),
      'canInviteeEdit': draft.sharedSessionInviteeCanEdit,
      'sharedTaskUpdatedAt': FieldValue.serverTimestamp(),
      'sharedTaskUpdatedByUid': currentUid,
    };
    final sessionPayload = <String, dynamic>{
      'sessionParticipantIds': participantUids.toList(growable: false)..sort(),
      'sessionParticipantStatuses': sessionParticipantStatuses,
      'sessionParticipantProfiles': sessionParticipantProfiles,
      'sharedSessionId': sharedSessionId,
      ...sharedTaskPayload,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    batch.set(sharedSessionRef, {
      'ownerUid': currentUid,
      'ownerTaskId': taskId,
      'title': draft.title.trim(),
      'description': draft.description.trim(),
      'startAt': Timestamp.fromDate(draft.startAt),
      'endAt': Timestamp.fromDate(draft.endAt),
      'workTimeSeconds': draft.workTimeSeconds,
      'workTimeMinutes': draft.workTimeMinutes,
      'categoryId': draft.categoryId,
      'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
      'deadlineAt': draft.deadlineAt == null
          ? null
          : Timestamp.fromDate(draft.deadlineAt!),
      'canInviteeEdit': draft.sharedSessionInviteeCanEdit,
      'memberIds': rosterUids.toList(growable: false)..sort(),
      'members': sharedSessionMembers,
      if (existingSharedSessionId == null)
        'createdAt': FieldValue.serverTimestamp(),
      'sharedTaskUpdatedAt': FieldValue.serverTimestamp(),
      'sharedTaskUpdatedByUid': currentUid,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    for (final doc in existingInviteSnapshot.docs) {
      final data = doc.data();
      if (!_isActiveInviteStatus(data['status'] as String?)) continue;
      batch.set(doc.reference, sessionPayload, SetOptions(merge: true));
    }

    for (final entry in newInviteTargets.entries) {
      final friendUid = entry.key;
      final receiverProfile = entry.value;
      final receiverEmail = receiverProfile['email'] ?? 'FocusBloom user';
      final receiverDisplayName = receiverProfile['displayName'];
      final receiverSkinPackageId = receiverProfile['skinPackageId'];
      final inviteRef = _invites.doc();
      inviteIds.add(inviteRef.id);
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
        'sharedSessionId': sharedSessionId,
        'taskTitle': draft.title.trim(),
        'taskDescription': draft.description.trim(),
        'workTimeSeconds': draft.workTimeSeconds,
        'workTimeMinutes': draft.workTimeMinutes,
        'categoryId': draft.categoryId,
        'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
        'deadlineAt': draft.deadlineAt == null
            ? null
            : Timestamp.fromDate(draft.deadlineAt!),
        'canInviteeEdit': draft.sharedSessionInviteeCanEdit,
        'scheduledStartAt': Timestamp.fromDate(draft.startAt),
        'scheduledEndAt': Timestamp.fromDate(draft.endAt),
        'status': SharedSessionInviteStatus.pending.firestoreValue,
        'participantIds': <String>[currentUid, friendUid],
        'participantStatuses': <String, String>{
          currentUid: SharedSessionParticipantStatus.joined.firestoreValue,
          friendUid: SharedSessionParticipantStatus.pending.firestoreValue,
        },
        'participantProfiles': <String, Map<String, String>>{
          currentUid: <String, String>{
            'email': currentEmail,
            if (senderDisplayName != null && senderDisplayName.isNotEmpty)
              'displayName': senderDisplayName,
            if (senderSkinPackageId.isNotEmpty)
              'skinPackageId': senderSkinPackageId,
            'avatarState': _currentAvatarVisualState.name,
          },
          friendUid: <String, String>{
            'email': receiverEmail,
            if (receiverDisplayName != null && receiverDisplayName.isNotEmpty)
              'displayName': receiverDisplayName,
            if (receiverSkinPackageId != null &&
                receiverSkinPackageId.isNotEmpty)
              'skinPackageId': receiverSkinPackageId,
          },
        },
        ...sessionPayload,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      hasInvite = true;
    }
    if (!hasInvite && existingInviteSnapshot.docs.isEmpty) return;
    batch.set(
      _users.doc(currentUid).collection('tasks').doc(taskId),
      {
        'sharedSessionOwnerUid': currentUid,
        'sharedSessionId': sharedSessionId,
        'sharedSessionCanEdit': true,
        'sharedSessionParticipantUids': FieldValue.arrayUnion(
          participantUids.toList(growable: false),
        ),
        'sharedSessionInviteIds': FieldValue.arrayUnion(inviteIds),
        'focusModeDefaultEnabled': draft.focusModeDefaultEnabled,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  Future<SharedSessionInviteSelection> getOutgoingInviteSelectionForTask(
    String taskId, {
    String? sharedSessionId,
    String? sharedSessionInviteId,
    String? sharedSessionOwnerUid,
    String? sharedSessionOriginalTaskId,
  }) async {
    final normalizedTaskId = taskId.trim();
    if (normalizedTaskId.isEmpty) {
      return const SharedSessionInviteSelection(
        friendUids: <String>[],
        pendingFriendUids: <String>[],
        inviteeCanEdit: false,
      );
    }
    final currentUid = _requireUid();
    final canonicalSelection = await _selectionFromSharedSessionId(
      sharedSessionId,
      currentUid: currentUid,
    );
    if (canonicalSelection != null) return canonicalSelection;
    final deterministicSelection = await _selectionFromSharedSessionId(
      _deterministicSharedSessionId(
        currentUid: currentUid,
        taskId: normalizedTaskId,
        ownerUid: sharedSessionOwnerUid,
        originalTaskId: sharedSessionOriginalTaskId,
      ),
      currentUid: currentUid,
    );
    if (deterministicSelection != null) return deterministicSelection;

    final inviteDocsById = <String, _SharedInviteData>{
      for (final doc in await _getInviteDocsForUid(currentUid))
        doc.id: _SharedInviteData(id: doc.id, data: doc.data()),
    };
    final normalizedInviteId = sharedSessionInviteId?.trim();
    final directInviteSnapshot =
        normalizedInviteId == null || normalizedInviteId.isEmpty
        ? null
        : await _invites.doc(normalizedInviteId).get();
    final directInviteData = directInviteSnapshot?.data();
    if (directInviteSnapshot != null &&
        directInviteSnapshot.exists &&
        directInviteData != null &&
        ((directInviteData['senderUid'] as String?)?.trim() == currentUid ||
            (directInviteData['receiverUid'] as String?)?.trim() ==
                currentUid)) {
      inviteDocsById[directInviteSnapshot.id] = _SharedInviteData(
        id: directInviteSnapshot.id,
        data: directInviteData,
      );
      final directSharedSessionSelection = await _selectionFromSharedSessionId(
        directInviteData['sharedSessionId'] as String?,
        currentUid: currentUid,
      );
      if (directSharedSessionSelection != null) {
        return directSharedSessionSelection;
      }
    }
    final inviteDocs = inviteDocsById.values.toList(growable: false);
    final matchingSessionKeys = <String>{};
    final friendUids = <String>{};
    final pendingFriendUids = <String>{};
    final partnersByUid = <String, TaskDraftSharedPartner>{};
    var inviteeCanEdit = false;

    void addPartner(String uid, {String? email, String? displayName}) {
      final normalizedUid = uid.trim();
      if (normalizedUid.isEmpty || normalizedUid == currentUid) return;
      final normalizedEmail = email?.trim();
      final normalizedName = displayName?.trim();
      partnersByUid[normalizedUid] = TaskDraftSharedPartner(
        uid: normalizedUid,
        email: normalizedEmail == null || normalizedEmail.isEmpty
            ? 'FocusBloom user'
            : normalizedEmail,
        displayName: normalizedName == null || normalizedName.isEmpty
            ? null
            : normalizedName,
      );
    }

    for (final doc in inviteDocs) {
      final data = doc.data;
      if (!_isActiveInviteStatus(data['status'] as String?)) continue;
      final status = data['status'] as String?;
      final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
      final receiverTaskId = (data['receiverTaskId'] as String?)?.trim() ?? '';
      final matchesDirectInvite =
          normalizedInviteId != null &&
          normalizedInviteId.isNotEmpty &&
          doc.id == normalizedInviteId;
      final matchesOwnerTask =
          senderUid == currentUid && ownerTaskId == normalizedTaskId;
      final matchesReceiverTask =
          status == SharedSessionInviteStatus.accepted.firestoreValue &&
          receiverUid == currentUid &&
          receiverTaskId == normalizedTaskId;
      if (!matchesDirectInvite && !matchesOwnerTask && !matchesReceiverTask) {
        continue;
      }
      matchingSessionKeys.add(_sessionKey(senderUid, ownerTaskId));
      inviteeCanEdit = inviteeCanEdit || data['canInviteeEdit'] == true;
    }
    if (matchingSessionKeys.isNotEmpty) {
      for (final doc in inviteDocs) {
        final data = doc.data;
        if (!_isActiveInviteStatus(data['status'] as String?)) continue;
        final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
        final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
        final ownerTaskId = (data['taskId'] as String?)?.trim() ?? '';
        if (!matchingSessionKeys.contains(
          _sessionKey(senderUid, ownerTaskId),
        )) {
          continue;
        }
        final sessionParticipantIds = _readStringList(
          data['sessionParticipantIds'],
        );
        if (sessionParticipantIds.isNotEmpty) {
          final sessionProfiles = _readParticipantProfiles(
            data['sessionParticipantProfiles'],
          );
          final sessionStatuses = _readParticipantStatuses(
            data['sessionParticipantStatuses'],
          );
          for (final participantUid in sessionParticipantIds) {
            if (participantUid == currentUid) continue;
            friendUids.add(participantUid);
            if (sessionStatuses[participantUid] ==
                SharedSessionParticipantStatus.pending) {
              pendingFriendUids.add(participantUid);
            }
            final profile = sessionProfiles[participantUid];
            addPartner(
              participantUid,
              email: profile?['email'],
              displayName: profile?['displayName'],
            );
          }
          inviteeCanEdit = inviteeCanEdit || data['canInviteeEdit'] == true;
          continue;
        }

        if (senderUid.isNotEmpty && senderUid != currentUid) {
          friendUids.add(senderUid);
          addPartner(
            senderUid,
            email: (data['senderEmail'] as String?)?.trim(),
            displayName: (data['senderDisplayName'] as String?)?.trim(),
          );
        }
        if (receiverUid.isNotEmpty && receiverUid != currentUid) {
          friendUids.add(receiverUid);
          if (data['status'] ==
              SharedSessionInviteStatus.pending.firestoreValue) {
            pendingFriendUids.add(receiverUid);
          }
          addPartner(
            receiverUid,
            email: (data['receiverEmail'] as String?)?.trim(),
            displayName: (data['receiverDisplayName'] as String?)?.trim(),
          );
        }
        for (final participantUid in _readStringList(data['participantIds'])) {
          if (participantUid != currentUid) friendUids.add(participantUid);
        }
        inviteeCanEdit = inviteeCanEdit || data['canInviteeEdit'] == true;
      }
    }
    return SharedSessionInviteSelection(
      friendUids: friendUids.toList(growable: false)..sort(),
      pendingFriendUids: pendingFriendUids.toList(growable: false)..sort(),
      partners: partnersByUid.values.toList(growable: false)
        ..sort(
          (a, b) => a.displayLabel.toLowerCase().compareTo(
            b.displayLabel.toLowerCase(),
          ),
        ),
      inviteeCanEdit: inviteeCanEdit,
    );
  }

  String? _deterministicSharedSessionId({
    required String currentUid,
    required String taskId,
    String? ownerUid,
    String? originalTaskId,
  }) {
    final normalizedOwnerUid = ownerUid?.trim();
    final normalizedOriginalTaskId = originalTaskId?.trim();
    if (normalizedOwnerUid != null &&
        normalizedOwnerUid.isNotEmpty &&
        normalizedOriginalTaskId != null &&
        normalizedOriginalTaskId.isNotEmpty) {
      return '${normalizedOwnerUid}_$normalizedOriginalTaskId';
    }
    return '${currentUid}_$taskId';
  }

  Future<SharedSessionInviteSelection?> _selectionFromSharedSessionId(
    String? sharedSessionId, {
    required String currentUid,
  }) async {
    final normalizedSessionId = sharedSessionId?.trim();
    if (normalizedSessionId == null || normalizedSessionId.isEmpty) {
      return null;
    }
    final snapshot = await _sharedSessions.doc(normalizedSessionId).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    final memberIds = _readStringList(data['memberIds']);
    final ownerUid = (data['ownerUid'] as String?)?.trim() ?? '';
    if (ownerUid != currentUid && !memberIds.contains(currentUid)) {
      return null;
    }

    final members = _readSessionMembers(data['members']);
    final friendUids = <String>{};
    final pendingFriendUids = <String>{};
    final partners = <TaskDraftSharedPartner>[];
    for (final entry in members.entries) {
      final uid = entry.key.trim();
      if (uid.isEmpty || uid == currentUid) continue;
      final member = entry.value;
      final status = (member['status'] as String?)?.trim() ?? '';
      final isHistoricalOnly = _isHistoricalMemberStatus(status);
      if (!isHistoricalOnly) friendUids.add(uid);
      if (status == SharedSessionParticipantStatus.pending.firestoreValue) {
        pendingFriendUids.add(uid);
      }
      final email = (member['email'] as String?)?.trim();
      final displayName = (member['displayName'] as String?)?.trim();
      partners.add(
        TaskDraftSharedPartner(
          uid: uid,
          email: email == null || email.isEmpty ? 'FocusBloom user' : email,
          displayName: displayName == null || displayName.isEmpty
              ? null
              : displayName,
          status: status.isEmpty ? null : status,
        ),
      );
    }

    return SharedSessionInviteSelection(
      friendUids: friendUids.toList(growable: false)..sort(),
      pendingFriendUids: pendingFriendUids.toList(growable: false)..sort(),
      partners: partners
        ..sort(
          (a, b) => a.displayLabel.toLowerCase().compareTo(
            b.displayLabel.toLowerCase(),
          ),
        ),
      inviteeCanEdit: data['canInviteeEdit'] == true,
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
    await _removeSharedSessionMembersForTask(
      taskId: normalizedTaskId,
      draft: draft,
    );
  }

  Future<void> _removeSharedSessionMembersForTask({
    required String taskId,
    required TaskDraft draft,
  }) async {
    final currentUid = _requireUid();
    final removedUids = draft.sharedPartners
        .where((partner) => partner.status == 'willRemove')
        .map((partner) => partner.uid.trim())
        .where((uid) => uid.isNotEmpty && uid != currentUid)
        .toSet()
        .toList(growable: false);
    if (removedUids.isEmpty) return;

    final existingInviteSnapshot = await _invites
        .where('senderUid', isEqualTo: currentUid)
        .where('taskId', isEqualTo: taskId)
        .get();
    String? sharedSessionId;
    for (final doc in existingInviteSnapshot.docs) {
      final id = (doc.data()['sharedSessionId'] as String?)?.trim() ?? '';
      if (id.isEmpty) continue;
      sharedSessionId = id;
      break;
    }
    if (sharedSessionId == null || sharedSessionId.isEmpty) {
      final sessionSnapshot = await _sharedSessions
          .where('ownerUid', isEqualTo: currentUid)
          .where('ownerTaskId', isEqualTo: taskId)
          .limit(1)
          .get();
      if (sessionSnapshot.docs.isNotEmpty) {
        sharedSessionId = sessionSnapshot.docs.first.id;
      }
    }
    if (sharedSessionId == null || sharedSessionId.isEmpty) return;

    final sharedSessionRef = _sharedSessions.doc(sharedSessionId);
    final sharedSessionSnapshot = await sharedSessionRef.get();
    final sharedSessionData = sharedSessionSnapshot.data();
    if (!sharedSessionSnapshot.exists || sharedSessionData == null) return;
    if ((sharedSessionData['ownerUid'] as String?)?.trim() != currentUid) {
      throw const SharedSessionInviteException(
        'Only the task owner can remove shared partners.',
      );
    }

    final now = FieldValue.serverTimestamp();
    final batch = FirebaseFirestore.instance.batch();
    final members = _readSessionMembers(sharedSessionData['members']);
    final memberUpdates = <String, Map<String, dynamic>>{};
    for (final uid in removedUids) {
      final existingMember = members[uid] ?? const <String, dynamic>{};
      memberUpdates[uid] = <String, dynamic>{
        'uid': uid,
        if (existingMember['email'] != null) 'email': existingMember['email'],
        if (existingMember['displayName'] != null)
          'displayName': existingMember['displayName'],
        if (existingMember['skinPackageId'] != null)
          'skinPackageId': existingMember['skinPackageId'],
        if (existingMember['avatarState'] != null)
          'avatarState': existingMember['avatarState'],
        if (existingMember['taskId'] != null)
          'taskId': existingMember['taskId'],
        if (existingMember['inviteId'] != null)
          'inviteId': existingMember['inviteId'],
        'status': 'removed',
        'taskStatus': 'removed',
        'removedAt': now,
        'removedByUid': currentUid,
        'updatedAt': now,
      };
    }
    batch.set(sharedSessionRef, {
      'memberIds': FieldValue.arrayRemove(removedUids),
      'activeMemberIds': FieldValue.arrayRemove(removedUids),
      'activeParticipantUids': FieldValue.arrayRemove(removedUids),
      'sessionParticipantIds': FieldValue.arrayRemove(removedUids),
      'members': memberUpdates,
      'updatedAt': now,
    }, SetOptions(merge: true));

    for (final doc in existingInviteSnapshot.docs) {
      final data = doc.data();
      final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
      if (!removedUids.contains(receiverUid)) continue;
      if (!_isActiveInviteStatus(data['status'] as String?)) continue;
      batch.set(doc.reference, {
        'status': SharedSessionInviteStatus.canceled.firestoreValue,
        'participantStatuses': <String, String>{
          receiverUid: SharedSessionParticipantStatus.left.firestoreValue,
        },
        'sessionParticipantStatuses': <String, String>{
          receiverUid: SharedSessionParticipantStatus.left.firestoreValue,
        },
        'canceledAt': now,
        'removedAt': now,
        'removedByUid': currentUid,
        'updatedAt': now,
      }, SetOptions(merge: true));
    }
    await batch.commit();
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
      final sharedSessionId = (data['sharedSessionId'] as String?)?.trim();
      final taskRef = _users.doc(currentUid).collection('tasks').doc();
      createdTaskId = taskRef.id;
      createdDraft = TaskDraft(
        title: title,
        description: description,
        startAt: startAt,
        endAt: endAt,
        workTimeSeconds: workTimeSeconds,
        categoryId: kDefaultCategoryId,
        focusModeDefaultEnabled: data['focusModeDefaultEnabled'] == true,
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
        'focusModeDefaultEnabled': data['focusModeDefaultEnabled'] == true,
        'deadlineAt': deadlineAt == null
            ? null
            : Timestamp.fromDate(deadlineAt),
        'completed': false,
        'completedAt': null,
        'sharedSessionInviteId': inviteId,
        if (sharedSessionId != null && sharedSessionId.isNotEmpty)
          'sharedSessionId': sharedSessionId,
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
      if (sharedSessionId != null && sharedSessionId.isNotEmpty) {
        transaction.set(_sharedSessions.doc(sharedSessionId), {
          'memberIds': FieldValue.arrayUnion(<String>[currentUid]),
          'members': {
            currentUid: {
              'uid': currentUid,
              'email':
                  (data['receiverEmail'] as String?)?.trim() ??
                  'FocusBloom user',
              if (((data['receiverDisplayName'] as String?)
                      ?.trim()
                      .isNotEmpty ??
                  false))
                'displayName': (data['receiverDisplayName'] as String).trim(),
              'status': SharedSessionParticipantStatus.joined.firestoreValue,
              'taskId': taskRef.id,
              'inviteId': inviteId,
            },
          },
          'updatedAt': now,
        }, SetOptions(merge: true));
      }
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
            focusModeDefaultEnabled: false,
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
      final sharedSessionId =
          ((data['sharedSessionId'] as String?)?.trim().isNotEmpty ?? false)
          ? (data['sharedSessionId'] as String).trim()
          : _deterministicSharedSessionId(
              currentUid: currentUid,
              taskId: '',
              ownerUid: data['senderUid'] as String?,
              originalTaskId: data['taskId'] as String?,
            );
      transaction.set(inviteRef, {
        'status': next.firestoreValue,
        if (sharedSessionId != null && sharedSessionId.isNotEmpty)
          'sharedSessionId': sharedSessionId,
        'updatedAt': FieldValue.serverTimestamp(),
        if (next == SharedSessionInviteStatus.accepted)
          'acceptedAt': FieldValue.serverTimestamp(),
        if (next == SharedSessionInviteStatus.rejected)
          'rejectedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (sharedSessionId != null && sharedSessionId.isNotEmpty) {
        final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
        transaction.set(_sharedSessions.doc(sharedSessionId), {
          'ownerUid': senderUid,
          'ownerTaskId': (data['taskId'] as String?)?.trim() ?? '',
          'title': ((data['taskTitle'] as String?)?.trim().isNotEmpty ?? false)
              ? (data['taskTitle'] as String).trim()
              : 'Shared session',
          'description': (data['taskDescription'] as String?)?.trim() ?? '',
          'startAt': data['scheduledStartAt'],
          'endAt': data['scheduledEndAt'],
          'workTimeSeconds': data['workTimeSeconds'],
          'workTimeMinutes': data['workTimeMinutes'],
          'categoryId': data['categoryId'],
          'focusModeDefaultEnabled': data['focusModeDefaultEnabled'] == true,
          'deadlineAt': data['deadlineAt'],
          'canInviteeEdit': data['canInviteeEdit'] == true,
          'memberIds': FieldValue.arrayUnion(<String>[
            if (senderUid.isNotEmpty) senderUid,
            currentUid,
          ]),
          'members': {
            if (senderUid.isNotEmpty)
              senderUid: {
                'uid': senderUid,
                'email':
                    (data['senderEmail'] as String?)?.trim() ??
                    'FocusBloom user',
                if (((data['senderDisplayName'] as String?)
                        ?.trim()
                        .isNotEmpty ??
                    false))
                  'displayName': (data['senderDisplayName'] as String).trim(),
                'status': SharedSessionParticipantStatus.joined.firestoreValue,
                'taskId': (data['taskId'] as String?)?.trim() ?? '',
              },
            currentUid: {
              'uid': currentUid,
              'email':
                  (data['receiverEmail'] as String?)?.trim() ??
                  'FocusBloom user',
              if (((data['receiverDisplayName'] as String?)
                      ?.trim()
                      .isNotEmpty ??
                  false))
                'displayName': (data['receiverDisplayName'] as String).trim(),
              'status': SharedSessionParticipantStatus.declined.firestoreValue,
              'inviteId': inviteId,
            },
          },
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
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

  bool _isHistoricalMemberStatus(String? status) {
    return status == SharedSessionParticipantStatus.declined.firestoreValue ||
        status == SharedSessionParticipantStatus.left.firestoreValue ||
        status == SharedSessionInviteStatus.rejected.firestoreValue ||
        status == SharedSessionInviteStatus.canceled.firestoreValue ||
        status == 'removed' ||
        status == 'deleted';
  }

  bool _isVisibleParticipantStatus(String? status) {
    return status == SharedSessionInviteStatus.pending.firestoreValue ||
        status == SharedSessionInviteStatus.accepted.firestoreValue;
  }

  String _sessionKey(String senderUid, String ownerTaskId) {
    return '${senderUid.trim()}::${ownerTaskId.trim()}';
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

  Map<String, Map<String, dynamic>> _readParticipantProfiles(dynamic value) {
    if (value is! Map) return const <String, Map<String, dynamic>>{};
    final profiles = <String, Map<String, dynamic>>{};
    for (final entry in value.entries) {
      final uid = entry.key is String ? (entry.key as String).trim() : '';
      final profile = entry.value;
      if (uid.isEmpty || profile is! Map) continue;
      profiles[uid] = <String, dynamic>{
        'email': profile['email'] is String
            ? (profile['email'] as String).trim()
            : null,
        'displayName': profile['displayName'] is String
            ? (profile['displayName'] as String).trim()
            : null,
        'skinPackageId': profile['skinPackageId'] is String
            ? (profile['skinPackageId'] as String).trim()
            : null,
        'avatarState': _readAvatarVisualState(profile['avatarState']),
      };
    }
    return profiles;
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

  void _upsertParticipant(
    Map<String, SharedSessionParticipant> participantsByUid, {
    required String uid,
    String? email,
    String? displayName,
    String? skinPackageId,
    AvatarVisualState? avatarState,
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
        avatarState: avatarState,
      );
      return;
    }
    final nextName = _preferredParticipantName(
      existing: existing,
      candidateName: name,
      candidateDisplayName: normalizedDisplayName,
      candidateEmail: normalizedEmail,
    );
    participantsByUid[normalizedUid] = existing.copyWith(
      name: nextName,
      email:
          existing.email ??
          (normalizedEmail?.isEmpty == true ? null : normalizedEmail),
      skinPackageId:
          existing.skinPackageId ??
          (normalizedSkinPackageId?.isEmpty == true
              ? null
              : normalizedSkinPackageId),
      avatarState: avatarState,
    );
  }

  Future<void> _hydrateParticipantsFromPublicProfiles(
    Map<String, SharedSessionParticipant> participantsByUid,
  ) async {
    for (final entry in participantsByUid.entries.toList(growable: false)) {
      final participant = entry.value;
      final needsProfile =
          participant.avatarState == null ||
          participant.skinPackageId == null ||
          participant.name == 'FocusBloom user' ||
          participant.name == participant.email;
      if (!needsProfile) continue;
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('publicUserProfiles')
            .doc(participant.uid)
            .get();
        final data = snapshot.data();
        if (data == null) continue;
        _upsertParticipant(
          participantsByUid,
          uid: participant.uid,
          email: (data['email'] as String?)?.trim(),
          displayName: (data['displayName'] as String?)?.trim(),
          skinPackageId: (data['selectedSkinPackageId'] as String?)?.trim(),
          avatarState: _readAvatarVisualState(data['avatarState']),
        );
      } on FirebaseException {
        continue;
      }
    }
  }

  AvatarVisualState? _readAvatarVisualState(dynamic value) {
    final text = value is String ? value.trim() : '';
    if (text.isEmpty) return null;
    for (final state in AvatarVisualState.values) {
      if (state.name == text) return state;
    }
    return null;
  }

  AvatarVisualState get _currentAvatarVisualState {
    final mood = AvatarStateStore.instance.mood;
    if (mood == AvatarMood.idle &&
        AppLifeStore.instance.life <
            LifeMomentumCalculator.sadAvatarLifeThreshold) {
      return AvatarVisualState.sad;
    }
    return switch (mood) {
      AvatarMood.idle => AvatarVisualState.idle,
      AvatarMood.focused => AvatarVisualState.focused,
      AvatarMood.happy => AvatarVisualState.celebrating,
      AvatarMood.sad => AvatarVisualState.sad,
    };
  }

  String _preferredParticipantName({
    required SharedSessionParticipant existing,
    required String candidateName,
    required String? candidateDisplayName,
    required String? candidateEmail,
  }) {
    final existingName = existing.name.trim();
    final displayName = candidateDisplayName?.trim();
    final email = candidateEmail?.trim();
    if (displayName == null || displayName.isEmpty) {
      return existingName.isEmpty ? candidateName : existingName;
    }
    if (existingName.isEmpty ||
        existingName == 'FocusBloom user' ||
        existingName == existing.email ||
        (email != null && existingName.toLowerCase() == email.toLowerCase())) {
      return displayName;
    }
    return existingName;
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
