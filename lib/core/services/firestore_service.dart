import 'package:cloud_firestore/cloud_firestore.dart';

import '../config/local_firebase.dart';

class FirestoreService {
  FirestoreService([this._override]);
  final FirebaseFirestore? _override;

  DocumentReference<Map<String, dynamic>> profile(String uid) =>
      (_override ?? appFirestore).collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> directoryEntry(String email) =>
      (_override ?? appFirestore)
          .collection('roommateDirectory')
          .doc(email.trim().toLowerCase());
}
