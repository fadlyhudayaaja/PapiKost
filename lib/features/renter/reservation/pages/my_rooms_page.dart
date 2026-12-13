// lib/features/renter/reservation/pages/my_rooms_page.dart
//
// UI-ONLY overhaul. Logika bisnis (myRooms stream, booking data) TIDAK diubah.

import 'dart:async';
import 'package:go_router/go_router.dart';
import '../../ticket/pages/room_tickets.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../core/widgets/url_image.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class MyRoomsPage extends StatelessWidget {
  const MyRoomsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Kamar Saya'),
        actions: [
          IconButton(
            tooltip: 'Riwayat reservasi dan tiket',
            icon: const Icon(Icons.history_rounded),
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
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person_off_outlined,
                    size: 56,
                    color: AppColors.grey300,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Silakan masuk sebagai penyewa.',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.grey500,
                    ),
                  ),
                ],
              ),
            ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: AppColors.grey400,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () =>
                    setState(() => stream = widget.repo.myRooms(widget.uid)),
                child: const Text('Muat ulang kamar'),
              ),
            ],
          ),
        );
      }
      if (!s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }

      final active = <BookingSummary>[];
      final upcoming = <BookingSummary>[];
      final incomplete = <BookingSummary>[];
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

      if (active.isEmpty && upcoming.isEmpty && incomplete.isEmpty) {
        return _EmptyRooms();
      }

      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (active.isEmpty)
            _EmptyActiveCard()
          else
            for (final b in active)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _RoomCard(
                  key: ValueKey(b.id),
                  booking: b,
                  today: today,
                  active: true,
                ),
              ),

          if (upcoming.isNotEmpty) ...[
            _SectionLabel(label: 'Akan Ditempati', icon: Icons.event_outlined),
            const SizedBox(height: 10),
            for (final b in upcoming)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _RoomCard(booking: b, today: today),
              ),
          ],

          if (incomplete.isNotEmpty) ...[
            _SectionLabel(
              label: 'Jadwal Belum Lengkap',
              icon: Icons.warning_amber_rounded,
              color: AppColors.warning,
            ),
            const SizedBox(height: 10),
            for (final b in incomplete)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _RoomCard(booking: b, today: today),
              ),
          ],
        ],
      );
    },
  );
}

// ── Empty states ──────────────────────────────────────────────────────────
class _EmptyRooms extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.primarySurface,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bed_outlined,
                size: 40,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Belum Ada Kamar',
              style: AppTextStyles.h3,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Anda belum memiliki kamar aktif.\nCari kost yang cocok di halaman Cari Kost.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.grey500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyActiveCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.grey50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.grey200),
      ),
      child: Row(
        children: [
          const Icon(Icons.bed_outlined, size: 36, color: AppColors.grey300),
          const SizedBox(width: 12),
          Text(
            'Tidak ada kamar aktif saat ini',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.grey500),
          ),
        ],
      ),
    );
  }
}

// ── Section Label ─────────────────────────────────────────────────────────
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.icon, this.color});
  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.grey700;
    return Row(
      children: [
        Icon(icon, size: 16, color: c),
        const SizedBox(width: 6),
        Text(label, style: AppTextStyles.labelLarge.copyWith(color: c)),
      ],
    );
  }
}

// ── Room Card ─────────────────────────────────────────────────────────────
class _RoomCard extends StatelessWidget {
  const _RoomCard({
    super.key,
    required this.booking,
    required this.today,
    this.active = false,
  });
  final BookingSummary booking;
  final DateTime today;
  final bool active;

  static final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  static final _date = DateFormat('d MMM yyyy', 'id_ID');

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final isSplit = b.people > 1;
    final hasPhoto = b.photo.isNotEmpty;

