import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/models/picked_photo.dart';
import 'package:papikost_mobile/data/models/user_model.dart';
import 'package:papikost_mobile/data/repositories/auth_repository.dart';
import 'package:papikost_mobile/data/repositories/cloudinary_repository.dart';
import 'package:papikost_mobile/features/auth/presentation/pages/identity_documents_page.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import '../../support/fixtures/auth_fixtures.dart';

class _Media extends CloudinaryRepository {
  int attempts = 0;
  final picks = <PickedPhoto>[];
  @override
  Future<PickedPhoto?> pickImageFile() async {
    final photo = await CloudinaryRepository.demoDocument();
    picks.add(photo);
    return photo;
  }

  bool configured = true;
  @override
  bool canUpload(PhotoPurpose purpose) =>
      configured && purpose == PhotoPurpose.identity;
  @override
  String get currentUid => testUser.id;
  @override
  Future<String> uploadPhoto(
    PickedPhoto photo,
    PhotoPurpose purpose, {
    String? bookingId,
    CancelToken? cancelToken,
    ProgressCallback? onProgress,
  }) async {
    expect(purpose, PhotoPurpose.identity);
    expect(picks, contains(same(photo)));
    if (++attempts == 2) throw const AuthFailure('Koneksi terputus.');
    return 'https://media.example.test/v1/media/identity/$currentUid/$attempts.png';
  }
}

void main() {
  testWidgets(
    'both identity photos can be previewed locally without an upload backend',
    (tester) async {
      final media = _Media()..configured = false;
      final repo = MockAuthRepository();
      when(() => repo.getCurrentUser()).thenAnswer((_) async => testUser);
      when(
        () => repo.watchProfile(testUser.id),
      ).thenAnswer((_) => const Stream.empty());
      final auth = AuthProvider(repository: repo);
      await auth.checkAuthStatus();
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            Provider<CloudinaryRepository>.value(value: media),
          ],
          child: const MaterialApp(home: IdentityDocumentsPage()),
        ),
      );
      for (final field in ['KTP', 'Kartu Keluarga (KK)']) {
        await tester.ensureVisible(find.text('Pilih $field'));
        await tester.tap(find.text('Pilih $field'));
        await tester.pumpAndSettle();
        expect(find.text('Ganti $field'), findsOneWidget);
      }
      expect(find.byType(Image), findsNWidgets(2));
      await tester.ensureVisible(find.text('Kirim berkas'));
      await tester.tap(find.text('Kirim berkas'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Preset unggah berkas'), findsOneWidget);
      expect(media.attempts, 0);
      verifyNever(() => repo.submitIdentity(testUser.id, any()));
    },
  );

  testWidgets(
    'partial upload retries only missing files then status follows the user stream',
    (tester) async {
      final media = _Media();
      final repo = MockAuthRepository();
      final updates = StreamController<UserModel>.broadcast();
      Map<String, String?>? saved;
      when(() => repo.getCurrentUser()).thenAnswer((_) async => testUser);
      when(
        () => repo.watchProfile(testUser.id),
      ).thenAnswer((_) => updates.stream);
      when(() => repo.submitIdentity(testUser.id, any())).thenAnswer((
        call,
      ) async {
        saved = call.positionalArguments[1] as Map<String, String?>;
        updates.add(
          UserModel.fromJson({
            ...testUser.toJson(),
            'verificationStatus': 'MENUNGGU_VERIFIKASI',
          }),
        );
      });
      final auth = AuthProvider(repository: repo);
      await auth.checkAuthStatus();
      addTearDown(auth.dispose);
      addTearDown(updates.close);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            Provider<CloudinaryRepository>.value(value: media),
          ],
          child: const MaterialApp(home: IdentityDocumentsPage()),
        ),
      );

      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      for (final label in ['Pilih KTP', 'Pilih Kartu Keluarga (KK)']) {
        await tap(label);
      }
      await tap('Kirim berkas');
      expect(saved, isNull);
      expect(find.text('Koneksi terputus.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tap('Kirim berkas');
      expect(media.attempts, 3);
      expect(saved!['ktpUrl'], endsWith('/1.png'));
      expect(saved!['kkUrl'], endsWith('/3.png'));
      expect(saved!['dokumenPendukungUrl'], isNull);
      expect(
        find.text('Berkas terkirim. Menunggu verifikasi admin.'),
        findsOneWidget,
      );
      updates.add(
        UserModel.fromJson({
          ...testUser.toJson(),
          'role': 'OWNER',
          'verificationStatus': 'DITOLAK',
          'rejectionReason': 'KK kurang jelas',
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('KK kurang jelas'), findsOneWidget);
      expect(
        find.text('Pilih Sertifikat / bukti kepemilikan kost'),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );
}
