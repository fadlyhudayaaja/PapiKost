import 'dart:async';

import '../../core/utils/image_url.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/config/local_firebase.dart';
import '../../core/services/firestore_read.dart';
import '../models/kost_model.dart';
import 'auth_repository.dart';

class KostRepository {
  KostRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _authOverride = auth,
      _firestoreOverride = firestore;
  static final instance = KostRepository();
  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _firestoreOverride;
  FirebaseAuth get _auth => _authOverride ?? appAuth;
  FirebaseFirestore get _firestore => _firestoreOverride ?? appFirestore;
  static const _timeout = Duration(seconds: 20);
  static const facilities = [
    'WiFi',
    'AC',
    'TV',
    'Lemari',
    'Meja Belajar',
    'Kamar Mandi Dalam',
    'Dapur Bersama',
    'Parkir Motor',
    'Parkir Mobil',
    'Keamanan 24 Jam',
    'Laundry',
    'Kulkas',
  ];

  List<KostModel> _decode(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final list = snapshot.docs
        .map((doc) => KostModel.fromJson({...doc.data(), 'id': doc.id}))
        .toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Query<Map<String, dynamic>> get _approved => _firestore
      .collection('kost')
      .where('verificationStatus', isEqualTo: 'ACC');

  Future<({List<KostModel> rooms, bool cached})> readBotCatalog() async {
    final snapshot = await readWithOfflineCache(_approved.get);
    return (rooms: _decode(snapshot), cached: snapshot.metadata.isFromCache);
  }

  Stream<List<KostModel>> watchAll() => _approved.snapshots().map(
    (snapshot) => _decode(
      snapshot,
    ).where((kost) => kost.verificationStatus == 'ACC').toList(),
  );

  Future<List<KostModel>> fetchAll({
    String? search,
    String? type,
    double? maxPrice,
    int page = 0,
    int size = 200,
  }) async {
    final snapshot = await _firestore
        .collection('kost')
        .where('verificationStatus', isEqualTo: 'ACC')
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    final query = search?.trim().toLowerCase() ?? '';
    return _decode(snapshot)
        .where((kost) {
          return kost.verificationStatus == 'ACC' &&
              (query.isEmpty ||
                  [
                    kost.name,
                    kost.address,
                    kost.city,
                  ].any((value) => value.toLowerCase().contains(query))) &&
              (type == null || type == 'ALL' || kost.type == type) &&
              (maxPrice == null || kost.pricePerMonth <= maxPrice);
        })
        .skip(page < 0 ? 0 : page * size)
        .take(size)
        .toList();
  }

  Future<List<KostModel>> fetchForOwner(String ownerId) async => _decode(
    await _firestore
        .collection('kost')
        .where('ownerId', isEqualTo: ownerId)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout),
  );

  Future<KostModel> fetchById(String id) async {
    final doc = await readWithOfflineCache(
      _firestore.collection('kost').doc(id).get,
    );
    if (!doc.exists ||
        doc.data() == null ||
        (doc.metadata.isFromCache &&
            doc.data()?['verificationStatus'] != 'ACC')) {
      throw const AuthFailure('Kost tidak ditemukan atau sudah dihapus.');
    }
    return KostModel.fromJson({...doc.data()!, 'id': doc.id});
  }

