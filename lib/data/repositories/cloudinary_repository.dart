import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart' as files;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/config/local_firebase.dart';
import '../../core/services/cloudinary_service.dart';
import '../../core/services/identity_document_cipher.dart';
import '../../core/config/cloudinary_config.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../models/picked_photo.dart';
import 'auth_repository.dart';

class CloudinaryRepository {
  CloudinaryRepository({
    this.config = CloudinaryConfig.environment,
    Dio? dio,
    ImagePicker? picker,
    FirebaseAuth? auth,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 60),
               receiveTimeout: const Duration(seconds: 60),
             ),
           ),
       _picker = picker ?? ImagePicker(),
       _authOverride = auth;

  static final instance = CloudinaryRepository();
  static const maxBytes = CloudinaryService.maxBytes;
  final CloudinaryConfig config;
  final Dio _dio;
  final ImagePicker _picker;
  final FirebaseAuth? _authOverride;
  FirebaseAuth get _auth => _authOverride ?? appAuth;

  String? get currentUid => _auth.currentUser?.uid;
  Stream<User?> get authChanges => _auth.authStateChanges();
  bool isPrivatePhoto(String url) =>
      config.isPrivatePhoto(url) || CloudinaryConfig.isReviewDocument(url);

  bool canUpload(PhotoPurpose purpose) =>
      (purpose.isPublic ? config.uploadPreset : config.demoUploadPreset)
          .isNotEmpty;

  static Future<PickedPhoto> demoDocument() async => photoFromBytes(
    (await rootBundle.load(
      'assets/images/demo_document.png',
    )).buffer.asUint8List(),
  );

  Future<PickedPhoto?> pickImageFile() async {
    final file = await files.openFile(
      acceptedTypeGroups: const [
        files.XTypeGroup(
          label: 'Gambar KTP atau KK',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
          mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
          uniformTypeIdentifiers: [
            'public.jpeg',
            'public.png',
            'org.webmproject.webp',
          ],
        ),
      ],
    );
    if (file == null) return null;
    if (await file.length() > maxBytes) {
      throw const AuthFailure('Ukuran foto maksimal 5 MB.');
    }
    return photoFromBytes(await file.readAsBytes());
  }

  Future<PickedPhoto?> pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      if (await file.length() > maxBytes) {
        throw const AuthFailure('Ukuran foto maksimal 5 MB.');
      }
      return photoFromBytes(await file.readAsBytes());
    } on PlatformException catch (error) {
      if (error.code.contains('denied') || error.code.contains('restricted')) {
        throw const AuthFailure(
          'Izinkan akses kamera atau galeri di pengaturan perangkat.',
        );
      }
      throw const AuthFailure('Foto belum bisa dipilih. Silakan coba lagi.');
    }
  }

  static PickedPhoto photoFromBytes(Uint8List bytes) =>
      CloudinaryService.photoFromBytes(bytes);

  Future<String> uploadPhoto(
    PickedPhoto photo,
    PhotoPurpose purpose, {
    String? bookingId,
    CancelToken? cancelToken,
    ProgressCallback? onProgress,
  }) async {
    // Validate the bytes again, including when the caller supplies a photo.

    if (purpose == PhotoPurpose.roomTicket &&
        !RegExp(r'^[\w-]{1,128}$').hasMatch(bookingId ?? '')) {
      throw const AuthFailure('Pilih kamar aktif untuk foto kerusakan.');
    }
    if (!canUpload(purpose)) {
      throw AuthFailure(
        purpose.isPublic
            ? 'Unggah foto belum diaktifkan pengelola. Kamu masih bisa menggunakan URL.'
            : 'Unggah foto privat belum diaktifkan pengelola. Hubungi pengelola.',
      );
    }
    try {
      final uid = currentUid;
      if (uid == null) throw const AuthFailure('Silakan masuk kembali.');
      final identity = !purpose.isPublic;
      final validated = photoFromBytes(photo.bytes);
      final id = const Uuid().v4();
      final folder = identity ? 'sealedidentity' : purpose.name;
      final path = 'papikost/$folder/$uid/$id';
      final sealed = identity
          ? await IdentityDocumentCipher.seal(validated.bytes, path)
          : null;
      if (currentUid != uid) throw const AuthFailure('Sesi pengguna berubah.');
      final response = await _dio.postUri<dynamic>(
        config.uploadUri,
        data: FormData.fromMap({
          'upload_preset': purpose.isPublic
              ? config.uploadPreset
              : config.demoUploadPreset,
          'public_id': path,
          'file': MultipartFile.fromBytes(
            sealed?.png ?? validated.bytes,
            filename: identity ? 'document.png' : validated.fileName,
          ),
        }),
        options: Options(followRedirects: false),
        cancelToken: cancelToken,
        onSendProgress: onProgress,
      );
      if (currentUid != uid) throw const AuthFailure('Sesi pengguna berubah.');
      final data = response.data is String
          ? jsonDecode(response.data)
          : response.data;
      if (data is! Map ||
          data['public_id'] != path ||
          data['version'] is! int ||
          (identity && data['format'] != 'png') ||
          !['jpg', 'jpeg', 'png', 'webp'].contains(data['format']) ||
          data['secure_url'] !=
              'https://res.cloudinary.com/${CloudinaryConfig.cloud}/image/upload/v${data['version']}/$path.${data['format']}') {
        throw const AuthFailure(
          'Respons Cloudinary tidak sesuai dengan foto yang dikirim.',
        );
      }
      await appFirestore.collection('mediaUploads').doc(id).set({
        'ownerUid': uid,
        'purpose': folder,
        'public_id': path,
        for (final key in ['secure_url', 'bytes', 'format', 'version'])
          key: data[key],
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (currentUid != uid) throw const AuthFailure('Sesi pengguna berubah.');
      return sealed == null
          ? data['secure_url'] as String
          : IdentityDocumentRef(
              uid,
              id,
              data['version'].toString(),
              sealed.key,
            ).value;
    } on FirebaseException catch (error) {
      if (!purpose.isPublic && error.code == 'permission-denied') {
        throw const AuthFailure(
          'Foto terenkripsi telah diterima Cloudinary, tetapi Firestore menolak penyimpanan referensinya. Minta pengelola memeriksa izin akun dan Rules mediaUploads.',
        );
      }
      rethrow;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) rethrow;
      final body = error.response?.data;
      if (body is Map &&
          body['error'] is Map &&
          body['error']['message'] is String) {
        throw AuthFailure(
          'Cloudinary (HTTP ${error.response?.statusCode}): ${body['error']['message']}',
        );
      }
      if (error.response?.statusCode == 401) {
        throw const AuthFailure('Sesi habis. Silakan login kembali.');
      }
      if (error.response?.statusCode == 403) {
        throw const AuthFailure(
          'Akun ini tidak memiliki akses untuk mengunggah foto tersebut.',
        );
      }
      if (error.response?.statusCode == 413) {
        throw const AuthFailure('Ukuran foto maksimal 5 MB.');
      }
      if (error.response?.statusCode == 429) {
        throw const AuthFailure(
          'Terlalu banyak unggahan. Coba lagi beberapa saat.',
        );
      }
      throw const AuthFailure(
        'Foto gagal diunggah. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  Future<Uint8List> readPrivatePhoto(String url) async {
    final doc = IdentityDocumentRef.parse(url);
    if (doc != null) {
      final session = currentUid;
      if (session == null) throw const AuthFailure('Silakan masuk kembali.');
      final metadata = appFirestore.collection('mediaUploads').doc(doc.id);
      Future<void> checkAccess() async {
        final data = (await metadata.get(
          const GetOptions(source: Source.server),
        )).data();
        if (currentUid != session || data?['secure_url'] != doc.deliveryUrl) {
          throw const AuthFailure('Akses berkas ditolak.');
        }
      }

      await checkAccess();
      final bytes = await _decryptDocument(doc);
      await checkAccess();
      return bytes;
    }
    if (CloudinaryConfig.isDemoDocument(url)) {
      final response = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
        ),
      );
      return photoFromBytes(Uint8List.fromList(response.data!)).bytes;
    }
    throw const AuthFailure(
      'Berkas privat hanya dapat ditinjau oleh pengelola melalui Cloudinary Console.',
    );
  }

  Future<Uint8List> _decryptDocument(IdentityDocumentRef doc) async {
    final response = await _dio.get<List<int>>(
      doc.deliveryUrl,
      options: Options(
        responseType: ResponseType.bytes,
        followRedirects: false,
      ),
    );
    return IdentityDocumentCipher.open(Uint8List.fromList(response.data!), doc);
  }

  Future<Uint8List> readReviewDocument(
    DocumentReference<Map<String, dynamic>> card,
    String kind,
  ) async {
    final session = currentUid;
    const server = GetOptions(source: Source.server);
    if (session != null && ['ktp', 'kk'].contains(kind)) {
      final value = (await card.get(server)).data()?[kind];
      if (value is String && CloudinaryConfig.isReviewDocument(value)) {
        final doc = IdentityDocumentRef.parse(value);
        final bytes = doc == null
            ? await readPrivatePhoto(value)
            : await _decryptDocument(doc);
        if ((await card.get(server)).data()?[kind] == value &&
            currentUid == session) {
          return bytes;
        }
      }
    }
    throw const AuthFailure('Berkas tidak tersedia untuk pengajuan ini.');
  }
}
