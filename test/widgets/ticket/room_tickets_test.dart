import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/models/ticket_model.dart';
import 'package:papikost_mobile/data/repositories/booking_repository.dart';
import 'package:papikost_mobile/data/repositories/ticket_repository.dart';
import 'package:papikost_mobile/features/renter/ticket/pages/room_tickets.dart';
import '../../support/fixtures/ticket_fixtures.dart';

class _Bookings extends Mock implements BookingRepository {}

void main() {
  testWidgets(
    'active room form reports against its booking, follows progress and closes on denied access',
    (tester) async {
      final bookings = _Bookings(), tickets = emptyTicketRepository();
      final history = StreamController<List<TicketModel>>.broadcast();
      when(() => tickets.watchRoom('lease')).thenAnswer((_) => history.stream);
      when(
        () => bookings.report(
          bookingId: 'lease',
          requestId: any(named: 'requestId'),
          title: 'Kran bocor',
          description: 'Air mengalir di bawah wastafel.',
          category: 'LAINNYA',
        ),
      ).thenAnswer((_) async {});
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<BookingRepository>.value(value: bookings),
            Provider<TicketRepository>.value(value: tickets),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RoomTickets(bookingId: 'lease'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Tiket kerusakan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      history.add([]);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laporkan kerusakan'));
      await tester.pump();
      await tester.enterText(find.byType(TextFormField).first, 'Kran bocor');
      await tester.enterText(
        find.byType(TextFormField).last,
        'Air mengalir di bawah wastafel.',
      );
      await tester.ensureVisible(find.text('Kirim laporan'));
      await tester.tap(find.text('Kirim laporan'));
      await tester.pumpAndSettle();
      verify(
        () => bookings.report(
          bookingId: 'lease',
          requestId: any(named: 'requestId'),
          title: 'Kran bocor',
          description: 'Air mengalir di bawah wastafel.',
          category: 'LAINNYA',
        ),
      ).called(1);
      history.add([
        TicketModel.fromJson({
          'id': 't',
          'bookingId': 'lease',
          'judul': 'Kran bocor',
          'deskripsi': 'Air mengalir di bawah wastafel.',
          'kategori': 'AIR',
          'status': 'DIPROSES',
          'fotoUrl': null,
          'renterId': 'p',
          'ownerId': 'o',
          'kamarId': 'room',
          'namaKost': 'Melati',
          'createdAt': DateTime.now(),
        }),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Diproses'), findsOneWidget);
      history.addError(StateError('akses dicabut'));
      await tester.pumpAndSettle();
      expect(find.text('Laporkan kerusakan'), findsNothing);
      expect(find.text('Kran bocor'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await history.close();
    },
  );
}
