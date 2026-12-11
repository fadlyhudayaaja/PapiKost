import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:math' as math;

import '../../core/config/local_firebase.dart';
import '../../core/config/cloudinary_config.dart';
import 'auth_repository.dart';
import 'cloudinary_repository.dart';
import 'reservation_repository.dart';

class RoommateCandidate {
  const RoommateCandidate(this.uid, this.nama, this.email);
  final String uid, nama, email;
}

class PendingRoomApplication extends AuthFailure {
  const PendingRoomApplication(this.bookingId)
    : super('Pengajuan Anda untuk kamar ini masih menunggu jawaban teman.');

  final String bookingId;
}

class BookingSummary {
  const BookingSummary({
    this.id = '',
    this.fromReservation = false,
    this.photo = '',
    this.roommates = const [],
    this.address = '',
    this.city = '',
    this.ownerName = '',
    this.notes = '',
    this.facilities = const [],
    this.end,
    required this.name,
    required this.renter,
    required this.status,
    required this.people,
    required this.months,
    required this.monthlyShare,
    required this.start,
  });

  final bool fromReservation;
  final String id, name, renter, status, photo;
  final String address, city, ownerName, notes;
  final List<String> roommates, facilities;
  final DateTime? end;
  final int people, months;
  final double monthlyShare;
  final DateTime? start;

  String get statusLabel => switch (status) {
    'MENUNGGU_TEMAN' => 'Menunggu jawaban teman',
    'MENUNGGU_OWNER' => 'Menunggu konfirmasi pemilik',
    'DITOLAK' => 'Ditolak',
    'DISETUJUI' => 'Disetujui',
    _ => status,
  };

  factory BookingSummary.fromMap(
    Map<String, dynamic> data, {
    String? documentId,
  }) {
    final details = data['roomDetails'] as Map?;
    final roommates = [
      for (final m in (data['roommates'] as List? ?? const []))
        if (m is Map && m['nama'] is String) m['nama'] as String,
    ];
    return BookingSummary(
      id: documentId ?? data['id'] as String? ?? '',
      notes: data['notes'] as String? ?? '',
      address: details?['alamat'] as String? ?? '',
      city: details?['daerah'] as String? ?? '',
      ownerName: details?['ownerName'] as String? ?? '',
      facilities: List<String>.from(details?['fasilitas'] as List? ?? const []),
      photo: data['fotoKamar'] as String? ?? '',
      roommates: roommates,
      end: (data['checkOutDate'] as Timestamp?)?.toDate().toUtc(),
      name: data['namaKost'] as String? ?? '',
      renter: data['mainRenterName'] as String? ?? '',
      status: data['bookingStatus'] as String? ?? '',
      people: 1 + roommates.length,
      months: (data['durasiBulan'] as num?)?.toInt() ?? 0,
      monthlyShare: (data['hargaPerOrang'] as num?)?.toDouble() ?? 0,
      start: (data['checkInDate'] as Timestamp?)?.toDate().toUtc(),
    );
  }
}

class ReviewParticipant {
  const ReviewParticipant(
    this.uid,
    this.available,
    this.name,
    this.email,
    this.phone,
    this.job,
    this.city,
  );
  final String uid, name, email, phone, job, city;
  final bool available;
  factory ReviewParticipant.fromMap(Map<String, dynamic> p) =>
      ReviewParticipant(
        p['uid'],
        p['available'],
        p['nama'] ?? '',
        p['email'] ?? '',
        p['noHp'] ?? '',
        p['pekerjaan'] ?? '',
        p['kotaAsal'] ?? '',
      );
}

class BookingRepository {
  BookingRepository(this.config, {ReservationRepository? reservations})
    : _reservations = reservations ?? ReservationRepository.instance;
  final ReservationRepository _reservations;
  final CloudinaryConfig config;

  /// Tanggal sewa disimpan sebagai tengah malam UTC. WIB (UTC+7) berada
  /// 7 jam lebih maju, sehingga kamar baru dilepas saat hari check-out
  /// dimulai di zona waktu pengguna.
  static const _wibOffset = Duration(hours: 7);

  String get _uid =>
      appAuth.currentUser?.uid ??
      (throw const AuthFailure('Silakan masuk kembali.'));
  CollectionReference<Map<String, dynamic>> get _bookings =>
      appFirestore.collection('bookings');