  Future<({String uid, String name})> _owner() async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('Silakan login kembali.');
    final doc = await _firestore
        .collection('users')
        .doc(user.uid)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    if (doc.data()?['role'] != 'OWNER') {
      throw const AuthFailure(
        'Hanya pemilik kost yang dapat mengelola properti.',
      );
    }
    final profile = doc.data()!;
    if (profile['verificationStatus'] != 'TERVERIFIKASI' ||
        (profile.containsKey('isActive') && profile['isActive'] != true)) {
      throw const AuthFailure('Verifikasi berkas pemilik diperlukan.');
    }
    return (
      uid: user.uid,
      name: (profile['name'] ?? profile['nama']) as String,
    );
  }

  Map<String, dynamic> _editable({
    required String name,
    required String address,
    required String city,
    required double pricePerMonth,
    required String type,
    required int totalRooms,
    int? capacity,
    required bool isSplitBillAvailable,
    required List<String> facilities,
    String? description,
    String? photoUrl,
    String? facilityPhotoUrl,
  }) {
    if (name.trim().isEmpty ||
        name.trim().length > 150 ||
        address.trim().isEmpty ||
        address.trim().length > 500 ||
        city.trim().isEmpty ||
        city.trim().length > 100) {
      throw const AuthFailure('Isi nama, alamat, dan kota kost dengan benar.');
    }
    if (!pricePerMonth.isFinite ||
        pricePerMonth <= 0 ||
        pricePerMonth > 1000000000000) {
      throw const AuthFailure('Harga sewa harus lebih dari nol.');
    }
    if (totalRooms < 1 ||
        totalRooms > 10000 ||
        !['PUTRA', 'PUTRI', 'CAMPUR'].contains(type)) {
      throw const AuthFailure('Periksa tipe kost dan jumlah kamar.');
    }
    final occupants = capacity ?? (isSplitBillAvailable ? 4 : 1);
    if (occupants < (isSplitBillAvailable ? 2 : 1) || occupants > 4) {
      throw const AuthFailure('Periksa kapasitas penghuni per kamar.');
    }
    if (facilities.isEmpty ||
        facilities.length > 12 ||
        facilities.any((value) => !KostRepository.facilities.contains(value))) {
      throw const AuthFailure('Pilih fasilitas kost yang tersedia.');
    }
    final url = photoUrl == null ? null : ImageUrl.normalizeInput(photoUrl);
    if (url != null && url.isNotEmpty && !ImageUrl.isValid(url)) {
      throw const AuthFailure('Gunakan URL foto HTTPS yang valid.');
    }
    if (description != null && description.trim().length > 5000) {
      throw const AuthFailure('Deskripsi maksimal 5000 karakter.');
    }
    return {
      'kapasitas': occupants,
      'name': name.trim(),
      'address': address.trim(),
      'city': city.trim(),
      'pricePerMonth': pricePerMonth,
      'type': type,
      'totalRooms': totalRooms,
      'isSplitBillAvailable': isSplitBillAvailable,
      'facilities': facilities.toSet().toList(),
      if (facilityPhotoUrl != null)
        'facilityPhotoUrl': facilityPhotoUrl.isEmpty ? null : facilityPhotoUrl,
      'description': description?.trim(),
      'imageUrls': url == null || url.isEmpty ? <String>[] : [url],
    };
  }

  Map<String, dynamic> _room(String id, Map<String, dynamic> kost) => {
    'id': id,
    'ownerId': kost['ownerId'],
    'ownerName': kost['ownerName'],
    'namaKost': kost['name'],
    'daerah': kost['city'],
    'alamat': kost['address'],
    'hargaDasar': kost['pricePerMonth'],
    'kapasitas': kost['kapasitas'],
    'fasilitas': kost['facilities'],
    'fotoUrls': kost['imageUrls'],
    'bisaPatungan': kost['isSplitBillAvailable'],
    'isAvailable': (kost['availableRooms'] as int) > 0,
    'createdAt': kost['createdAt'],
  };

  Future<KostModel> createKost({
    required String name,
    required String address,
    required String city,
    required double pricePerMonth,
    required String type,
    required int totalRooms,
    int? capacity,
    required bool isSplitBillAvailable,
    required List<String> facilities,
    String? description,
    String? photoUrl,
    String? facilityPhotoUrl,
  }) async {
    final data = _editable(
      name: name,
      address: address,
      city: city,
      pricePerMonth: pricePerMonth,
      type: type,
      totalRooms: totalRooms,
      capacity: capacity,
      isSplitBillAvailable: isSplitBillAvailable,
      facilities: facilities,
      description: description,
      photoUrl: photoUrl,
      facilityPhotoUrl: facilityPhotoUrl,
    );
    final owner = await _owner();
    data.addAll({
      'ownerId': owner.uid,
      'ownerName': owner.name,
      'availableRooms': totalRooms,
      'latitude': null,
      'longitude': null,
      'rating': null,
      'reviewCount': 0,
      'verificationStatus': 'PROSES',
      'rejectionReason': null,
      'reviewedBy': null,
      'reviewedAt': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final doc = _firestore.collection('kost').doc();
    final batch = _firestore.batch();
    batch.set(doc, data);
    batch.set(_firestore.collection('rooms').doc(doc.id), _room(doc.id, data));
    await batch.commit().timeout(_timeout);
    return KostModel.fromJson({...data, 'id': doc.id});
  }

  Future<KostModel> updateKost({
    required String id,
    required String name,
    required String address,
    required String city,
    required double pricePerMonth,
    required String type,
    required int totalRooms,
    int? capacity,
    required bool isSplitBillAvailable,
    required List<String> facilities,
    String? description,
    String? photoUrl,
    String? facilityPhotoUrl,
  }) async {
    final data = _editable(
      name: name,
      address: address,
      city: city,
      pricePerMonth: pricePerMonth,
      type: type,
      totalRooms: totalRooms,
      capacity: capacity,
      isSplitBillAvailable: isSplitBillAvailable,
      facilities: facilities,
      description: description,
      photoUrl: photoUrl,
      facilityPhotoUrl: facilityPhotoUrl,
    );
    final owner = await _owner();
    final ref = _firestore.collection('kost').doc(id);
    return _firestore.runTransaction<KostModel>(
      (transaction) async {
        final doc = await transaction.get(ref);
        final old = doc.data();
        if (old == null || old['ownerId'] != owner.uid) {
          throw const AuthFailure(
            'Kost tidak ditemukan atau bukan milik akun ini.',
          );
        }
        final occupied =
            (old['totalRooms'] as int) - (old['availableRooms'] as int);
        if (totalRooms < occupied) {
          throw const AuthFailure(
            'Jumlah kamar tidak boleh kurang dari kamar yang terisi.',
          );
        }
        final changes = {
          ...data,
          'ownerName': owner.name,
          'availableRooms': totalRooms - occupied,
          'verificationStatus': 'PROSES',
          'rejectionReason': null,
          'reviewedBy': null,
          'reviewedAt': null,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        transaction.set(
          _firestore.collection('rooms').doc(id),
          _room(id, {...old, ...changes}),
        );
        transaction.update(ref, changes);
        return KostModel.fromJson({...old, ...changes, 'id': id});
      },
      timeout: _timeout,
      maxAttempts: 3,
    );
  }

  Future<void> deleteKost(String id) async {
    final owner = await _owner();
    final ref = _firestore.collection('kost').doc(id);
    await _firestore.runTransaction<void>(
      (transaction) async {
        final doc = await transaction.get(ref);
        final data = doc.data();
        if (data == null || data['ownerId'] != owner.uid) {
          throw const AuthFailure(
            'Kost tidak ditemukan atau bukan milik akun ini.',
          );
        }
        if (data['totalRooms'] != data['availableRooms']) {
          throw const AuthFailure(
            'Kost yang masih dihuni tidak dapat dihapus.',
          );
        }
        if (data.containsKey('kapasitas')) {
          transaction.delete(_firestore.collection('rooms').doc(id));
        }
        transaction.delete(ref);
      },
      timeout: _timeout,
      maxAttempts: 3,
    );
  }

  static String errorMessage(Object error) {
    if (error is AuthFailure) return error.message;
    if (error is TimeoutException) {
      return 'Koneksi terlalu lama. Periksa internet lalu coba lagi.';
    }
    if (error is FirebaseException && error.code == 'permission-denied') {
      return 'Akses data kost ditolak. Hubungi pengelola untuk memeriksa izin akses.';
    }
    if (error is FirebaseException && error.code == 'unavailable') {
      return 'Data kost belum dapat dimuat. Periksa koneksi internet.';
    }
    return 'Data kost belum dapat diproses. Silakan coba lagi.';
  }
}
