import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flutter/foundation.dart';
import '../../core/config/local_firebase.dart';
import '../../core/config/cloudinary_config.dart';

import '../models/user_model.dart';
import 'auth_repository.dart';

class AdminUserRepository {
  AdminUserRepository({
    FirebaseFirestore? firestore,
    this.config = CloudinaryConfig.environment,
  }) : _override = firestore;
  final CloudinaryConfig config;
  static final instance = AdminUserRepository();
  final FirebaseFirestore? _override;
  FirebaseFirestore get _firestore => _override ?? appFirestore;

  List<UserModel> _decode(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final users = snapshot.docs
        .map((doc) => UserModel.fromFirestore(doc.id, doc.data()))
        .toList();
    users.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return users;
  }

  Stream<List<UserModel>> watchUsers() async* {
    final users = _firestore.collection('users');
    yield _decode(
      await users
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 20)),
    );
    yield* users.snapshots().map(_decode);
  }

  static String errorMessage(Object error) {
    if (error is AuthFailure) return error.message;
    if (error is TimeoutException) {
      return 'Belum mendapat respons server. Periksa koneksi lalu coba lagi.';
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' =>
          'Daftar pengguna belum dapat diakses. Pastikan akun memiliki peran ADMIN dan aturan Firestore terbaru sudah dipublikasikan.',
        'unauthenticated' => 'Sesi berakhir. Silakan masuk kembali.',
        'unavailable' =>
          'Tidak dapat terhubung ke server. Periksa koneksi internet.',
        'no-app' => 'Koneksi Firebase belum disiapkan untuk perangkat ini.',
        _ => 'Gagal memuat pengguna. Silakan coba lagi.',
      };
    }
    if (error is FormatException || error is TypeError) {
      return 'Ada profil pengguna yang belum lengkap. Periksa field profil di Firestore.';
    }
    return 'Gagal memuat pengguna. Silakan coba lagi.';
  }

  Stream<List<UserModel>> applicants(String role) => _firestore
      .collection('users')
      .where('role', isEqualTo: role)
<<<<<<< HEAD
      .where('verificationStatus', whereIn: [
        'MENUNGGU_VERIFIKASI',
        'TERVERIFIKASI',
        'DITOLAK',
      ])
      .snapshots()
=======
      .where('verificationStatus', isNotEqualTo: 'BELUM_UPLOAD')
      .snapshots(includeMetadataChanges: true)
      .where((snapshot) => !snapshot.metadata.isFromCache)
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
      .map(_decode);

  Stream<UserModel?> applicant(String uid) => _firestore
      .collection('users')
      .doc(uid)
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache)
      .map((s) => s.exists ? UserModel.fromFirestore(s.id, s.data()!) : null);

  Future<void> review(
    UserModel applicant, {
    required bool approve,
    String reason = '',
  }) async {
    final message = reason.trim();
    if (!approve && (message.isEmpty || message.length > 500)) {
      throw const AuthFailure('Isi alasan penolakan, maksimal 500 karakter.');
    }
    final ref = _firestore.collection('users').doc(applicant.id);
    final notice = _firestore.collection('notifications').doc();
    await _firestore.runTransaction((tx) async {
      final data = (await tx.get(ref)).data();
      if (data == null ||
          data['verificationStatus'] != 'MENUNGGU_VERIFIKASI' ||
          data['isActive'] == false ||
          data['reviewNoticeId'] != applicant.reviewNoticeId ||
          !mapEquals(data['dokumen'] as Map?, applicant.dokumen)) {
        throw const AuthFailure(
          'Pengajuan berubah. Buka kembali detail terbaru.',
        );
      }
      tx.update(ref, {
        'verificationStatus': approve ? 'TERVERIFIKASI' : 'DITOLAK',
        'rejectionReason': approve ? null : message,
        'reviewNoticeId': notice.id,
      });
<<<<<<< HEAD
      if (approve && applicant.role == 'RENTER') {
        tx.set(
          _firestore
              .collection('roommateDirectory')
              .doc((data['email'] as String).toLowerCase()),
          {'uid': applicant.id, 'nama': data['name']},
        );
      }
=======
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
      tx.set(notice, {
        'id': notice.id,
        'recipientUid': applicant.id,
        'referenceId': applicant.id,
        'type': 'VERIFIKASI_BERKAS',
        'title': approve ? 'Berkas disetujui' : 'Berkas perlu diperbaiki',
        'message': approve ? 'Verifikasi dokumen Anda selesai.' : message,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> setActive(String uid, bool active) async {
    final actor = appAuth.currentUser?.uid;
    if (actor == null || actor == uid) {
      throw const AuthFailure('Tindakan akun tidak diizinkan.');
    }
    final users = _firestore.collection('users');
    await _firestore.runTransaction((tx) async {
      final admin = (await tx.get(users.doc(actor))).data();
      final target = await tx.get(users.doc(uid));
      if (admin?['role'] != 'ADMIN' ||
          admin?['isActive'] == false ||
          !target.exists) {
        throw const AuthFailure('Akun atau hak akses telah berubah.');
      }
      tx.update(target.reference, {'isActive': active});
    });
  }
}