  Future<void> publishDirectoryEntry() async {
    final user = appAuth.currentUser;
    final email = user?.email?.trim().toLowerCase();
    if (user == null || email == null || email.isEmpty) {
      throw const AuthFailure('Silakan masuk kembali.');
    }
    final p = (await appFirestore.collection('users').doc(user.uid).get())
        .data();
    final nama = p?['name'] as String?;
    if (nama == null || nama.isEmpty) {
      throw const AuthFailure('Lengkapi profil akun terlebih dahulu.');
    }
    await appFirestore
        .collection('roommateDirectory')
        .doc(email)
        .set({'uid': user.uid, 'nama': nama});
  }

  Future<RoommateCandidate> lookup(String email) async {
    final key = email.trim().toLowerCase();
    if (key.contains('/') || key.length > 254 || !key.contains('@')) {
      throw const AuthFailure('Periksa email teman.');
    }
    // Direktori hanya berisi uid + nama sehingga aman dibaca renter terverifikasi.
    // Query langsung ke koleksi users tidak dipakai: rules melarang list dan
    // dokumen user memuat referensi identitas tersegel.
    final dir = await appFirestore
        .collection('roommateDirectory')
        .doc(key)
        .get(const GetOptions(source: Source.server));
    final d = dir.data();
    if (!dir.exists || d == null) {
      throw const AuthFailure(
        'Teman tidak ditemukan. Pastikan email benar dan teman sudah '
        'terverifikasi sebagai penyewa.',
      );
    }
    final uid = d['uid'] as String?;
    final nama = d['nama'] as String?;
    if (uid == null || nama == null) {
      throw const AuthFailure('Data teman tidak lengkap. Coba lagi.');
    }
    if (uid == _uid) {
      throw const AuthFailure('Teman belum tersedia untuk diundang.');
    }
    return RoommateCandidate(uid, nama, key);
  }

  void _shareProfile(
    Transaction tx,
    DocumentReference<Map<String, dynamic>> booking,
    String uid,
    Map<String, dynamic> profile,
  ) {
    final docs = profile['dokumen'] as Map? ?? {};
    tx.set(booking.collection('reviewCards').doc(uid), {
      'uid': uid,
      'available': true,
      'nama': profile['name'],
      'email': profile['email'],
      'noHp': profile['phone'],
      'pekerjaan': profile['pekerjaan'] ?? '',
      'kotaAsal': profile['kotaAsal'] ?? '',
      for (final kind in ['ktp', 'kk'])
        if (CloudinaryConfig.isReviewDocument(docs['${kind}Url'] ?? ''))
          kind: docs['${kind}Url'],
    });
  }

  void _notice(
    Transaction tx,
    String ref,
    String uid,
    String type,
    String status, {
    num? share,
  }) {
    final id = '$ref-$uid-$status';
    tx.set(appFirestore.collection('notifications').doc(id), {
      'id': id,
      'referenceId': ref,
      'recipientUid': uid,
      'type': type,
      'title': type == 'INVITE_PATUNGAN'
          ? 'Undangan sewa patungan'
          : type == 'TIKET_KERUSAKAN'
          ? 'Tiket kerusakan'
          : 'Pengajuan sewa',
      'message': status,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      if (share != null) ...{'inviteStatus': 'PENDING', 'hargaPerOrang': share},
    });
  }

