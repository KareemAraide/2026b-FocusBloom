import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';

enum SharedSessionInviteDirection { incoming, outgoing }

enum SharedSessionInviteStatus { pending, accepted, rejected, canceled }

extension SharedSessionInviteStatusX on SharedSessionInviteStatus {
  String get firestoreValue => switch (this) {
    SharedSessionInviteStatus.pending => 'pending',
    SharedSessionInviteStatus.accepted => 'accepted',
    SharedSessionInviteStatus.rejected => 'rejected',
    SharedSessionInviteStatus.canceled => 'canceled',
  };

  String get label => switch (this) {
    SharedSessionInviteStatus.pending => 'Pending',
    SharedSessionInviteStatus.accepted => 'Accepted',
    SharedSessionInviteStatus.rejected => 'Rejected',
    SharedSessionInviteStatus.canceled => 'Canceled',
  };

  static SharedSessionInviteStatus fromFirestore(String? value) {
    return switch (value) {
      'accepted' => SharedSessionInviteStatus.accepted,
      'rejected' => SharedSessionInviteStatus.rejected,
      'canceled' => SharedSessionInviteStatus.canceled,
      _ => SharedSessionInviteStatus.pending,
    };
  }
}

enum SharedSessionParticipantStatus {
  pending,
  joined,
  focusing,
  finished,
  declined,
  left,
}

extension SharedSessionParticipantStatusX on SharedSessionParticipantStatus {
  String get firestoreValue => switch (this) {
    SharedSessionParticipantStatus.pending => 'pending',
    SharedSessionParticipantStatus.joined => 'joined',
    SharedSessionParticipantStatus.focusing => 'focusing',
    SharedSessionParticipantStatus.finished => 'finished',
    SharedSessionParticipantStatus.declined => 'declined',
    SharedSessionParticipantStatus.left => 'left',
  };

  String get label => switch (this) {
    SharedSessionParticipantStatus.pending => 'Pending',
    SharedSessionParticipantStatus.joined => 'Joined',
    SharedSessionParticipantStatus.focusing => 'Focusing',
    SharedSessionParticipantStatus.finished => 'Finished',
    SharedSessionParticipantStatus.declined => 'Declined',
    SharedSessionParticipantStatus.left => 'Left',
  };

  static SharedSessionParticipantStatus fromFirestore(String? value) {
    return switch (value) {
      'pending' => SharedSessionParticipantStatus.pending,
      'joined' || 'waiting' => SharedSessionParticipantStatus.joined,
      'focusing' || 'started' => SharedSessionParticipantStatus.focusing,
      'finished' => SharedSessionParticipantStatus.finished,
      'declined' || 'rejected' => SharedSessionParticipantStatus.declined,
      'left' => SharedSessionParticipantStatus.left,
      _ => SharedSessionParticipantStatus.joined,
    };
  }
}

class SharedSessionParticipant {
  const SharedSessionParticipant({
    required this.uid,
    required this.name,
    this.email,
    this.skinPackageId,
    this.avatarState,
    this.status = SharedSessionParticipantStatus.joined,
  });

  final String uid;
  final String name;
  final String? email;
  final String? skinPackageId;
  final AvatarVisualState? avatarState;
  final SharedSessionParticipantStatus status;

  SharedSessionParticipant copyWith({
    String? name,
    String? email,
    String? skinPackageId,
    AvatarVisualState? avatarState,
    SharedSessionParticipantStatus? status,
  }) {
    return SharedSessionParticipant(
      uid: uid,
      name: name ?? this.name,
      email: email ?? this.email,
      skinPackageId: skinPackageId ?? this.skinPackageId,
      avatarState: avatarState ?? this.avatarState,
      status: status ?? this.status,
    );
  }
}

