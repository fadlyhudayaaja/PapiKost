import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:papikost_mobile/core/services/identity_document_cipher.dart';
import 'package:flutter/widgets.dart';
import 'package:papikost_mobile/core/config/cloudinary_config.dart';
import 'package:papikost_mobile/core/config/local_firebase.dart';
import 'package:papikost_mobile/data/repositories/booking_repository.dart';
import 'package:papikost_mobile/data/repositories/auth_repository.dart';
import 'package:papikost_mobile/data/repositories/cloudinary_repository.dart';
import 'package:papikost_mobile/data/repositories/admin_user_repository.dart';
import 'package:papikost_mobile/data/repositories/reservation_repository.dart';
import 'package:papikost_mobile/data/models/picked_photo.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

// Manual Flutter integration entry point for the dedicated Auth/Firestore emulators.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode || !const bool.fromEnvironment('SPARK_EMULATOR_TEST')) {
    throw StateError('Dedicated debug emulator build required.');
  }
  void expect(Object? actual, Object? expected) {
    if (actual != expected) {
      throw StateError('Expected $expected, received $actual');
    }
  }

  try {
    await initializeFirebase(useEmulators: true);
    expect(localEmulators, true);
    Future<void> login(String name) async {
      await appAuth.signOut();
      await appAuth.signInWithEmailAndPassword(
        email: 'spark-$name@example.test',
        password: 'fixture-only-12345',
      );
    }

    final repo = BookingRepository(const CloudinaryConfig());
    await login('friend');
    await repo.publishDirectoryEntry();
    await login('main');
    const liveDemo = bool.fromEnvironment('SPARK_LIVE_DEMO_UPLOAD');
    const server = GetOptions(source: Source.server);
    final media = CloudinaryRepository.instance;
    final urls = <String, String>{};
    final photos = <String, PickedPhoto>{};
    String? solo;
    if (liveDemo) {
      photos['ktp'] = await CloudinaryRepository.demoDocument();
      photos['kk'] = CloudinaryRepository.photoFromBytes(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jWWQAAAAASUVORK5CYII=',
        ),
      );
      for (final kind in ['ktp', 'kk']) {
        final url = await media.uploadPhoto(
          photos[kind]!,
          PhotoPurpose.identity,
        );
        final ref = IdentityDocumentRef.parse(url)!;
        final id = ref.id;
        final entry = (await appFirestore.doc('mediaUploads/$id').get(server))
            .data()!;
        expect(entry['secure_url'], ref.deliveryUrl);
        expect(entry['public_id'], 'papikost/sealedidentity/spark-main/$id');
        urls['${kind}Url'] = url;
        debugPrint('SPARK_DEMO $kind ${entry['public_id']}');
      }
      expect(urls.values.toSet().length, 2);
      await AuthRepository.instance.submitIdentity('spark-main', {
        ...urls,
        'dokumenPendukungUrl': null,
      });
      await login('admin');
      final applicant = (await AdminUserRepository.instance
          .applicant('spark-main')
          .first)!;
      expect(applicant.verificationStatus, 'MENUNGGU_VERIFIKASI');
      for (final key in urls.keys) {
        expect(applicant.dokumen[key] == urls[key], true);
        expect(
          listEquals(
            await media.readPrivatePhoto(urls[key]!),
            photos[key.substring(0, key.length - 3)]!.bytes,
          ),
          true,
        );
      }
      await AdminUserRepository.instance.review(applicant, approve: true);
      await login('main');
      final profile = (await appFirestore.doc('users/spark-main').get(server))
          .data()!;
      expect(profile['verificationStatus'], 'TERVERIFIKASI');
      expect(profile['dokumen']['kkUrl'] == urls['kkUrl'], true);
      expect(profile['dokumen']['ktpUrl'] == urls['ktpUrl'], true);
      solo = (await ReservationRepository.instance.createReservation(
        kostId: 'spark-solo',
        isSplitBill: false,
        checkInDate: DateTime.now(),
        months: 1,
      )).id;
    }
    final friend = await repo.lookup('spark-friend@example.test');
    final id = const Uuid().v4(), booking = 'spark-main_$id';
    expect(
      await repo.submit(
        requestId: id,
        roomId: 'spark-room',
        split: true,
        months: 1,
        start: DateTime.now().toUtc().add(const Duration(hours: 7)),
        price: 900000,
        friends: [friend],
        notes: '',
      ),
      'MENUNGGU_TEMAN',
    );
    await login('friend');
    await repo.answer(booking, 'ACC');
    await login('owner');
    expect((await repo.review(booking)).length, 2);
    if (liveDemo) {
      for (final kind in ['ktp', 'kk']) {
        expect(
          listEquals(
            await repo.document(booking, 'spark-main', kind),
            photos[kind]!.bytes,
          ),
          true,
        );
        expect(
          listEquals(
            await repo.document(solo!, 'spark-main', kind, solo: true),
            photos[kind]!.bytes,
          ),
          true,
        );
      }
    }
    await Future.wait([repo.decide(booking, true), repo.decide(booking, true)]);
    expect(
      (await appFirestore.doc('kost/spark-room').get()).get('availableRooms'),
      1,
    );
    await login('friend');
    final request = const Uuid().v4(), ticket = 'spark-friend_$request';
    await repo.report(
      bookingId: booking,
      requestId: request,
      title: 'Lampu padam',
      description: 'Lampu di kamar tidak menyala.',
      category: 'LISTRIK',
    );
    await login('owner');
    await repo.advanceTicket(ticket, 'DIPROSES', '');
    await repo.advanceTicket(ticket, 'SELESAI', 'Sudah diganti');
    await login('friend');
    expect(
      (await appFirestore.doc('tickets/$ticket').get()).get('status'),
      'SELESAI',
    );
    await appAuth.signOut();
    debugPrint('SPARK_WORKFLOW_PASSED');
  } catch (error, stack) {
    debugPrint('SPARK_WORKFLOW_FAILED: $error\n$stack');
    rethrow;
  }
}