  Future<String> submit({
    required String requestId,
    required String roomId,
    required bool split,
    required int months,
    required DateTime start,
    required double price,
    required List<RoommateCandidate> friends,
    required String notes,
  }) async {
    if (!split) {
      if (friends.isNotEmpty) {
        throw const AuthFailure('Sewa solo hanya untuk satu penyewa.');
      }
      try {
        final reservation = await _reservations.createReservation(
          kostId: roomId,
          isSplitBill: false,
          requestId: requestId,
          months: months,
          expectedMonthlyPrice: price,
          checkInDate: start,
          notes: notes,
        );
        return switch (reservation.status) {
          'APPROVED' => 'DISETUJUI',
          'REJECTED' => 'DITOLAK',
          _ => 'MENUNGGU_OWNER',
        };
      } catch (error) {
        throw AuthFailure(ReservationRepository.errorMessage(error));
      }
    }
    final uid = _uid;
    final ref = _bookings.doc('${uid}_$requestId');
    final day = DateTime.utc(start.year, start.month, start.day);
    final last = DateTime.utc(day.year, day.month + months + 1, 0);
    final end = DateTime.utc(
      last.year,
      last.month,
      math.min(day.day, last.day),
    );
    return appFirestore.runTransaction((tx) async {
      final existing = (await tx.get(ref)).data();
      if (existing != null) {
        if (existing['kamarId'] != roomId ||
            existing['durasiBulan'] != months ||
            existing['hargaDasar'] != price ||
            existing['checkInDate'] != Timestamp.fromDate(day) ||
            existing['notes'] != notes ||
            (existing['roommateUids'] as List).join(',') !=
                friends.map((m) => m.uid).join(',')) {
          throw const AuthFailure(
            'Permintaan sebelumnya berbeda. Periksa riwayat.',
          );
        }
        return existing['bookingStatus'] as String;
      }      final profile = appFirestore.collection('users').doc(uid);
      final applicant = (await tx.get(profile)).data()!;
      final name = applicant['name'];
      final k = (await tx.get(
        appFirestore.collection('kost').doc(roomId),
      )).data()!;
      final share = price / (1 + friends.length);
      tx.set(ref, {
        'schema': 2,
        'mainRenterId': uid,
        'mainRenterName': name,
        'ownerId': k['ownerId'],
        'kamarId': roomId,
        'namaKost': k['name'],
        'fotoKamar': (k['imageUrls'] as List).firstOrNull ?? '',
        'durasiBulan': months,
        'checkInDate': Timestamp.fromDate(day),
        'checkOutDate': Timestamp.fromDate(end),
        'hargaDasar': price,
        'hargaPerOrang': share,
        'notes': notes,
        'accepted': [],
        'roommates': [
          for (final f in friends) {'uid': f.uid, 'nama': f.nama},
        ],
        'roommateUids': [for (final f in friends) f.uid],
        'bookingStatus': 'MENUNGGU_TEMAN',
        'createdAt': FieldValue.serverTimestamp(),
      });
      _shareProfile(tx, ref, uid, applicant);
      tx.set(profile.collection('bookingLocks').doc(roomId), {
        'bookingId': ref.id,
      });
      for (final f in friends) {
        _notice(
          tx,
          ref.id,
          f.uid,
          'INVITE_PATUNGAN',
          'MENUNGGU_TEMAN',
          share: share,
        );
      }
      return 'MENUNGGU_TEMAN';
    }).onError<FirebaseException>((error, stack) async {
      if (error.code != 'permission-denied') {
        Error.throwWithStackTrace(error, stack);
      }
      // Cek apakah ada booking aktif atau lock yang memblokir
      try {
        final locks = await appFirestore
            .collection('users')
            .doc(uid)
            .collection('bookingLocks')
            .doc(roomId)
            .get(const GetOptions(source: Source.server));
        if (locks.exists) {
          final bookingId = locks.data()?['bookingId'] as String?;
          if (bookingId != null) {
            final booking = (await appFirestore
                    .collection('bookings')
                    .doc(bookingId)
                    .get(const GetOptions(source: Source.server)))
                .data();
            final status = booking?['bookingStatus'];
            if (status == 'DISETUJUI') {
              throw const AuthFailure(
                'Kamu masih memiliki sewa aktif di kos ini. Lihat Riwayat Sewa untuk detailnya.',
              );
            } else if (status == 'MENUNGGU_OWNER' || status == 'MENUNGGU_TEMAN') {
              throw const AuthFailure(
                'Pengajuan patungan untuk kos ini masih dalam proses. Periksa Riwayat Sewa.',
              );
            }
          }
        }
      } catch (e) {
        if (e is AuthFailure) rethrow;
      }
      throw const AuthFailure(
        'Pengajuan tidak dapat diproses. Kamu mungkin sudah memiliki sewa aktif di kos ini.',
      );
    });
  }

