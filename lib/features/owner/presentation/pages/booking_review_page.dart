// lib/features/owner/presentation/pages/booking_review_page.dart
//
// UI-ONLY overhaul. Logika bisnis (decide, pendingReview, review) TIDAK diubah.

import 'dart:typed_data';
import '../../../../data/repositories/reservation_repository.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class BookingReviewPage extends StatefulWidget {
  const BookingReviewPage({
    super.key,
    required this.booking,
    required this.owner,
  });
  final BookingSummary booking;
  final String owner;

  @override
  State<BookingReviewPage> createState() => _BookingReviewPageState();
}

class _BookingReviewPageState extends State<BookingReviewPage>
    with WidgetsBindingObserver {
  late final repo = context.read<BookingRepository>();
  late var pending = repo.pendingReview(
    widget.booking.id,
    widget.owner,
    solo: widget.booking.fromReservation,
  );
  bool visible = true, busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final show = state == AppLifecycleState.resumed;
    if (visible == show) return;
    setState(() {
      visible = show;
      if (show) {
        pending = repo.pendingReview(
          widget.booking.id,
          widget.owner,
          solo: widget.booking.fromReservation,
        );
      }
    });
  }

  Future<void> decide(bool approve) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (widget.booking.fromReservation) {
        await context.read<ReservationRepository>().respond(
          widget.booking.id,
          approve: approve,
        );
      } else {
        await repo.decide(widget.booking.id, approve);
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                approve ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: AppColors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(
                approve
                    ? 'Pengajuan berhasil disetujui.'
                    : 'Pengajuan berhasil ditolak.',
              ),
            ],
          ),
          backgroundColor: approve ? AppColors.success : AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is AuthFailure ? e.message : 'Keputusan belum terkonfirmasi.',
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(title: const Text('Detail Pengajuan Sewa')),
      body:
          !visible ||
              user?.id != widget.owner ||
              user?.role != 'OWNER' ||
              user?.isActive != true
          ? const SizedBox.shrink()
          : StreamBuilder<bool>(
              stream: pending,
              builder: (context, s) {
                if (s.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (s.hasError || s.data != true) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 48,
                            color: AppColors.grey400,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Akses pengajuan tidak tersedia.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: () => setState(
                              () => pending = repo.pendingReview(
                                widget.booking.id,
                                widget.owner,
                                solo: widget.booking.fromReservation,
                              ),
                            ),
                            child: const Text('Periksa Kembali'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return _Review(
                  booking: widget.booking,
                  repo: repo,
                  busy: busy,
                  decide: decide,
                );
              },
            ),
    );
  }
}

// ── Review Widget ─────────────────────────────────────────────────────────
class _Review extends StatefulWidget {
  const _Review({
    required this.booking,
    required this.repo,
    required this.busy,
    required this.decide,
  });
  final BookingSummary booking;
  final BookingRepository repo;
  final bool busy;
  final ValueChanged<bool> decide;

  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  late var details = widget.repo.review(
    widget.booking.id,
    solo: widget.booking.fromReservation,
  );

  static final _currFmt = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  static final _dateFmt = DateFormat('d MMMM yyyy', 'id_ID');

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ReviewParticipant>>(
    future: details,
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
              OutlinedButton(
                onPressed: () => setState(
                  () => details = widget.repo.review(
                    widget.booking.id,
                    solo: widget.booking.fromReservation,
                  ),
                ),
                child: const Text('Gagal memuat biodata. Coba lagi'),
              ),
            ],
          ),
        );
      }
      if (!s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final people = s.requireData;
      return Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Bagian 1: Ringkasan Properti & Sewa ────────────────
                _PropertySummaryCard(booking: widget.booking),
                const SizedBox(height: 14),

                // ── Bagian 2: Biodata Pemesan & Teman Sekamar ─────────
                for (final (i, p) in people.indexed) ...[
                  _ParticipantCard(
                    index: i,
                    participant: p,
                    booking: widget.booking,
                    repo: widget.repo,
                  ),
                  const SizedBox(height: 14),
                ],

                // ── Loading indicator ─────────────────────────────────
                if (widget.busy) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),

          // ── Bagian 4: Sticky Bottom Action Bar ───────────────────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: StickyBottomActionBar(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.busy ? null : () => widget.decide(false),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Tolak'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: widget.busy || people.any((p) => !p.available)
                        ? null
                        : () => widget.decide(true),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Setujui / ACC'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

// ── Property Summary Card ─────────────────────────────────────────────────
class _PropertySummaryCard extends StatelessWidget {
  const _PropertySummaryCard({required this.booking});
  final BookingSummary booking;

  static final _currFmt = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  static final _dateFmt = DateFormat('d MMMM yyyy', 'id_ID');

