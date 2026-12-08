import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/constants/app_constants.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/firestore_read.dart';
import '../models/user_model.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = AuthService(auth),
      _store = FirestoreService(firestore);
  static final instance = AuthRepository();
  final AuthService _auth;
  final FirestoreService _store;
  static const _timeout = Duration(seconds: 20);
<<<<<<< HEAD
  final _publishedDirectories = <String>{};
=======
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    try {
      return await _readProfile(credential.user!.uid);
    } catch (_) {
      try {
        await _auth.signOut();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String role,
  }) async {
    _validateProfile(name: name, phone: phone);
    if (role != AppConstants.roleRenter && role != AppConstants.roleOwner) {
      throw const AuthFailure('Pilih peran pencari kost atau pemilik kost.');
    }
    UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') rethrow;
      // Pulihkan pendaftaran terputus setelah memeriksa password akun.
      credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    }
    try {
      final user = credential.user!;
      final document = _store.profile(user.uid);
      final existing = await document
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      if (existing.exists) {
        throw const AuthFailure('Email sudah terdaftar. Silakan login.');
      }
      await document
          .set({
            'schemaVersion': 2,
            'uid': user.uid,
            'nama': name.trim(),
            'noHp': phone.trim(),
            'isActive': true,
            'verificationStatus': 'BELUM_UPLOAD',
            'rejectionReason': null,
            'pekerjaan': '',
            'kotaAsal': '',
            'dokumen': {
              'ktpUrl': null,
              'kkUrl': null,
              'dokumenPendukungUrl': null,
            },
            'name': name.trim(),
            'email': user.email!,
            'phone': phone.trim(),
            'role': role,
            'isVerified': false,
            'createdAt': FieldValue.serverTimestamp(),
            'avatarUrl': null,
            'bio': null,
          })
          .timeout(_timeout);
    } catch (error) {
      if (error is AuthFailure) rethrow;
      // Jangan hapus akun: penulisan dapat selesai setelah timeout.
      throw const AuthFailure(
        'Akun sudah dibuat, tetapi profil belum tersimpan. Periksa koneksi '
        'lalu ulangi pendaftaran dengan email dan password yang sama.',
      );
    } finally {
      // Pertahankan alur registrasi yang kembali ke halaman login.
      await _auth.signOut();
    }
  }

  Future<UserModel?> getCurrentUser() async {
    final user = await _auth.authStateChanges().first.timeout(_timeout);
    if (user == null) return null;
    final doc = await readWithOfflineCache(_store.profile(user.uid).get);
    if (_auth.currentUser?.uid != user.uid) return null;
    if (doc.metadata.isFromCache &&
        (doc.metadata.hasPendingWrites ||
            doc.data()?['role'] != AppConstants.roleRenter)) {
      throw const AuthFailure(
        'Hubungkan ke internet untuk memeriksa profil akun.',
      );
    }
<<<<<<< HEAD
    final profile = _decodeProfile(user.uid, doc.data());
    _publishDirectory(profile);
    return profile;
=======
    return _decodeProfile(user.uid, doc.data());
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
  }

  Future<UserModel> _readProfile(String uid) async {
    final document = await _store
        .profile(uid)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    return _decodeProfile(uid, document.data());
  }

<<<<<<< HEAD
  /// Mendaftarkan renter terverifikasi ke direktori pencarian teman patungan
  /// (hanya uid + nama) tanpa membuka dokumen identitas mereka.
  void _publishDirectory(UserModel profile) {
    if (profile.role != AppConstants.roleRenter ||
        !profile.isActive ||
        profile.verificationStatus != 'TERVERIFIKASI' ||
        profile.name.isEmpty ||
        !profile.email.contains('@')) {
      return;
    }
    if (!_publishedDirectories.add(profile.id)) return;
    try {
      unawaited(
        _store
            .directoryEntry(profile.email)
            .set({'uid': profile.id, 'nama': profile.name})
            .catchError((Object _) {}),
      );
    } catch (_) {
      _publishedDirectories.remove(profile.id);
    }
  }