  Future<void> report({
    required String bookingId,
    required String requestId,
    required String title,
    required String description,
    required String category,
    String? photo,
  }) async {
    final uid = _uid;
    final ref = appFirestore.collection('tickets').doc('${uid}_$requestId');
    await appFirestore.runTransaction((tx) async {
      final b = (await tx.get(_bookings.doc(bookingId))).data()!;
      final existing = (await tx.get(ref)).data();
      if (existing != null) {
        if (existing['bookingId'] != bookingId ||
            existing['judul'] != title.trim() ||
            existing['deskripsi'] != description.trim() ||
            existing['kategori'] != category ||
            existing['fotoUrl'] != photo) {
          throw const AuthFailure('Permintaan laporan sudah digunakan.');
        }
        return;
      }
      final name = (await tx.get(
        appFirestore.collection('users').doc(uid),
      )).get('name');
      tx.set(ref, {
        'id': ref.id,
        'bookingId': bookingId,
        'judul': title.trim(),
        'deskripsi': description.trim(),
        'kategori': category,
        'fotoUrl': photo,
        'ownerId': b['ownerId'],
        'renterId': uid,
        'renterName': name,
        'kamarId': b['kamarId'],
        'namaKost': b['namaKost'],
        'status': 'MENUNGGU',
        'createdAt': FieldValue.serverTimestamp(),
      });
      _notice(tx, ref.id, b['ownerId'], 'TIKET_KERUSAKAN', 'MENUNGGU');
    });
  }

