import 'dart:typed_data';
import '../../../../data/repositories/reservation_repository.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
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
          content: Text(
            approve ? 'Pengajuan disetujui.' : 'Pengajuan ditolak.',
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
                    child: TextButton(
                      onPressed: () => setState(
                        () => pending = repo.pendingReview(
                          widget.booking.id,
                          widget.owner,
                          solo: widget.booking.fromReservation,
                        ),
                      ),
                      child: const Text(
                        'Akses pengajuan tidak tersedia. Periksa kembali',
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
  @override
  Widget build(BuildContext context) => FutureBuilder<List<ReviewParticipant>>(
    future: details,
    builder: (context, s) {
      if (s.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(
              () => details = widget.repo.review(
                widget.booking.id,
                solo: widget.booking.fromReservation,
              ),
            ),
            child: const Text('Gagal memuat biodata. Coba lagi'),
          ),
        );
      }
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final people = s.requireData;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.booking.name,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (widget.booking.months > 0)
            Text(
              '${widget.booking.people} orang · ${widget.booking.months} bulan',
            ),
          if (widget.booking.months > 0)
            Text(
              '${NumberFormat.currency(locale: "id_ID", symbol: "Rp ", decimalDigits: 0).format(widget.booking.monthlyShare)} per orang per bulan',
            ),
          if (widget.booking.start != null)
            Text(
              'Mulai ${DateFormat("d MMM yyyy", "id_ID").format(widget.booking.start!)}',
            ),
          if (widget.booking.notes.isNotEmpty)
            Text('Catatan penyewa: ${widget.booking.notes}'),
          for (final (i, p) in people.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i == 0 ? 'Pemesan utama' : 'Teman sekamar $i',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    if (!p.available)
                      const Text('Profil tidak tersedia untuk peninjauan.')
                    else ...[
                      Text(
                        p.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('Email: ${p.email}'),
                      Text('No. HP: ${p.phone.isEmpty ? "—" : p.phone}'),
                      Text('Pekerjaan: ${p.job.isEmpty ? "—" : p.job}'),
                      Text('Kota asal: ${p.city.isEmpty ? "—" : p.city}'),
                      for (final kind in ['ktp', 'kk'])
                        _Document(
                          key: ValueKey((p.uid, kind)),
                          repo: widget.repo,
                          bookingId: widget.booking.id,
                          uid: p.uid,
                          kind: kind,
                          solo: widget.booking.fromReservation,
                        ),
                    ],
                  ],
                ),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            children: [
              OutlinedButton(
                onPressed: widget.busy ? null : () => widget.decide(false),
                child: const Text('Tolak'),
              ),
              FilledButton(
                onPressed: widget.busy || people.any((p) => !p.available)
                    ? null
                    : () => widget.decide(true),
                child: const Text('ACC'),
              ),
            ],
          ),
          if (widget.busy) const LinearProgressIndicator(),
        ],
      );
    },
  );
}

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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton.icon(
        onPressed: loading
            ? null
            : photo == null
            ? open
            : () => setState(clear),
        icon: const Icon(Icons.badge_outlined),
        label: Text(
          '${photo == null ? "Lihat" : "Tutup"} ${widget.kind.toUpperCase()}',
        ),
      ),
      if (loading) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      if (photo != null)
        SizedBox(
          height: 220,
          width: double.infinity,
          child: InteractiveViewer(
            maxScale: 5,
            child: Image(
              image: photo!,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Center(child: Text('Berkas tidak dapat dibaca.')),
            ),
          ),
        ),
    ],
  );
}