  @override
  Widget build(BuildContext context) {
    final isSplit = booking.people > 1;

    return SectionCard(
      title: 'Ringkasan Pengajuan',
      icon: Icons.home_work_outlined,
      children: [
        // Nama Kost
        Row(
          children: [
            Expanded(
              child: Text(
                booking.name,
                style: AppTextStyles.h3.copyWith(fontSize: 17),
              ),
            ),
            AppStatusBadge(status: isSplit ? 'PATUNGAN' : 'SOLO'),
          ],
        ),
        const SizedBox(height: 14),

        // Info baris
        InfoRowTile(
          icon: Icons.people_rounded,
          label: 'Jumlah Penghuni',
          value: '${booking.people} orang',
          iconColor: isSplit ? AppColors.secondary : AppColors.primary,
          iconBg: isSplit
              ? AppColors.secondary.withValues(alpha: 0.1)
              : AppColors.primarySurface,
        ),
        if (booking.months > 0)
          InfoRowTile(
            icon: Icons.calendar_month_rounded,
            label: 'Durasi Sewa',
            value: '${booking.months} bulan',
          ),
        if (booking.start != null)
          InfoRowTile(
            icon: Icons.event_available_rounded,
            label: 'Tanggal Mulai',
            value: _dateFmt.format(booking.start!),
          ),
        if (booking.notes.isNotEmpty)
          InfoRowTile(
            icon: Icons.notes_rounded,
            label: 'Catatan Penyewa',
            value: booking.notes,
            isLast: true,
          ),

        const SizedBox(height: 10),

        // Highlight Harga
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                (isSplit ? AppColors.secondary : AppColors.primary).withValues(
                  alpha: 0.08,
                ),
                (isSplit ? AppColors.secondary : AppColors.primary).withValues(
                  alpha: 0.03,
                ),
              ],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (isSplit ? AppColors.secondary : AppColors.primary)
                  .withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.payments_outlined,
                color: isSplit ? AppColors.secondaryDark : AppColors.primary,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSplit ? 'Biaya per orang/bulan' : 'Biaya sewa/bulan',
                      style: AppTextStyles.bodySmall,
                    ),
                    Text(
                      _currFmt.format(booking.monthlyShare),
                      style: AppTextStyles.price.copyWith(
                        color: isSplit
                            ? AppColors.secondaryDark
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Participant Card ──────────────────────────────────────────────────────
class _ParticipantCard extends StatelessWidget {
  const _ParticipantCard({
    required this.index,
    required this.participant,
    required this.booking,
    required this.repo,
  });
  final int index;
  final ReviewParticipant participant;
  final BookingSummary booking;
  final BookingRepository repo;

  @override
  Widget build(BuildContext context) {
    final p = participant;
    final isMain = index == 0;

    return SectionCard(
      title: isMain ? 'Pemesan Utama' : 'Teman Sekamar $index',
      icon: isMain ? Icons.person_rounded : Icons.person_add_rounded,
      children: p.available
          ? [
              InfoRowTile(
                icon: Icons.badge_outlined,
                label: 'Nama Lengkap',
                value: p.name,
              ),
              InfoRowTile(
                icon: Icons.email_outlined,
                label: 'Email',
                value: p.email,
              ),
              InfoRowTile(
                icon: Icons.phone_outlined,
                label: 'Nomor HP',
                value: p.phone.isEmpty ? '-' : p.phone,
              ),
              InfoRowTile(
                icon: Icons.work_outline_rounded,
                label: 'Pekerjaan',
                value: p.job.isEmpty ? '-' : p.job,
              ),
              InfoRowTile(
                icon: Icons.location_on_outlined,
                label: 'Kota Asal',
                value: p.city.isEmpty ? '-' : p.city,
                isLast: true,
              ),
              const SizedBox(height: 14),
              Text(
                'Berkas Identitas',
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.grey700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 10),
              for (final kind in ['ktp', 'kk'])
                _Document(
                  key: ValueKey((p.uid, kind)),
                  repo: repo,
                  bookingId: booking.id,
                  uid: p.uid,
                  kind: kind,
                  solo: booking.fromReservation,
                ),
            ]
          : [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.warningLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.warning,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Profil tidak tersedia untuk peninjauan.',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
    );
  }
}

// ── Document Widget ───────────────────────────────────────────────────────
class _Document extends StatefulWidget {
  const _Document({
    super.key,
    required this.repo,
    required this.bookingId,
    required this.uid,
    required this.kind,
    required this.solo,
  });
  final BookingRepository repo;
  final String bookingId, uid, kind;
  final bool solo;

  @override
  State<_Document> createState() => _DocumentState();
}

class _DocumentState extends State<_Document> {
  MemoryImage? photo;
  bool loading = false;
  String? error;

  Future<void> open() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final Uint8List bytes = await widget.repo.document(
        widget.bookingId,
        widget.uid,
        widget.kind,
        solo: widget.solo,
      );
      if (mounted) setState(() => photo = MemoryImage(bytes));
    } catch (_) {
      if (mounted) setState(() => error = 'Dokumen belum dapat ditampilkan.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void clear() {
    photo?.evict();
    photo = null;
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.kind.toUpperCase();
    return DocumentPreviewCard(
      label: label,
      isAvailable: photo != null,
      imageProvider: photo,
      isLoading: loading,
      errorMessage: error,
      onLoad: open,
    );
  }
}
