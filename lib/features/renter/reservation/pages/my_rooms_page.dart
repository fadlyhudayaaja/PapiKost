import 'dart:async';
import 'package:go_router/go_router.dart';
import '../../ticket/pages/room_tickets.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/url_image.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class MyRoomsPage extends StatelessWidget {
  const MyRoomsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kamar Saya'),
        actions: [
          IconButton(
            tooltip: 'Riwayat reservasi lama dan tiket',
            icon: const Icon(Icons.history),
            onPressed: () => context.push('/tickets'),
          ),
        ],
      ),
      body: user?.role == 'RENTER' && user!.isActive
          ? _Rooms(
              key: ValueKey(user.id),
              uid: user.id,
              repo: context.read<BookingRepository>(),
            )
          : const Center(child: Text('Silakan masuk sebagai penyewa.')),
    );
  }
}

class _Rooms extends StatefulWidget {
  const _Rooms({super.key, required this.uid, required this.repo});
  final String uid;
  final BookingRepository repo;
  @override
  State<_Rooms> createState() => _RoomsState();
}

class _RoomsState extends State<_Rooms> with WidgetsBindingObserver {
  late var stream = widget.repo.myRooms(widget.uid);
  Timer? midnight;
  late DateTime today;
  void updateDay() {
    final wib = DateTime.now().toUtc().add(const Duration(hours: 7));
    today = DateTime.utc(wib.year, wib.month, wib.day);
    midnight?.cancel();
    midnight = Timer(
      today.add(const Duration(days: 1)).difference(wib),
      () => setState(updateDay),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    updateDay();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(updateDay);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    midnight?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<BookingSummary>>(
    stream: stream,
    builder: (context, s) {
      if (s.hasError) {
        return Center(
          child: TextButton(
            onPressed: () =>
                setState(() => stream = widget.repo.myRooms(widget.uid)),
            child: const Text('Muat ulang kamar'),
          ),
        );
      }
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final active = <BookingSummary>[],
          upcoming = <BookingSummary>[],
          incomplete = <BookingSummary>[];
      for (final b in s.requireData) {
        final start = b.start, end = b.end;
        if (start == null || end == null) {
          incomplete.add(b);
        } else if (!today.isBefore(end)) {
          continue;
        } else if (today.isBefore(start)) {
          upcoming.add(b);
        } else {
          active.add(b);
        }
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (active.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Anda belum memiliki kamar aktif')),
            ),
          for (final b in active)
            _RoomCard(key: ValueKey(b.id), booking: b, active: true),
          if (upcoming.isNotEmpty)
            Text(
              'Akan ditempati',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          for (final b in upcoming) _RoomCard(booking: b),
          if (incomplete.isNotEmpty)
            Text(
              'Jadwal belum lengkap',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          for (final b in incomplete) _RoomCard(booking: b),
        ],
      );
    },
  );
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({super.key, required this.booking, this.active = false});
  final bool active;
  final BookingSummary booking;
  @override
  Widget build(BuildContext context) {
    final b = booking;
    final rupiah = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final date = DateFormat('d MMM yyyy', 'id_ID');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (b.photo.isNotEmpty)
            UrlImage(
              imageUrl: b.photo,
              width: double.infinity,
              height: 140,
              fit: BoxFit.cover,
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.name, style: Theme.of(context).textTheme.titleLarge),
                if (b.address.isNotEmpty || b.city.isNotEmpty)
                  Text(
                    [b.address, b.city].where((v) => v.isNotEmpty).join(', '),
                  ),
                if (b.ownerName.isNotEmpty) Text('Pemilik: ${b.ownerName}'),
                if (b.facilities.isNotEmpty)
                  Text('Fasilitas: ${b.facilities.join(", ")}'),
                const SizedBox(height: 8),
                Text(
                  '${b.people == 1 ? "Solo" : "Patungan"} · ${rupiah.format(b.monthlyShare)}/orang/bulan',
                ),
                if (b.start != null)
                  Text('Mulai ${date.format(b.start!)} · ${b.months} bulan'),
                if (b.end != null) Text('Check-out ${date.format(b.end!)}'),
                Text('Pemesan utama: ${b.renter}'),
                if (b.roommates.isNotEmpty)
                  Text('Teman sekamar: ${b.roommates.join(", ")}'),
                if (active && b.fromReservation)
                  TextButton(
                    onPressed: () => context.push('/tickets'),
                    child: const Text('Lihat tiket reservasi'),
                  )
                else if (active)
                  RoomTickets(bookingId: b.id),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
