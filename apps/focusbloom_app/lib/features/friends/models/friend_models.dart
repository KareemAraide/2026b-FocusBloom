import 'package:cloud_firestore/cloud_firestore.dart';

String normalizeFriendEmail(String value) => value.trim().toLowerCase();

enum FriendRelationshipStatus {
  self,
  none,
  friend,
  outgoingPending,
  incomingPending,
}

extension FriendRelationshipStatusX on FriendRelationshipStatus {
  String get label => switch (this) {
    FriendRelationshipStatus.self => 'This is you',
    FriendRelationshipStatus.none => 'Not friends yet',
    FriendRelationshipStatus.friend => 'Friends',
    FriendRelationshipStatus.outgoingPending => 'Request sent',
    FriendRelationshipStatus.incomingPending => 'Request received',
  };
}

class FriendUserSummary {
  const FriendUserSummary({
    required this.uid,
    required this.email,
    this.emailLower,
    this.displayName,
    this.skinPackageId,
  });

  final String uid;
  final String email;
  final String? emailLower;
  final String? displayName;
  final String? skinPackageId;

  String get displayLabel {
    final name = displayName?.trim();
    return name == null || name.isEmpty ? email : name;
  }

  factory FriendUserSummary.fromUserDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final uid = ((data['uid'] as String?)?.trim().isNotEmpty == true)
        ? (data['uid'] as String).trim()
        : doc.id;
    final email = (data['email'] as String?)?.trim() ?? '';
    final emailLower = (data['emailLower'] as String?)?.trim();
    final displayName = (data['displayName'] as String?)?.trim();
    return FriendUserSummary(
      uid: uid,
      email: email,
      emailLower: emailLower == null || emailLower.isEmpty
          ? normalizeFriendEmail(email)
          : emailLower,
      displayName: displayName == null || displayName.isEmpty
          ? null
          : displayName,
      skinPackageId:
          ((data['selectedSkinPackageId'] as String?)?.trim().isNotEmpty ??
              false)
          ? (data['selectedSkinPackageId'] as String).trim()
          : null,
    );
  }
}

class FriendSearchResult {
  const FriendSearchResult({required this.user, required this.status});

  final FriendUserSummary user;
  final FriendRelationshipStatus status;
}

class FriendListItem {
  const FriendListItem({
    required this.uid,
    required this.email,
    required this.sinceAt,
    this.displayName,
    this.skinPackageId,
  });

  final String uid;
  final String email;
  final DateTime sinceAt;
  final String? displayName;
  final String? skinPackageId;

  String get displayLabel {
    final name = displayName?.trim();
    return name == null || name.isEmpty ? email : name;
  }

  factory FriendListItem.fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final uid = ((data['uid'] as String?)?.trim().isNotEmpty == true)
        ? (data['uid'] as String).trim()
        : doc.id;
    return FriendListItem(
      uid: uid,
      email: (data['email'] as String?)?.trim() ?? 'FocusBloom user',
      displayName: (data['displayName'] as String?)?.trim().isNotEmpty == true
          ? (data['displayName'] as String).trim()
          : null,
      skinPackageId:
          ((data['selectedSkinPackageId'] as String?)?.trim().isNotEmpty ??
              false)
          ? (data['selectedSkinPackageId'] as String).trim()
          : null,
      sinceAt: (data['sinceAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

enum FriendRequestDirection { incoming, outgoing }

class FriendRequestItem {
  const FriendRequestItem({
    required this.id,
    required this.direction,
    required this.otherUid,
    required this.otherEmail,
    required this.createdAt,
    this.otherDisplayName,
  });

  final String id;
  final FriendRequestDirection direction;
  final String otherUid;
  final String otherEmail;
  final DateTime createdAt;
  final String? otherDisplayName;

  String get displayLabel {
    final name = otherDisplayName?.trim();
    return name == null || name.isEmpty ? otherEmail : name;
  }

  factory FriendRequestItem.fromDoc({
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    required String currentUid,
  }) {
    final data = doc.data();
    final senderUid = (data['senderUid'] as String?)?.trim() ?? '';
    final senderEmail =
        (data['senderEmail'] as String?)?.trim() ?? 'FocusBloom user';
    final receiverUid = (data['receiverUid'] as String?)?.trim() ?? '';
    final receiverEmail =
        (data['receiverEmail'] as String?)?.trim() ?? 'FocusBloom user';
    final senderDisplayName = (data['senderDisplayName'] as String?)?.trim();
    final receiverDisplayName = (data['receiverDisplayName'] as String?)
        ?.trim();
    final isIncoming = receiverUid == currentUid;
    return FriendRequestItem(
      id: doc.id,
      direction: isIncoming
          ? FriendRequestDirection.incoming
          : FriendRequestDirection.outgoing,
      otherUid: isIncoming ? senderUid : receiverUid,
      otherEmail: isIncoming ? senderEmail : receiverEmail,
      otherDisplayName: isIncoming ? senderDisplayName : receiverDisplayName,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