  Future<void> advanceTicket(
    String ticketId,
    String status,
    String? note,
  ) async {
    final ref = appFirestore.collection('tickets').doc(ticketId);
    await appFirestore.runTransaction((tx) async {
      final d = (await tx.get(ref)).data()!;
      if (d['status'] == status) return;
      tx.update(ref, {
        'status': status,
        'ownerNote': note?.trim() ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _notice(tx, ticketId, d['renterId'], 'TIKET_KERUSAKAN', status);
    });
  }

  Future<void> answer(String bookingId, String decision, {String? noticeId}) async {
    if (!['ACC', 'TOLAK'].contains(decision)) {
      throw const AuthFailure('Jawaban tidak valid.');
    }
    try {
      await _respond(bookingId, decision, noticeId: noticeId);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        if (decision == 'ACC') await _checkOwnRoomApplication(bookingId);
        throw const AuthFailure('Firestore menolak jawaban. Periksa kelayakan akun, sewa aktif, dan izin undangan.');
      }
      if (e.code == 'unavailable') {
        throw const AuthFailure('Hubungkan perangkat ke internet untuk menjawab undangan.');
      }
      rethrow;
    }
  }

  Future<void> _checkOwnRoomApplication(String invitationId) async {
    const server = GetOptions(source: Source.server);
    try {
      final invite = (await _bookings.doc(invitationId).get(server)).data();
      if (invite == null || invite['bookingStatus'] != 'MENUNGGU_TEMAN') return;
      final own = await _bookings
          .where('mainRenterId', isEqualTo: _uid)
          .where('kamarId', isEqualTo: invite['kamarId'])
          .get(server);
      for (final doc in own.docs) {
        final b = doc.data();
        if (doc.id != invitationId && b['schema'] == 2 &&
            b['bookingStatus'] == 'MENUNGGU_TEMAN') {
          throw PendingRoomApplication(doc.id);
        }
      }
    } on FirebaseException {
      // Preserve the original denial if the diagnostic read is unavailable.
    }
  }

  Future<void> cancelInvitations(String bookingId) =>
      _respond(bookingId, 'BATAL');

  Future<void> _respond(String bookingId, String decision, {String? noticeId}) async {
    final uid = _uid, ref = _bookings.doc(bookingId);
    await appFirestore.runTransaction((tx) async {
      final cancelling = decision == 'BATAL';
      final invite = appFirestore.collection('notifications').doc(
        noticeId ?? '$bookingId-$uid-MENUNGGU_TEMAN',
      );
      if (!cancelling) {
        final n = (await tx.get(invite)).data();
        if (n == null || n['recipientUid'] != uid || n['referenceId'] != bookingId ||
            n['type'] != 'INVITE_PATUNGAN') {
          throw const AuthFailure('Undangan tidak tersedia.');
        }
        if (n['inviteStatus'] == decision) return;
        if (n['inviteStatus'] != 'PENDING') {
          throw const AuthFailure('Undangan sudah dijawab atau ditutup.');
        }
      }
      final b = (await tx.get(ref)).data();
      if (b == null || b['schema'] != 2) {
        throw const AuthFailure('Minta pemohon mengirim undangan baru.');
      }
      if (cancelling && b['mainRenterId'] != uid) {
        throw const AuthFailure(
          'Hanya pemohon yang dapat membatalkan undangan.',
        );
      }
      if (cancelling && b['cancelledBy'] == uid) return;
      final accepted = List<String>.from(b['accepted'] ?? []);
      if (accepted.contains(uid) && decision == 'ACC') {
        tx.update(invite, {'inviteStatus': decision, 'isRead': true});
        return;
      }
      if (b['bookingStatus'] != 'MENUNGGU_TEMAN') {
        throw const AuthFailure('Undangan sudah ditutup.');
      }
      if (decision == 'ACC') {
        final p = (await tx.get(
          appFirestore.collection('users').doc(uid),
        )).data()!;
        _shareProfile(tx, ref, uid, p);
        accepted.add(uid);
        tx.set(appFirestore.doc('users/$uid/bookingLocks/${b['kamarId']}'), {
          'bookingId': bookingId,
        });
      }
      final status = decision != 'ACC'
          ? 'DITOLAK'
          : accepted.length == (b['roommateUids'] as List).length
          ? 'MENUNGGU_OWNER'
          : 'MENUNGGU_TEMAN';
      tx.update(ref, {
        'accepted': accepted,
        if (decision == 'ACC')
          'lockedMembers': [...?b['lockedMembers'] as List?, uid],
        'bookingStatus': status,
        if (cancelling) 'cancelledBy': uid,
      });
      if (!cancelling) {
        tx.update(
          invite,
          {'inviteStatus': decision, 'isRead': true},
        );
      }
      if (decision == 'ACC') {
        final id = '$bookingId-$uid-ACC';
        tx.set(appFirestore.collection('notifications').doc(id), {
          'id': id, 'referenceId': bookingId, 'recipientUid': b['mainRenterId'],
          'type': 'JAWABAN_PATUNGAN', 'title': 'Undangan patungan diterima',
          'message': 'Teman menerima undangan sewa ${b['namaKost']}.',
          'createdAt': FieldValue.serverTimestamp(), 'isRead': false,
        });
      }
      if (status == 'MENUNGGU_OWNER') {
        _notice(tx, bookingId, b['ownerId'], 'BOOKING', status);
      }
      if (status == 'DITOLAK') {
        _unlockMembers(tx, b);
        tx.delete(
          appFirestore
              .collection('users')
              .doc(b['mainRenterId'])
              .collection('bookingLocks')
              .doc(b['kamarId']),
        );
        for (final member in [b['mainRenterId'], ...b['roommateUids']]) {
          if (member != uid) _notice(tx, bookingId, member, 'BOOKING', status);
          if (member != uid &&
              member != b['mainRenterId'] &&
              !accepted.contains(member)) {
            final memberNoticeId = noticeId == '$bookingId-$uid'
                ? '$bookingId-$member'
                : '$bookingId-$member-MENUNGGU_TEMAN';
            tx.update(appFirestore.collection('notifications').doc(memberNoticeId), {
              'inviteStatus': 'DITUTUP',
            });
          }
        }
      }
    });
  }

  void _unlockMembers(Transaction tx, Map<String, dynamic> booking) {
    for (final uid in booking['lockedMembers'] as List? ?? const []) {
      tx.delete(
        appFirestore.doc('users/$uid/bookingLocks/${booking['kamarId']}'),
      );
    }
  }

  Future<List<ReviewParticipant>> review(String id, {bool solo = false}) async {
    final b =
        (await appFirestore
                .collection(solo ? 'reservations' : 'bookings')
                .doc(id)
                .get(const GetOptions(source: Source.server)))
            .data()!;
    if (solo) {
      return [
        ReviewParticipant(
          b['renterId'],
          true,
          b['renterName'],
          b['renterEmail'] ?? '',
          b['renterPhone'] ?? '',
          '',
          '',
        ),
      ];
    }
    final people = [
      {'uid': b['mainRenterId'], 'nama': b['mainRenterName']},
      ...b['roommates'],
    ];
    return Future.wait(
      people.map((m) async {
        final d =
            (await _bookings
                    .doc(id)
                    .collection('reviewCards')
                    .doc(m['uid'])
                    .get(const GetOptions(source: Source.server)))
                .data();
        return d == null
            ? ReviewParticipant(m['uid'], true, m['nama'], '', '', '', '')
            : ReviewParticipant.fromMap(d);
      }),
    );
  }

  Future<Uint8List> document(
    String bookingId,
    String uid,
    String kind, {
    bool solo = false,
  }) async {
    if (['ktp', 'kk'].contains(kind)) {
      final ref = appFirestore
          .collection(solo ? 'reservations' : 'bookings')
          .doc(bookingId)
          .collection('reviewCards')
          .doc(uid);
      return CloudinaryRepository.instance.readReviewDocument(ref, kind);
    }
    throw const AuthFailure(
      'Dokumen privat memerlukan peninjauan langsung oleh pengelola.',
    );
  }

  Future<void> decide(String bookingId, bool approve) async {
    final ref = _bookings.doc(bookingId);
    final status = approve ? 'DISETUJUI' : 'DITOLAK';
    final owner = _uid;
    try {
      await appFirestore.runTransaction((tx) async {
        final b = (await tx.get(ref)).data()!;

        if (b['ownerId'] != owner) throw const AuthFailure('Akses ditolak.');
        if (b['bookingStatus'] == status) return;
        if (b['bookingStatus'] != 'MENUNGGU_OWNER') {
          throw const AuthFailure('Pengajuan sudah berubah.');
        }
        if (approve) {
          final kost = appFirestore.collection('kost').doc(b['kamarId']);
          final listing = (await tx.get(kost)).data()!;
          final available = listing['availableRooms'] as int;
          if (available < 1) throw const AuthFailure('Kamar sudah penuh.');
          tx.update(kost, {
            'availableRooms': available - 1,
            'lastSplitBookingId': bookingId,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          if (available == 1 && listing.containsKey('kapasitas')) {
            tx.update(appFirestore.collection('rooms').doc(kost.id), {
              'isAvailable': false,
            });
          }
        } else {
          _unlockMembers(tx, b);
          tx.delete(
            appFirestore
                .collection('users')
                .doc(b['mainRenterId'])
                .collection('bookingLocks')
                .doc(b['kamarId']),
          );
        }
        tx.update(ref, {
          'bookingStatus': status,
          if (approve) 'inventoryHeld': true,
        });
        for (final uid in [b['mainRenterId'], ...b['roommateUids']]) {
          _notice(tx, bookingId, uid, 'BOOKING', status);
        }
      });
    } on FirebaseException catch (error) {
      if (!['permission-denied', 'aborted'].contains(error.code)) rethrow;
      final latest = (await ref.get(
        const GetOptions(source: Source.server),
      )).data();
      if (_uid != owner ||
          latest?['ownerId'] != owner ||
          latest?['bookingStatus'] != status) {
        rethrow;
      }
    }
  }

  Stream<bool> pendingReview(
    String bookingId,
    String owner, {
    bool solo = false,
  }) => appFirestore
      .collection(solo ? 'reservations' : 'bookings')
      .doc(bookingId)
      .snapshots(includeMetadataChanges: true)
      .map(
        (s) =>
            !s.metadata.isFromCache &&
            s.data()?['ownerId'] == owner &&
            s.data()?[solo ? 'status' : 'bookingStatus'] ==
                (solo ? 'PENDING' : 'MENUNGGU_OWNER'),
      );

  Stream<List<BookingSummary>> myRooms(String uid) {
    final approved = appFirestore
        .collection('bookings')
        .where('bookingStatus', isEqualTo: 'DISETUJUI');
    Stream<List<BookingSummary>> rows(Query<Map<String, dynamic>> query) =>
        query.snapshots().map(
          (s) => [
            for (final d in s.docs)
              BookingSummary.fromMap(d.data(), documentId: d.id),
          ],
        );
    final bookings = combineRooms(
      rows(approved.where('mainRenterId', isEqualTo: uid)),
      rows(approved.where('roommateUids', arrayContains: uid)),
    );
    final solo = _reservations.watchForRenter(uid).map((items) {
      final result = <BookingSummary>[];
      for (final item in items) {
        final start = item.checkInDate.toUtc();
        final end = item.checkOutDate?.toUtc();
        if (item.status != 'APPROVED' || item.isSplitBill || end == null) {
          continue;
        }
        final months = (end.year - start.year) * 12 + end.month - start.month;
        if (months < 1) continue;
        result.add(
          BookingSummary(
            id: item.id,
            fromReservation: true,
            name: item.kostName,
            address: item.kostAddress,
            photo: item.kostImageUrl ?? '',
            renter: item.renterName,
            status: 'DISETUJUI',
            people: 1,
            months: months,
            monthlyShare: item.totalPrice / months,
            start: start,
            end: end,
          ),
        );
      }
      return result;
    });
    return combineRooms(bookings, solo);
  }

  Future<void> _releaseExpired(String owner) async {
    final due = await _bookings
        .where('ownerId', isEqualTo: owner)
        .where('bookingStatus', isEqualTo: 'DISETUJUI')
        .where('inventoryHeld', isEqualTo: true)
        .where(
          'checkOutDate',
          isLessThanOrEqualTo: Timestamp.fromDate(
            DateTime.now().toUtc().add(_wibOffset),
          ),
        )
        .limit(25)
        .get(const GetOptions(source: Source.server));
    for (final entry in due.docs) {
      await appFirestore.runTransaction((tx) async {
        final b = (await tx.get(entry.reference)).data();
        if (b == null || b['inventoryHeld'] != true) return;
        final ref = appFirestore.collection('kost').doc(b['kamarId']);
        final k = (await tx.get(ref)).data()!;
        tx.update(ref, {
          'availableRooms': k['availableRooms'] + 1,
          'lastReleasedBookingId': entry.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (k['availableRooms'] == 0 && k.containsKey('kapasitas')) {
          tx.update(appFirestore.collection('rooms').doc(ref.id), {
            'isAvailable': true,
          });
        }
        tx.update(entry.reference, {'inventoryHeld': false});
        _unlockMembers(tx, b);
        tx.delete(
          appFirestore
              .collection('users')
              .doc(b['mainRenterId'])
              .collection('bookingLocks')
              .doc(b['kamarId']),
        );
      });
    }
  }

  Stream<List<BookingSummary>> watch(String uid, {required bool owner}) async* {
    if (owner) await _releaseExpired(uid);
    final bookings = appFirestore.collection('bookings');
    if (!owner) {
      Stream<List<BookingSummary>> rows(Query<Map<String, dynamic>> query) =>
          query
              .orderBy('createdAt', descending: true)
              .snapshots()
              .map(
                (snapshot) => snapshot.docs
                    .map(
                      (d) => BookingSummary.fromMap(d.data(), documentId: d.id),
                    )
                    .toList(),
              );
      yield* combineRooms(
        rows(bookings.where('mainRenterId', isEqualTo: uid)),
        rows(
          bookings
              .where('schema', isEqualTo: 2)
              .where('roommateUids', arrayContains: uid),
        ),
      );
      return;
    }
    final query = bookings
        .where('ownerId', isEqualTo: uid)
        .where('bookingStatus', isEqualTo: 'MENUNGGU_OWNER');
    yield* query
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => BookingSummary.fromMap(d.data(), documentId: d.id))
              .toList(),
        );
  }
}

// Wait for both initial snapshots; a removed result must disappear on the next emission.
Stream<List<BookingSummary>> combineRooms(
  Stream<List<BookingSummary>> main,
  Stream<List<BookingSummary>> shared,
) {
  final controller = StreamController<List<BookingSummary>>();
  final lists = <List<BookingSummary>?>[null, null];
  final subscriptions = <StreamSubscription<List<BookingSummary>>>[];
  var completed = 0;
  void listen(int index, Stream<List<BookingSummary>> source) {
    subscriptions.add(
      source.listen(
        (items) {
          lists[index] = items;
          if (lists.any((list) => list == null)) return;
          final byId = {
            for (final list in lists)
              for (final item in list!) (item.fromReservation, item.id): item,
          };
          final merged = byId.values.toList()
            ..sort((a, b) => a.name.compareTo(b.name));
          controller.add(merged);
        },
        onError: (Object error, StackTrace trace) {
          lists[index] = null;
          controller.addError(error, trace);
        },
        onDone: () {
          if (++completed == 2) controller.close();
        },
      ),
    );
  }

  controller.onListen = () {
    listen(0, main);
    listen(1, shared);
  };
  controller.onCancel = () async {
    await Future.wait(subscriptions.map((s) => s.cancel()));
  };
  return controller.stream;
}
