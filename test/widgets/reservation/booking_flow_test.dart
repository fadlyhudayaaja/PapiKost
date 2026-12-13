import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/models/kost_model.dart';
import 'package:papikost_mobile/data/repositories/booking_repository.dart';
import 'package:papikost_mobile/data/repositories/notification_repository.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:papikost_mobile/features/notifications/notifications_page.dart';
import 'package:papikost_mobile/features/renter/reservation/pages/reservation_form_page.dart';
import '../../support/fixtures/auth_fixtures.dart';
import '../../support/fixtures/kost_fixtures.dart';
import '../../support/helpers/test_fonts.dart';

class _Bookings extends Mock implements BookingRepository {}

class _Notices extends Mock implements NotificationRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AuthProvider> auth() async {
    final repo = MockAuthRepository();
    when(() => repo.getCurrentUser()).thenAnswer((_) async => testUser);
    final provider = AuthProvider(repository: repo);
    await provider.checkAuthStatus();
    addTearDown(provider.dispose);
    return provider;
  }

  testWidgets(
    'adding and removing an email updates the monthly share, duration total and capacity',
    (t) async {
      configureTestFonts();
      await t.runAsync(() async {
        await initializeDateFormatting('id_ID');
        for (final weight in FontWeight.values) {
          GoogleFonts.poppins(fontWeight: weight);
        }
        await GoogleFonts.pendingFonts();
      });
      t.view.physicalSize = const Size(480, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final bookings = _Bookings(), user = await auth();
      when(() => bookings.lookup('teman@example.test')).thenAnswer(
        (_) async => const RoommateCandidate('p', 'Dewi', 'teman@example.test'),
      );
      final room = KostModel.fromJson({
        ...testKost.toJson(),
        'kapasitas': 2,
        'isSplitBillAvailable': true,
        'pricePerMonth': 900000,
      });
      await t.pumpWidget(
        MultiProvider(
          providers: [
            Provider<BookingRepository>.value(value: bookings),
            ChangeNotifierProvider.value(value: user),
          ],
          child: MaterialApp(
            home: ReservationFormPage(kost: room, isSplitBill: true),
          ),
        ),
      );
      final email = find.widgetWithText(TextField, 'Email Renter');
      final chooseFriend = find.text('Pilih teman sekamar');
      await t.ensureVisible(chooseFriend);
      await t.tap(chooseFriend);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(email).focusNode!.hasFocus, isTrue);
      expect(find.text('Kirim undangan patungan'), findsNothing);
      await t.enterText(email, ' TEMAN@example.test ');
      await t.tap(find.text('Tambahkan teman'));
      await t.pumpAndSettle();
      expect(find.text('Dewi'), findsOneWidget);
      expect(find.text('Kirim undangan patungan'), findsOneWidget);
      expect(email, findsNothing);
      expect(find.text('Per orang per bulan: Rp 450.000'), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextField, 'Durasi sewa (bulan)'),
        '3',
      );
      await t.pump();
      expect(
        find.text('Total per orang · 3 bulan: Rp 1.350.000'),
        findsOneWidget,
      );
      await t.tap(find.byTooltip('Hapus Dewi'));
      await t.pumpAndSettle();
      expect(email, findsOneWidget);
      expect(find.text('Per orang per bulan: Rp 900.000'), findsOneWidget);
    },
  );

  for (final scenario in ['ACC', 'TOLAK', 'konflik']) {
    final decision = scenario == 'konflik' ? 'ACC' : scenario;
    testWidgets(
      'read invitations confirm $scenario; closed invitations have no actions',
      (t) async {
        final bookings = _Bookings(), notices = _Notices(), user = await auth();
        when(() => notices.inbox(testUser.id)).thenAnswer(
          (_) => Stream.value([
            const AccountNotice(
              'a',
              'Undangan',
              'Pesan',
              true,
              null,
              'INVITE_PATUNGAN',
              'booking-a',
              'PENDING',
              450000,
            ),
            const AccountNotice(
              'b',
              'Undangan',
              'Pesan',
              true,
              null,
              'INVITE_PATUNGAN',
              'booking-b',
              'DITUTUP',
              450000,
            ),
          ]),
        );
        var blocked = scenario == 'konflik';
        when(() => bookings.cancelInvitations('previous')).thenAnswer((
          _,
        ) async {
          blocked = false;
        });
        when(
          () => bookings.answer('booking-a', decision, noticeId: 'a'),
        ).thenAnswer((_) async {
          if (blocked) throw const PendingRoomApplication('previous');
        });
        await t.pumpWidget(
          MultiProvider(
            providers: [
              Provider<BookingRepository>.value(value: bookings),
              Provider<NotificationRepository>.value(value: notices),
              ChangeNotifierProvider.value(value: user),
            ],
            child: const MaterialApp(home: NotificationsPage()),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('ACC'), findsOneWidget);
        expect(find.text('Tolak'), findsOneWidget);
        expect(find.text('Undangan sudah ditutup.'), findsOneWidget);
        await t.tap(find.text(decision == 'ACC' ? 'ACC' : 'Tolak'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        if (scenario == 'konflik') {
          await t.tap(find.text('Pertahankan pengajuan'));
          await t.pumpAndSettle();
          verifyNever(() => bookings.cancelInvitations('previous'));
          await t.tap(find.text('ACC'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          await t.tap(find.text('Batalkan pengajuan saya'));
          await t.pumpAndSettle();
          verify(() => bookings.cancelInvitations('previous')).called(1);
          await t.tap(find.text('ACC'));
          await t.pumpAndSettle();
        }
        verify(
          () => bookings.answer('booking-a', decision, noticeId: 'a'),
        ).called(scenario == 'konflik' ? 3 : 1);
        expect(find.text('ACC'), findsNothing);
        expect(find.text('Tolak'), findsNothing);
        expect(
          find.text(
            decision == 'ACC'
                ? 'Anda menerima undangan.'
                : 'Anda menolak undangan.',
          ),
          findsOneWidget,
        );
      },
    );
  }
}
