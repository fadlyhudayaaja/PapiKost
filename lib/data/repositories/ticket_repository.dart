import '../../core/utils/image_url.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/config/local_firebase.dart';
import '../models/ticket_model.dart';
import '../models/reservation_model.dart';
import 'auth_repository.dart';

class TicketRepository {
  TicketRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _authOverride = auth,
      _firestoreOverride = firestore;
  static final instance = TicketRepository();
  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _firestoreOverride;
  FirebaseAuth get _auth => _authOverride ?? appAuth;
  FirebaseFirestore get _firestore => _firestoreOverride ?? appFirestore;
  static const _timeout = Duration(seconds: 20);
  static const categoryLabels = {
    'AIR': 'Air & Plumbing',
    'LISTRIK': 'Listrik',
    'MEBEL': 'Mebel & Perabot',
    'STRUKTUR': 'Struktur Bangunan',
    'LAINNYA': 'Lainnya',
  };

  String _uid() {
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('Silakan login kembali.');
    return user.uid;
  }

  List<TicketModel> _decode(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final items = snapshot.docs
        .map((doc) => TicketModel.fromJson({...doc.data(), 'id': doc.id}))
        .toList();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Query<Map<String, dynamic>> _query(String field, String uid) =>
      _firestore.collection('tickets').where(field, isEqualTo: uid);
  Query<Map<String, dynamic>> _renterHistory(String uid) =>
      _query('renterId', uid).where(
        'status',
        whereIn: [
          'PENDING',
          'IN_PROGRESS',
          'DONE',
          'MENUNGGU',
          'DIPROSES',
          'SELESAI',
        ],
      );
  Stream<List<TicketModel>> watchRoom(String bookingId) =>
      _query(
        'bookingId',
        bookingId,
      ).snapshots(includeMetadataChanges: true).map((s) {
        if (s.metadata.isFromCache) {
          throw const AuthFailure(
            'Hubungkan perangkat untuk memeriksa akses kamar.',
          );
        }
        return _decode(s);
      });
  Stream<List<TicketModel>> watchForRenter(String uid) =>
      _renterHistory(uid).snapshots().map(_decode);
  Stream<List<TicketModel>> watchForOwner(String uid) =>
      _query('ownerId', uid).snapshots().map(_decode);
  Future<List<TicketModel>> fetchForRenter(String uid) async => _decode(
    await _renterHistory(
      uid,
    ).get(const GetOptions(source: Source.server)).timeout(_timeout),
  );
  Future<List<TicketModel>> fetchForOwner(String uid) async => _decode(
    await _query(
      'ownerId',
      uid,
    ).get(const GetOptions(source: Source.server)).timeout(_timeout),
  );
  Stream<TicketModel?> watchById(String id) => _firestore
      .collection('tickets')
      .doc(id)
      .snapshots()
      .map(
        (doc) =>
            doc.exists &&
                doc.data() != null &&
<<<<<<< HEAD
=======
                doc.data()!['bookingId'] == null &&
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
                doc.data()!['renterId'] == _uid()
            ? TicketModel.fromJson({...doc.data()!, 'id': doc.id})
            : null,
      );

  Future<List<ReservationModel>> eligibleReservations(String uid) async {
<<<<<<< HEAD
    // 1. Reservasi solo (koleksi reservations, status APPROVED)
    final soloSnap = await _firestore
=======
    final snapshot = await _firestore
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
        .collection('reservations')
        .where('renterId', isEqualTo: uid)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
<<<<<<< HEAD
    final soloItems = soloSnap.docs
=======
    final items = snapshot.docs
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
        .map((doc) => ReservationModel.fromJson({...doc.data(), 'id': doc.id}))
        .where(
          (item) =>
              item.status == 'APPROVED' &&
              (item.checkOutDate == null ||
<<<<<<< HEAD
                  DateTime.now().isBefore(item.checkOutDate!)),
        )
        .toList();

    // 2. Booking patungan (koleksi bookings, status DISETUJUI)
    // Cari sebagai pemesan utama atau teman sekamar
    final bookingAsMain = await _firestore
        .collection('bookings')
        .where('mainRenterId', isEqualTo: uid)
        .where('bookingStatus', isEqualTo: 'DISETUJUI')
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    final bookingAsFriend = await _firestore
        .collection('bookings')
        .where('roommateUids', arrayContains: uid)
        .where('bookingStatus', isEqualTo: 'DISETUJUI')
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);

    final seen = <String>{};
    final splitItems = <ReservationModel>[];
    for (final doc in [...bookingAsMain.docs, ...bookingAsFriend.docs]) {
      if (!seen.add(doc.id)) continue;
      final d = doc.data();
      final checkOut = (d['checkOutDate'] as Timestamp?)?.toDate();
      if (checkOut != null && !DateTime.now().isBefore(checkOut)) continue;
      splitItems.add(
        ReservationModel(
          id: doc.id,
          ownerId: d['ownerId'] as String? ?? '',
          kostId: d['kamarId'] as String? ?? '',
          kostName: d['namaKost'] as String? ?? '',
          kostAddress: '',
          kostImageUrl: d['fotoKamar'] as String?,
          renterId: uid,
          renterName: d['mainRenterName'] as String? ?? '',
          renterEmail: '',
          renterPhone: '',
          status: 'APPROVED',
          isSplitBill: true,
          totalPrice: (d['hargaDasar'] as num?)?.toDouble() ?? 0,
          checkInDate: (d['checkInDate'] as Timestamp?)?.toDate() ??
              DateTime.fromMillisecondsSinceEpoch(0),
          checkOutDate: checkOut,
          createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        ),
      );
    }

    final items = [...soloItems, ...splitItems];
=======
                  (!DateTime.now().isBefore(item.checkInDate) &&
                      DateTime.now().isBefore(item.checkOutDate!))),
        )
        .toList();
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
    items.sort((a, b) => a.kostName.compareTo(b.kostName));
    return items;
  }

  Map<String, dynamic> _editable({
    required String title,
    required String description,
    required String category,
    required DateTime incidentDate,
    required List<String> imageUrls,
  }) {
    final name = title.trim(), details = description.trim();
    if (name.length < 5 || name.length > 100) {
      throw const AuthFailure('Judul laporan harus 5–100 karakter.');
    }
    if (details.length < 15 || details.length > 500) {
      throw const AuthFailure('Deskripsi laporan harus 15–500 karakter.');
    }
    if (!categoryLabels.containsKey(category)) {
      throw const AuthFailure('Pilih kategori kerusakan yang tersedia.');
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(
      incidentDate.year,
      incidentDate.month,
      incidentDate.day,
    );
    if (date.isAfter(today) ||
        date.isBefore(today.subtract(const Duration(days: 365)))) {
      throw const AuthFailure(
        'Pilih tanggal kejadian dalam satu tahun terakhir hingga hari ini.',
      );
    }
    final photos = imageUrls.map(ImageUrl.normalizeInput).toList();
    if (photos.length > 3 || photos.any((url) => !ImageUrl.isValid(url))) {
      throw const AuthFailure(
        'Gunakan maksimal 3 tautan foto HTTPS yang valid.',
      );
    }
    return {
      'title': name,
      'description': details,
      'category': category,
      'incidentDate': Timestamp.fromDate(date),
      'imageUrls': photos,
    };
  }

  void _notice(Transaction tx, String ticket, String uid, String status) {
    final id = '$ticket-$uid-$status';
    tx.set(_firestore.collection('notifications').doc(id), {
      'id': id,
      'referenceId': ticket,
      'recipientUid': uid,
      'type': 'TIKET_KERUSAKAN',
      'title': 'Tiket kerusakan',
      'message': status,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<TicketModel> createTicket({
    String? requestId,
    required String reservationId,
<<<<<<< HEAD
    bool split = false,
=======
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
    required String title,
    required String description,
    required String category,
    required DateTime incidentDate,
    List<String> imageUrls = const [],
  }) async {
    final uid = _uid();
    final data = _editable(
      title: title,
      description: description,
      category: category,
      incidentDate: incidentDate,
      imageUrls: imageUrls,
    );
    final ref = _firestore
        .collection('tickets')
        .doc(requestId == null ? null : '${uid}_$requestId');
    return _firestore.runTransaction<TicketModel>(
      (transaction) async {
        final profile = (await transaction.get(
          _firestore.collection('users').doc(uid),
        )).data();
<<<<<<< HEAD
        if (profile?['role'] != 'RENTER') {
          throw const AuthFailure('Hanya penyewa yang dapat mengirim laporan.');
        }

        // Baca hanya koleksi yang sesuai jenis sewa. Membaca dokumen yang
        // tidak ada akan ditolak Rules, jadi jangan menebak dengan mencoba
        // kedua koleksi.
        final Map<String, dynamic> sourceData;
        if (split) {
          final booking = (await transaction.get(
            _firestore.collection('bookings').doc(reservationId),
          )).data();
          final members = [
            booking?['mainRenterId'] as String? ?? '',
            ...List<String>.from(booking?['roommateUids'] as List? ?? []),
          ];
          if (booking == null ||
              booking['bookingStatus'] != 'DISETUJUI' ||
              !members.contains(uid)) {
            throw const AuthFailure(
              'Pilih booking milikmu yang sudah disetujui pemilik kost.',
            );
          }
          sourceData = booking;
        } else {
          final reservation = (await transaction.get(
            _firestore.collection('reservations').doc(reservationId),
          )).data();
          if (reservation == null ||
              reservation['renterId'] != uid ||
              reservation['status'] != 'APPROVED') {
            throw const AuthFailure(
              'Pilih reservasi milikmu yang sudah disetujui pemilik kost.',
            );
          }
          sourceData = reservation;
        }

        // Gabungkan data dari sumber yang ditemukan
        final isSplit = split;
        final ownerId = sourceData['ownerId'] as String? ?? '';
        final kostId = (isSplit
            ? sourceData['kamarId']
            : sourceData['kostId']) as String? ?? '';
        final kostName = (isSplit
            ? sourceData['namaKost']
            : sourceData['kostName']) as String? ?? '';
        final photos = (data['imageUrls'] as List).cast<String>();
        final renterName = (profile!['name'] ?? profile['nama'] ?? '') as String;

        if (requestId != null) {
          final prior = (await transaction.get(ref)).data();
          if (prior != null) {
            // Tiket patungan memakai skema booking (judul/deskripsi/kategori/fotoUrl),
            // tiket solo memakai skema reservasi (title/description/.../imageUrls).
            final matches = isSplit
                ? prior['bookingId'] == reservationId &&
                      prior['judul'] == data['title'] &&
                      prior['deskripsi'] == data['description'] &&
                      prior['kategori'] == data['category'] &&
                      prior['fotoUrl'] == photos.firstOrNull
                : prior['renterId'] == uid &&
                      prior['reservationId'] == reservationId &&
                      prior['title'] == data['title'] &&
                      prior['description'] == data['description'] &&
                      prior['category'] == data['category'] &&
                      prior['incidentDate'] == data['incidentDate'] &&
                      listEquals(
                        prior['imageUrls'] as List?,
                        data['imageUrls'] as List?,
                      );
            if (!matches) {
=======
        final reservation = (await transaction.get(
          _firestore.collection('reservations').doc(reservationId),
        )).data();
        if (profile?['role'] != 'RENTER') {
          throw const AuthFailure('Hanya penyewa yang dapat mengirim laporan.');
        }
        if (reservation == null ||
            reservation['renterId'] != uid ||
            reservation['status'] != 'APPROVED') {
          throw const AuthFailure(
            'Pilih reservasi milikmu yang sudah disetujui pemilik kost.',
          );
        }
        if (requestId != null) {
          final prior = (await transaction.get(ref)).data();
          if (prior != null) {
            if (prior['renterId'] != uid ||
                prior['reservationId'] != reservationId ||
                prior['title'] != data['title'] ||
                prior['description'] != data['description'] ||
                prior['category'] != data['category'] ||
                prior['incidentDate'] != data['incidentDate'] ||
                !listEquals(
                  prior['imageUrls'] as List?,
                  data['imageUrls'] as List?,
                )) {
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
              throw const AuthFailure(
                'Laporan sebelumnya berbeda. Periksa riwayat.',
              );
            }
            return TicketModel.fromJson({...prior, 'id': ref.id});
          }
        }
<<<<<<< HEAD

        final values = isSplit
            ? <String, dynamic>{
                'id': ref.id,
                'bookingId': reservationId,
                'judul': data['title'],
                'deskripsi': data['description'],
                'kategori': data['category'],
                'fotoUrl': photos.firstOrNull,
                'ownerId': ownerId,
                'renterId': uid,
                'renterName': renterName,
                'kamarId': kostId,
                'namaKost': kostName,
                'status': 'MENUNGGU',
                'createdAt': FieldValue.serverTimestamp(),
              }
            : <String, dynamic>{
                ...data,
                'reservationId': reservationId,
                'ownerId': ownerId,
                'kostId': kostId,
                'kostName': kostName,
                'renterId': uid,
                'renterName': renterName,
                'status': 'PENDING',
                'ownerNote': null,
                'createdAt': FieldValue.serverTimestamp(),
                'updatedAt': FieldValue.serverTimestamp(),
              };
        transaction.set(ref, values);
        _notice(
          transaction,
          ref.id,
          ownerId,
          isSplit ? 'MENUNGGU' : 'PENDING',
        );
=======
        final values = <String, dynamic>{
          ...data,
          'reservationId': reservationId,
          'ownerId': reservation['ownerId'],
          'kostId': reservation['kostId'],
          'kostName': reservation['kostName'],
          'renterId': uid,
          'renterName': profile!['name'],
          'status': 'PENDING',
          'ownerNote': null,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        };
        transaction.set(ref, values);
        _notice(transaction, ref.id, reservation['ownerId'], 'PENDING');
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
        final now = DateTime.now();
        return TicketModel.fromJson({
          ...values,
          'id': ref.id,
          'createdAt': now,
          'updatedAt': now,
        });
      },
      timeout: _timeout,
      maxAttempts: 3,
    );
  }

  Future<TicketModel> updateTicket({
    required String id,
    required String title,
    required String description,
    required String category,
    required DateTime incidentDate,
    List<String>? imageUrls,
  }) async {
    final uid = _uid();
    final ref = _firestore.collection('tickets').doc(id);
    return _firestore.runTransaction<TicketModel>(
      (transaction) async {
        final old = (await transaction.get(ref)).data();
        if (old == null || old['renterId'] != uid) {
          throw const AuthFailure(
            'Laporan tidak ditemukan atau bukan milik akun ini.',
          );
        }
        if (old['status'] != 'PENDING') {
          throw const AuthFailure(
            'Laporan yang sudah diproses tidak dapat diedit.',
          );
        }
        final changes = {
          ..._editable(
            title: title,
            description: description,
            category: category,
            incidentDate: incidentDate,
            imageUrls: imageUrls ?? List<String>.from(old['imageUrls'] as List),
          ),
          'updatedAt': FieldValue.serverTimestamp(),
        };
        transaction.update(ref, changes);
        return TicketModel.fromJson({
          ...old,
          ...changes,
          'id': id,
          'updatedAt': DateTime.now(),
        });
      },
      timeout: _timeout,
      maxAttempts: 3,
    );
  }

  Future<void> deleteTicket(String id) async {
    final uid = _uid();
    final ref = _firestore.collection('tickets').doc(id);
    await _firestore.runTransaction<void>(
      (transaction) async {
        final old = (await transaction.get(ref)).data();
        if (old == null || old['renterId'] != uid) {
          throw const AuthFailure(
            'Laporan tidak ditemukan atau bukan milik akun ini.',
          );
        }
<<<<<<< HEAD
        if (!['PENDING', 'MENUNGGU'].contains(old['status'])) {
=======
        if (old['status'] != 'PENDING') {
>>>>>>> 70265f373e1598a3d03bf912c7b29f738aefd322
          throw const AuthFailure(
            'Laporan yang sudah diproses tidak dapat dihapus.',
          );
        }
        transaction.delete(ref);
      },
      timeout: _timeout,
      maxAttempts: 3,
    );
  }

  Future<TicketModel> updateStatus(
    String id,
    String status, {
    String? ownerNote,
  }) async {
    final uid = _uid();
    if (ownerNote != null && ownerNote.trim().length > 2000) {
      throw const AuthFailure('Catatan maksimal 2000 karakter.');
    }
    final ref = _firestore.collection('tickets').doc(id);
    return _firestore.runTransaction<TicketModel>(
      (transaction) async {
        final old = (await transaction.get(ref)).data();
        if (old == null || old['ownerId'] != uid) {
          throw const AuthFailure(
            'Laporan tidak ditemukan atau bukan milik akun ini.',
          );
        }
        if (old['status'] == status) {
          return TicketModel.fromJson({...old, 'id': id});
        }
        if (!((old['status'] == 'PENDING' && status == 'IN_PROGRESS') ||
            (old['status'] == 'IN_PROGRESS' && status == 'DONE'))) {
          throw const AuthFailure(
            'Proses laporan dari Menunggu ke Diproses, lalu Selesai.',
          );
        }
        final changes = <String, dynamic>{
          'status': status,
          'updatedAt': FieldValue.serverTimestamp(),
          if (ownerNote != null) 'ownerNote': ownerNote.trim(),
        };
        transaction.update(ref, changes);
        _notice(transaction, id, old['renterId'], status);
        return TicketModel.fromJson({
          ...old,
          ...changes,
          'id': id,
          'updatedAt': DateTime.now(),
        });
      },
      timeout: _timeout,
      maxAttempts: 3,
    );
  }

  static String errorMessage(Object error) {
    if (error is AuthFailure) return error.message;
    if (error is TimeoutException) {
      return 'Koneksi lambat. Periksa daftar laporan sebelum mencoba lagi.';
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' =>
          'Akses laporan ditolak. Silakan login kembali atau hubungi pengelola.',
        'unavailable' =>
          'Tidak dapat terhubung. Periksa koneksi internet kamu.',
        'aborted' => 'Laporan berubah saat diproses. Silakan muat ulang.',
        _ => 'Laporan gagal diproses. Silakan coba kembali.',
      };
    }
    return 'Laporan gagal diproses. Silakan coba kembali.';
  }
}
