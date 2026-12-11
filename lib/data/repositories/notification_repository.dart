import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/config/local_firebase.dart';

class AccountNotice {
  const AccountNotice(
    this.id,
    this.title,
    this.message,
    this.read,
    this.created,
    this.type,
    this.reference, [
    this.inviteStatus,
    this.monthlyShare,
  ]);
  final String id, title, message, type;
  final String? reference;
  final String? inviteStatus;
  final num? monthlyShare;
  // The archived backend used a SHA-256 booking ID and a shorter notice ID.
  bool isArchivedInvite(String uid) =>
      type == 'INVITE_PATUNGAN' &&
      reference != null &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(reference!) &&
      id == '$reference-$uid';

  final bool read;
  final DateTime? created;
}

class NotificationRepository {
  CollectionReference<Map<String, dynamic>> get _notices =>
      appFirestore.collection('notifications');
  Stream<int> unread(String uid) => _notices
      .where('recipientUid', isEqualTo: uid)
      .where('isRead', isEqualTo: false)
      .snapshots()
      .map((s) => s.size);
  Stream<List<AccountNotice>> inbox(String uid) => _notices
      .where('recipientUid', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map(
        (s) => s.docs.map((doc) {
          final d = doc.data();
          return AccountNotice(
            doc.id,
            d['title'] as String? ?? '',
            d['message'] as String? ?? '',
            d['isRead'] == true,
            (d['createdAt'] as Timestamp?)?.toDate(),
            d['type'] as String? ?? '',
            d['referenceId'] as String?,
            d['inviteStatus'] as String?,
            d['hargaPerOrang'] as num?,
          );
        }).toList(),
      );
  Future<void> markRead(String id) => _notices.doc(id).update({'isRead': true});
}
