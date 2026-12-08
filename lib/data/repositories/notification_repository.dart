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
<<<<<<< HEAD
            d['title'] as String? ?? '',
            d['message'] as String? ?? '',
            d['isRead'] == true,
            (d['createdAt'] as Timestamp?)?.toDate(),
            d['type'] as String? ?? '',
=======
            d['title'] as String,
            d['message'] as String,
            d['isRead'] == true,
            (d['createdAt'] as Timestamp?)?.toDate(),
            d['type'] as String,
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
            d['referenceId'] as String?,
            d['inviteStatus'] as String?,
            d['hargaPerOrang'] as num?,
          );
        }).toList(),
      );
  Future<void> markRead(String id) => _notices.doc(id).update({'isRead': true});
}
