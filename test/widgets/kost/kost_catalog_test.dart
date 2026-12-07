import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/models/kost_model.dart';
import 'package:papikost_mobile/data/repositories/kost_repository.dart';
import 'package:papikost_mobile/features/renter/catalog/pages/catalog_page.dart';
import 'package:papikost_mobile/core/router/app_router.dart';
import 'package:papikost_mobile/core/widgets/app_button.dart';
import 'package:papikost_mobile/data/models/user_model.dart';
import 'package:papikost_mobile/features/auth/presentation/pages/identity_documents_page.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:papikost_mobile/features/renter/catalog/pages/kost_detail_page.dart';
import '../../support/fixtures/auth_fixtures.dart';
import '../../support/fixtures/kost_fixtures.dart';
import '../../support/helpers/test_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final role in ['OWNER', 'RENTER']) {
    testWidgets(
      'unverified $role opening a restricted form sees their documents',
      (tester) async {
        final repo = MockAuthRepository();
        when(() => repo.getCurrentUser()).thenAnswer(
          (_) async => UserModel.fromJson({
            ...testUser.toJson(),
            'role': role,
            'verificationStatus': 'MENUNGGU_VERIFIKASI',
          }),
        );
        final auth = AuthProvider(repository: repo);
        await auth.checkAuthStatus();
        final router = createRouter(auth);
        router.go(
          role == 'OWNER' ? AppRoutes.ownerAddKost : AppRoutes.reservationForm,
        );
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: auth,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(IdentityDocumentsPage), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        auth.dispose();
      },
    );
  }

  testWidgets('booking access follows verification changes on the open room', (
    tester,
  ) async {
    configureTestFonts();

    await tester.runAsync(() async {
      for (final weight in FontWeight.values) {
        GoogleFonts.poppins(fontWeight: weight);
      }
      await GoogleFonts.pendingFonts();
    });
    final repo = MockAuthRepository(), catalog = MockKostRepository();
    final profiles = StreamController<UserModel>.broadcast(sync: true);
    when(() => repo.getCurrentUser()).thenAnswer((_) async => testUser);
    when(
      () => repo.watchProfile(testUser.id),
    ).thenAnswer((_) => profiles.stream);
    when(() => catalog.fetchById(testKost.id)).thenAnswer(
      (_) async =>
          KostModel.fromJson({...testKost.toJson(), 'imageUrls': <String>[]}),
    );
    final auth = AuthProvider(repository: repo);

    await auth.checkAuthStatus();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          Provider<KostRepository>.value(value: catalog),
        ],
        child: MaterialApp(home: RenterKostDetailPage(kostId: testKost.id)),
      ),
    );

    await tester.pumpAndSettle();
    for (final status in ['BELUM_UPLOAD', 'TERVERIFIKASI', 'DITOLAK']) {
      profiles.add(
        UserModel.fromJson({
          ...testUser.toJson(),
          'verificationStatus': status,
        }),
      );

      await tester.pumpAndSettle();
      final book = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Pesan Kamar'),
      );
      expect(book.onPressed != null, status == 'TERVERIFIKASI');
      expect(
        find.text('Upload Berkas'),
        status == 'TERVERIFIKASI' ? findsNothing : findsOneWidget,
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();

    await profiles.close();
  });
  testWidgets(
    'catalogue reflects Firestore changes and filters without refetching',
    (tester) async {
      configureTestFonts();
      await tester.runAsync(() async {
        GoogleFonts.poppinsTextTheme();
        GoogleFonts.poppins(fontWeight: FontWeight.w600);
        await GoogleFonts.pendingFonts();
      });
      final repository = MockKostRepository();
      final updates = StreamController<List<KostModel>>();
      addTearDown(updates.close);
      when(() => repository.watchAll()).thenAnswer((_) => updates.stream);
      await tester.pumpWidget(
        Provider<KostRepository>.value(
          value: repository,
          child: const MaterialApp(home: CatalogPage()),
        ),
      );
      await tester.pump();
      updates.add([testKost]);
      await tester.pump();
      expect(find.text('Kost Melati'), findsOneWidget);
      final second = KostModel.fromJson({
        ...testKost.toJson(),
        'id': 'listing-b',
        'name': 'Kost Baru',
      });
      updates.add([testKost, second]);
      await tester.pump();
      expect(find.text('Kost Baru'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Baru');
      await tester.pump();
      expect(find.text('Kost Baru'), findsOneWidget);
      expect(find.text('Kost Melati'), findsNothing);
      verify(() => repository.watchAll()).called(1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
