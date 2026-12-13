import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/repositories/booking_repository.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:papikost_mobile/features/owner/presentation/pages/booking_review_page.dart';
import 'package:papikost_mobile/features/renter/reservation/pages/my_rooms_page.dart';
import '../../support/fixtures/auth_fixtures.dart';

class _Bookings extends Mock implements BookingRepository {}

BookingSummary room(String id, String name, {DateTime? start, DateTime? end}) =>
    BookingSummary(
      id: id,
      name: name,
      renter: 'Rina',
      status: 'DISETUJUI',
      people: 2,
      months: 1,
      monthlyShare: 750000,
      start: start,
      end: end,
      roommates: const ['Dewi'],
    );

void main() {
  test(
    'two membership streams deduplicate by document ID, remove stale rows and cancel both listeners',
    () async {
      final main = StreamController<List<BookingSummary>>(),
          shared = StreamController<List<BookingSummary>>();
      final result = StreamIterator(combineRooms(main.stream, shared.stream));
      final first = result.moveNext();
      main.add([room('a', 'Melati')]);
      shared.add([room('a', 'Melati'), room('b', 'Mawar')]);
      expect(await first, true);
      expect(result.current.map((b) => b.id), ['b', 'a']);
      shared.add([]);
      expect(await result.moveNext(), true);
      expect(result.current.single.id, 'a');
      main.add([]);
      expect(await result.moveNext(), true);
      expect(result.current, isEmpty);
      await result.cancel();
      expect(main.hasListener || shared.hasListener, false);
      await main.close();
      await shared.close();
    },
  );

  Future<AuthProvider> session(String role) async {
    final repo = MockAuthRepository();
    when(
      () => repo.getCurrentUser(),
    ).thenAnswer((_) async => testUser.copyWith(role: role));
    final auth = AuthProvider(repository: repo);
    await auth.checkAuthStatus();
    addTearDown(auth.dispose);
    return auth;
  }

  Widget host(Widget screen, AuthProvider auth, BookingRepository repo) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          Provider<BookingRepository>.value(value: repo),
        ],
        child: MaterialApp(home: screen),
      );

  testWidgets(
    'Kamar Saya distinguishes active, future and expired approved rentals',
    (t) async {
      await initializeDateFormatting('id_ID');
      final auth = await session('RENTER'), repo = _Bookings();
      final events = StreamController<List<BookingSummary>>.broadcast(
        sync: true,
      );
      when(() => repo.myRooms(testUser.id)).thenAnswer((_) => events.stream);
      await t.pumpWidget(host(const MyRoomsPage(), auth, repo));
      events.add([]);
      await t.pump();
      expect(find.text('Anda belum memiliki kamar aktif'), findsOneWidget);
      final now = DateTime.now().toUtc().add(const Duration(hours: 7));
      final today = DateTime.utc(now.year, now.month, now.day),
          tomorrow = today.add(const Duration(days: 1));
      events.add([
        room('a', 'Kost Melati', start: today, end: tomorrow),
        room(
          'b',
          'Kost Mawar',
          start: tomorrow,
          end: tomorrow.add(const Duration(days: 30)),
        ),
        room(
          'c',
          'Kost Lama',
          start: today.subtract(const Duration(days: 30)),
          end: today,
        ),
      ]);
      await t.pumpAndSettle();
      expect(find.text('Anda belum memiliki kamar aktif'), findsNothing);
      expect(find.text('Kost Melati'), findsOneWidget);
      expect(find.text('Kost Lama'), findsNothing);
      expect(find.text('Tiket kerusakan'), findsOneWidget);
      expect(find.text('Akan ditempati'), findsOneWidget);
      expect(find.textContaining('Teman sekamar: Dewi'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      await events.close();
    },
  );

  testWidgets(
    'open review drops private biodata and document controls when the booking closes',
    (t) async {
      final auth = await session('OWNER'),
          repo = _Bookings(),
          b = room('abc', 'Melati');
      final pending = StreamController<bool>.broadcast(sync: true);
      when(
        () => repo.pendingReview(b.id, testUser.id),
      ).thenAnswer((_) => pending.stream);
      when(() => repo.review(b.id)).thenAnswer(
        (_) async => const [
          ReviewParticipant(
            'r',
            true,
            'Rina',
            'rina@example.test',
            '081',
            'Guru',
            'Medan',
          ),
          ReviewParticipant(
            'p',
            true,
            'Dewi',
            'dewi@example.test',
            '082',
            'Petani',
            'Binjai',
          ),
        ],
      );
      final download = Completer<Uint8List>();
      when(
        () => repo.document(b.id, 'r', 'ktp'),
      ).thenAnswer((_) => download.future);
      await t.pumpWidget(
        host(BookingReviewPage(booking: b, owner: testUser.id), auth, repo),
      );
      pending.add(true);
      await t.pumpAndSettle();
      expect(find.text('Email: rina@example.test'), findsOneWidget);
      expect(find.text('Pekerjaan: Petani'), findsOneWidget);
      await t.tap(find.text('Lihat KTP').first);
      await t.pump();
      pending.add(false);
      await t.pump();
      download.complete(Uint8List(0));
      await t.pumpAndSettle();
      expect(find.text('Email: rina@example.test'), findsNothing);
      expect(find.text('Lihat KTP'), findsNothing);
      expect(find.text('ACC'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await pending.close();
    },
  );
}
