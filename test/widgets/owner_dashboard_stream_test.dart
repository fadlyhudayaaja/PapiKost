import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/repositories/booking_repository.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:papikost_mobile/features/owner/presentation/pages/owner_dashboard_page.dart';
import 'package:papikost_mobile/features/owner/presentation/providers/owner_provider.dart';
import 'package:papikost_mobile/data/repositories/notification_repository.dart';
import 'package:papikost_mobile/features/notifications/notifications_page.dart';
import 'package:papikost_mobile/features/owner/presentation/pages/reservation_management_page.dart';
import 'package:papikost_mobile/features/owner/presentation/pages/kost_management_page.dart';
import 'package:papikost_mobile/features/owner/presentation/pages/owner_ticket_page.dart';
import '../support/fixtures/auth_fixtures.dart';

class _Auth extends Mock implements AuthProvider {}

class _Bookings extends Mock implements BookingRepository {}

class _Notices extends Mock implements NotificationRepository {}

class _Owner extends OwnerProvider {
  bool loading = false;
  @override
  bool get isLoading => loading;
  @override
  Future<void> fetchDashboard() async {}
  @override
  bool get canManageRooms => true;
  @override
  Future<void> fetchKostList() async {}
  @override
  Future<void> fetchTickets() async {}
  void showLoading(bool value) {
    loading = value;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'dashboard can remount its single-subscription booking counter after refresh',
    (t) async {
      final owner = _Owner(), auth = _Auth(), bookings = _Bookings();
      when(() => auth.currentUser).thenReturn(testUser);
      when(
        () => bookings.watch(testUser.id, owner: true),
      ).thenAnswer((_) => Stream.value(<BookingSummary>[]));
      await t.binding.setSurfaceSize(const Size(900, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<OwnerProvider>.value(value: owner),
            Provider<BookingRepository>.value(value: bookings),
          ],
          child: const MaterialApp(home: OwnerDashboardPage()),
        ),
      );
      await t.pump();
      for (var i = 0; i < 2; i++) {
        owner.showLoading(true);
        await t.pump();
        owner.showLoading(false);
        await t.pump();
        await t.pump();
      }
      verify(() => bookings.watch(testUser.id, owner: true)).called(1);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'owner can revisit booking, room management, tickets, and inbox',
    (t) async {
      final owner = _Owner(),
          auth = _Auth(),
          bookings = _Bookings(),
          notices = _Notices();
      when(() => auth.currentUser).thenReturn(testUser);
      when(
        () => bookings.watch(testUser.id, owner: true),
      ).thenAnswer((_) => Stream.value(<BookingSummary>[]));
      when(
        () => notices.inbox(testUser.id),
      ).thenAnswer((_) => Stream.value(<AccountNotice>[]));
      for (var visit = 0; visit < 2; visit++) {
        for (final page in const [
          ReservationManagementPage(),
          KostManagementPage(),
          OwnerTicketPage(),
          NotificationsPage(),
          OwnerDashboardPage(),
        ]) {
          await t.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>.value(value: auth),
                ChangeNotifierProvider<OwnerProvider>.value(value: owner),
                Provider<BookingRepository>.value(value: bookings),
                Provider<NotificationRepository>.value(value: notices),
              ],
              child: MaterialApp(home: page),
            ),
          );
          await t.pumpAndSettle();
          if (page is ReservationManagementPage) {
            await t.tap(find.text('Booking lainnya'));
            await t.pumpAndSettle();
          }
          expect(t.takeException(), isNull);
        }
      }
      verify(() => notices.inbox(testUser.id)).called(2);
    },
  );
}