=======
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
  Stream<UserModel> watchProfile(String uid) {
    late StreamController<UserModel> controller;
    StreamSubscription<User?>? session;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? profile;
    controller = StreamController<UserModel>(
      onListen: () {
        session = _auth.authStateChanges().listen((user) {
          if (user?.uid != uid) {
            controller.addError(
              const AuthFailure('Sesi berubah. Silakan masuk kembali.'),
            );
            return;
          }
          profile ??= _store
              .profile(uid)
              .snapshots(includeMetadataChanges: true)
              .where(
                (doc) =>
                    !doc.metadata.isFromCache && !doc.metadata.hasPendingWrites,
              )
              .listen((doc) {
                if (_auth.currentUser?.uid != uid) return;
                try {
<<<<<<< HEAD
                  final profile = _decodeProfile(uid, doc.data());
                  _publishDirectory(profile);
                  controller.add(profile);
=======
                  controller.add(_decodeProfile(uid, doc.data()));
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
                } catch (error, stack) {
                  controller.addError(error, stack);
                }
              }, onError: controller.addError);
        }, onError: controller.addError);
      },
      onCancel: () async {
        await session?.cancel();
        await profile?.cancel();
      },
    );
    return controller.stream;
  }

  UserModel _decodeProfile(String uid, Map<String, dynamic>? data) {
    if (data == null) {
      throw const AuthFailure(
        'Profil akun belum lengkap. Ulangi pendaftaran dengan email dan password yang sama.',
      );
    }
    if (![
      AppConstants.roleRenter,
      AppConstants.roleOwner,
      AppConstants.roleAdmin,
    ].contains(data['role'])) {
      throw const AuthFailure('Peran akun tidak valid. Hubungi pengelola.');
    }
    // Admin accounts are created manually in Firebase Console and may omit
    // the 'name'/'nama' field.  Fall back to email prefix so the app still
    // loads rather than throwing a hard error.
    if (data['role'] == AppConstants.roleAdmin) {
      data = {
        'isActive': true,
        'name': (data['email'] as String? ?? uid).split('@').first,
        ...data,
      };
    }
    if ((data['name'] ?? data['nama']) is! String || data['email'] is! String) {
      throw const AuthFailure(
        'Profil akun belum lengkap. Lengkapi nama dan email di Firestore.',
      );
    }
    final profile = UserModel.fromFirestore(uid, data);
    if (!profile.isActive) {
      throw const AuthFailure('Akun dinonaktifkan. Hubungi pengelola.');
    }
    return profile;
  }

  Future<void> submitIdentity(
    String uid,
    Map<String, String?> documents,
  ) async {
    final ref = _store.profile(uid);
    await ref.firestore.runTransaction((transaction) async {
      if (_auth.currentUser?.uid != uid) {
        throw const AuthFailure('Sesi berubah. Silakan masuk kembali.');
      }
      final data = (await transaction.get(ref)).data();
      final user = _decodeProfile(uid, data);
      if (!['OWNER', 'RENTER'].contains(user.role) ||
          !['BELUM_UPLOAD', 'DITOLAK'].contains(user.verificationStatus)) {
        throw const AuthFailure(
          'Status pengajuan sudah berubah. Periksa status terbaru.',
        );
      }
      if (_auth.currentUser?.uid != uid) {
        throw const AuthFailure('Sesi berubah. Silakan masuk kembali.');
      }
      transaction.update(ref, {
        'dokumen': documents,
        'verificationStatus': 'MENUNGGU_VERIFIKASI',
        'rejectionReason': null,
      });
    });
  }

  Future<UserModel> updateProfile({
    required String name,
    required String phone,
    String? bio,
    String? avatarUrl,
  }) async {
    _validateProfile(name: name, phone: phone, bio: bio);
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('Silakan login kembali.');
    await _store
        .profile(user.uid)
        .update({
          'name': name.trim(),
          'phone': phone.trim(),
          'nama': name.trim(),
          'noHp': phone.trim(),
          'bio': bio?.trim(),
            if (avatarUrl != null) 'avatarUrl': avatarUrl.isEmpty ? null : avatarUrl,
        })
        .timeout(_timeout);
    return _readProfile(user.uid);
  }

  void _validateProfile({
    required String name,
    required String phone,
    String? bio,
  }) {
    if (name.trim().isEmpty || name.trim().length > 100) {
      throw const AuthFailure('Nama wajib diisi, maksimal 100 karakter.');
    }
    if (phone.trim().isEmpty || phone.trim().length > 30) {
      throw const AuthFailure('Nomor HP wajib diisi, maksimal 30 karakter.');
    }
    if (bio != null && bio.trim().length > 500) {
      throw const AuthFailure('Bio maksimal 500 karakter.');
    }
  }

  Future<void> logout() => _auth.signOut();

  static String errorMessage(Object error) {
<<<<<<< HEAD
=======
    // ignore: avoid_print
    print('[AuthRepository] error type: ${error.runtimeType} | $error');
    if (error is FirebaseException) {
      // ignore: avoid_print
      print(
        '[AuthRepository] FirebaseException code: ${error.code} | plugin: ${error.plugin}',
      );
    }
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
    if (error is AuthFailure) return error.message;
    if (error is TimeoutException) {
      return 'Koneksi terlalu lama. Periksa internet lalu coba lagi.';
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'invalid-email' => 'Format email tidak valid.',
        'email-already-in-use' => 'Email sudah terdaftar. Silakan login.',
        'weak-password' =>
          'Password terlalu lemah. Gunakan minimal 6 karakter.',
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'Email atau password tidak sesuai.',
        'user-disabled' => 'Akun dinonaktifkan. Hubungi pengelola.',
        'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi nanti.',
        'network-request-failed' ||
        'unavailable' => 'Tidak dapat terhubung. Periksa koneksi internet.',
        'operation-not-allowed' =>
          'Login email belum diaktifkan oleh pengelola.',
        'permission-denied' =>
          'Akses ditolak. Pastikan dokumen akun di Firestore sudah lengkap dan aturan Firestore sudah dipublikasikan.',
        'unauthenticated' => 'Sesi berakhir. Silakan masuk kembali.',
        'no-app' =>
          'Koneksi Firebase belum disiapkan untuk perangkat ini. Gunakan aplikasi Android yang sudah dikonfigurasi.',
        _ => 'Proses akun gagal. Silakan coba lagi.',
      };
    }
    return 'Proses akun gagal. Silakan coba lagi.';
  }
}