    // Hitung sisa hari jika active
    int? daysLeft;
    if (active && b.end != null) {
      daysLeft = b.end!.difference(today).inDays;
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: active
              ? AppColors.primary.withValues(alpha: 0.3)
              : const Color(0xFFE2E8F0),
          width: active ? 1.5 : 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: active ? 0.08 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Photo ──────────────────────────────────────────────────
          if (hasPhoto)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(15),
                  ),
                  child: UrlImage(
                    imageUrl: b.photo,
                    width: double.infinity,
                    height: 160,
                    fit: BoxFit.cover,
                  ),
                ),
                if (active)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.success.withValues(alpha: 0.4),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.circle,
                            size: 7,
                            color: AppColors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Aktif',
                            style: AppTextStyles.labelSmall.copyWith(
                              color: AppColors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (isSplit)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: AppStatusBadge(status: 'PATUNGAN'),
                  ),
              ],
            ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Status badge kalau tidak ada foto ─────────────
                if (!hasPhoto)
                  Row(
                    children: [
                      if (active) const AppStatusBadge(status: 'TERVERIFIKASI'),
                      if (isSplit) ...[
                        if (active) const SizedBox(width: 6),
                        const AppStatusBadge(status: 'PATUNGAN'),
                      ],
                    ],
                  ),
                if (!hasPhoto) const SizedBox(height: 8),

                // ── Nama kost ─────────────────────────────────────
                Text(
                  b.name,
                  style: AppTextStyles.h4,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),

                if (b.address.isNotEmpty || b.city.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 13,
                        color: AppColors.grey400,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          [
                            b.address,
                            b.city,
                          ].where((v) => v.isNotEmpty).join(', '),
                          style: AppTextStyles.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 12),

                // ── Info rows ─────────────────────────────────────
                _infoRow(
                  Icons.payments_outlined,
                  '${_rupiah.format(b.monthlyShare)}/orang/bln',
                ),
                if (b.start != null) ...[
                  const SizedBox(height: 6),
                  _infoRow(
                    Icons.event_available_rounded,
                    'Mulai ${_date.format(b.start!)} · ${b.months} bulan',
                  ),
                ],
                if (b.end != null) ...[
                  const SizedBox(height: 6),
                  _infoRow(
                    Icons.event_outlined,
                    'Check-out ${_date.format(b.end!)}',
                    color: daysLeft != null && daysLeft <= 7
                        ? AppColors.warning
                        : null,
                  ),
                ],
                if (b.ownerName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _infoRow(Icons.person_outlined, 'Pemilik: ${b.ownerName}'),
                ],

                // ── Sisa hari ─────────────────────────────────────
                if (active && daysLeft != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: daysLeft <= 7
                          ? AppColors.warningLight
                          : AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          daysLeft <= 7
                              ? Icons.warning_amber_rounded
                              : Icons.timer_outlined,
                          size: 16,
                          color: daysLeft <= 7
                              ? AppColors.warning
                              : AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          daysLeft <= 0
                              ? 'Masa sewa berakhir hari ini!'
                              : 'Sisa $daysLeft hari masa sewa',
                          style: AppTextStyles.labelSmall.copyWith(
                            color: daysLeft <= 7
                                ? AppColors.warning
                                : AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // ── Teman sekamar ─────────────────────────────────
                if (isSplit && b.roommates.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.people_outlined,
                        size: 14,
                        color: AppColors.grey500,
                      ),
                      const SizedBox(width: 6),
                      Text('Teman sekamar: ', style: AppTextStyles.bodySmall),
                      Expanded(
                        child: Text(
                          b.roommates.join(', '),
                          style: AppTextStyles.labelMedium.copyWith(
                            color: AppColors.secondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],

                // ── Laporan kerusakan (hanya kamar aktif) ─────────
                if (active) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  RoomTickets(
                    bookingId: b.id,
                    fromReservation: b.fromReservation,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, {Color? color}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: color ?? AppColors.grey400),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.bodySmall.copyWith(
              color: color ?? AppColors.grey600,
            ),
          ),
        ),
      ],
    );
  }
}
