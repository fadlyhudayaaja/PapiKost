import '../../support/images/image_fixtures.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/models/owner_submission.dart';
import 'package:papikost_mobile/data/repositories/auth_repository.dart';
import 'package:papikost_mobile/data/repositories/owner_verification_repository.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:papikost_mobile/features/owner/presentation/pages/owner_verification_form_page.dart';
import '../../support/fixtures/auth_fixtures.dart';
import '../../support/fixtures/verification_fixtures.dart';
import '../../support/helpers/test_fonts.dart';
import 'package:papikost_mobile/data/models/picked_photo.dart';
import 'package:papikost_mobile/data/repositories/cloudinary_repository.dart';

class _CancelledPicker extends CloudinaryRepository {
  int selections = 0;
  @override
  Future<PickedPhoto?> pickImageFile() async {
    selections++;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockVerificationRepository repository;
  late AuthProvider auth;
  late StreamController<OwnerSubmission?> updates;
  setUp(() async {
    configureTestFonts();
    configureTestImages();
    repository = MockVerificationRepository();
    updates = StreamController<OwnerSubmission?>.broadcast();
    when(
      () => repository.watchForOwner('owner-a'),
    ).thenAnswer((_) => updates.stream);
    when(
      () => repository.submit(
        ktpNumber: any(named: 'ktpNumber'),
        propertyName: any(named: 'propertyName'),
        propertyAddress: any(named: 'propertyAddress'),
        propertyType: any(named: 'propertyType'),
        ktpImageUrl: any(named: 'ktpImageUrl'),
        sertifikatImageUrl: any(named: 'sertifikatImageUrl'),
        fotoRumahImageUrl: any(named: 'fotoRumahImageUrl'),
      ),
    ).thenAnswer((_) async {});
    final accounts = MockAuthRepository();
    when(
      () => accounts.getCurrentUser(),
    ).thenAnswer((_) async => verificationOwner);
    auth = AuthProvider(repository: accounts);
    await auth.checkAuthStatus();
  });
  tearDown(() async {
    auth.dispose();
    await updates.close();
  });

  Future<void> open(WidgetTester tester, {_CancelledPicker? picker}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          if (picker != null)
            Provider<CloudinaryRepository>.value(value: picker),
          Provider<OwnerVerificationRepository>.value(value: repository),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ],
        child: const MaterialApp(home: OwnerVerificationFormPage()),
      ),
    );
    updates.add(submissionFixture(status: VerificationStatus.tolak));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.text('Kirim Ulang Pengajuan');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('existing legacy document references survive resubmission', (
    tester,
  ) async {
    await open(tester);
    await submit(tester);
    verify(
      () => repository.submit(
        ktpNumber: any(named: 'ktpNumber'),
        propertyName: any(named: 'propertyName'),
        propertyAddress: any(named: 'propertyAddress'),
        propertyType: any(named: 'propertyType'),
        ktpImageUrl: 'https://example.com/ktp.jpg',
        sertifikatImageUrl: 'https://example.com/sertifikat.jpg',
        fotoRumahImageUrl: 'https://example.com/kost.jpg',
      ),
    ).called(1);
    expect(find.text('Pengajuan berhasil dikirim.'), findsOneWidget);
    expect(find.text('Upload gambar'), findsNWidgets(3));
    expect(find.text('Pilih dari Galeri'), findsNothing);
  });

  testWidgets('private document picker has no external URL input', (
    tester,
  ) async {
    final picker = _CancelledPicker();
    await open(tester, picker: picker);
    final button = find.widgetWithText(OutlinedButton, 'Upload gambar').first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(picker.selections, 1);
    expect(find.text('Gunakan URL'), findsNothing);
    expect(find.text('Pilih dari Galeri'), findsNothing);
  });

  testWidgets('server failure retains entered document URLs for retry', (
    tester,
  ) async {
    when(
      () => repository.submit(
        ktpNumber: any(named: 'ktpNumber'),
        propertyName: any(named: 'propertyName'),
        propertyAddress: any(named: 'propertyAddress'),
        propertyType: any(named: 'propertyType'),
        ktpImageUrl: any(named: 'ktpImageUrl'),
        sertifikatImageUrl: any(named: 'sertifikatImageUrl'),
        fotoRumahImageUrl: any(named: 'fotoRumahImageUrl'),
      ),
    ).thenThrow(const AuthFailure('Koneksi terputus.'));
    await open(tester);
    await submit(tester);
    expect(find.text('Koneksi terputus.'), findsOneWidget);
    expect(find.text('Kirim Ulang Pengajuan'), findsOneWidget);
  });
}