class SharedSessionInvite {
  const SharedSessionInvite({
    required this.id,
    required this.direction,
    required this.status,
    required this.senderUid,
    required this.senderEmail,
    required this.receiverUid,
    required this.receiverEmail,
    required this.taskId,
    required this.taskTitle,
    required this.taskDescription,
    required this.workTimeSeconds,
    required this.categoryId,
    required this.canInviteeEdit,
    required this.scheduledStartAt,
    required this.scheduledEndAt,
    this.deadlineAt,
    this.receiverTaskId,
    this.activeParticipantUids = const <String>[],
    this.lastActivityText,
    required this.createdAt,
  });

  final String id;
  final SharedSessionInviteDirection direction;
  final SharedSessionInviteStatus status;
  final String senderUid;
  final String senderEmail;
  final String receiverUid;
  final String receiverEmail;
  final String taskId;
  final String taskTitle;
  final String taskDescription;
  final int workTimeSeconds;
  final String categoryId;
  final bool canInviteeEdit;
  final DateTime scheduledStartAt;
  final DateTime scheduledEndAt;
  final DateTime? deadlineAt;
  final String? receiverTaskId;
  final List<String> activeParticipantUids;
  final String? lastActivityText;
  final DateTime createdAt;

  String otherEmail(String currentUid) {
    return receiverUid == currentUid ? senderEmail : receiverEmail;
  }

  factory SharedSessionInvite.fromDoc({
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    required String currentUid,
  }) {
    final data = doc.data();
    final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
    final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
    return SharedSessionInvite(
      id: doc.id,
      direction: receiverUid == currentUid
          ? SharedSessionInviteDirection.incoming
          : SharedSessionInviteDirection.outgoing,
      status: SharedSessionInviteStatusX.fromFirestore(
        data['status'] as String?,
      ),
      senderUid: senderUid,
      senderEmail:
          (data['senderEmail'] as String?)?.trim() ?? 'FocusBloom user',
      receiverUid: receiverUid,
      receiverEmail:
          (data['receiverEmail'] as String?)?.trim() ?? 'FocusBloom user',
      taskId: (data['taskId'] as String?)?.trim() ?? '',
      taskTitle: (data['taskTitle'] as String?)?.trim() ?? 'Shared session',
      taskDescription: (data['taskDescription'] as String?)?.trim() ?? '',
      workTimeSeconds: data['workTimeSeconds'] is num
          ? (data['workTimeSeconds'] as num).toInt()
          : _fallbackWorkSeconds(
              data['scheduledStartAt'] as Timestamp?,
              data['scheduledEndAt'] as Timestamp?,
            ),
      categoryId: (data['categoryId'] as String?)?.trim() ?? '',
      canInviteeEdit: data['canInviteeEdit'] == true,
      scheduledStartAt:
          (data['scheduledStartAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      scheduledEndAt:
          (data['scheduledEndAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      deadlineAt: (data['deadlineAt'] as Timestamp?)?.toDate(),
      receiverTaskId:
          ((data['receiverTaskId'] as String?)?.trim().isNotEmpty ?? false)
          ? (data['receiverTaskId'] as String).trim()
          : null,
      activeParticipantUids:
          (data['activeParticipantUids'] as List<dynamic>?)
              ?.whereType<String>()
              .map((uid) => uid.trim())
              .where((uid) => uid.isNotEmpty)
              .toList(growable: false) ??
          const <String>[],
      lastActivityText:
          ((data['lastActivityText'] as String?)?.trim().isNotEmpty ?? false)
          ? (data['lastActivityText'] as String).trim()
          : null,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  static int _fallbackWorkSeconds(Timestamp? start, Timestamp? end) {
    final startAt = start?.toDate();
    final endAt = end?.toDate();
    if (startAt == null || endAt == null) return 30 * 60;
    return endAt.difference(startAt).inSeconds.clamp(1, 24 * 60 * 60);
  }
}

class SharedSessionFocusCount {
  const SharedSessionFocusCount({
    required this.focusingCount,
    required this.participantCount,
    this.participants = const <SharedSessionParticipant>[],
  });

  static const empty = SharedSessionFocusCount(
    focusingCount: 0,
    participantCount: 0,
  );

  final int focusingCount;
  final int participantCount;
  final List<SharedSessionParticipant> participants;

  bool get hasSharedParticipants => participantCount > 1;
}
