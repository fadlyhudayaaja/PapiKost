import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../owner/presentation/pages/booking_review_page.dart';

/// Keeps older reservations and their actions accessible alongside the new booking queue.
class BookingTabs extends StatelessWidget {
  const BookingTabs({
    super.key,
    required this.owner,
    required this.title,
    required this.legacy,
  });
  final bool owner;
  final String title;
  final Widget legacy;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<BookingRepository?>();
    final uid = context.watch<AuthProvider?>()?.currentUser?.id;
    if (repo == null || uid == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: legacy,
      );
    }
    return DefaultTabController(
      length: 2,
      initialIndex: 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Booking lainnya'),
              Tab(text: 'Reservasi solo & lama'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _BookingList(
              key: ValueKey((uid, owner)),
              uid: uid,
              owner: owner,
              repo: repo,
            ),
            legacy,
          ],
        ),
      ),
    );
  }
}

class _BookingList extends StatefulWidget {
  const _BookingList({
    super.key,
    required this.uid,
    required this.owner,
    required this.repo,
  });
  final String uid;
  final bool owner;
  final BookingRepository repo;
  @override
  State<_BookingList> createState() => _BookingListState();
}

class _BookingListState extends State<_BookingList> {
  late var stream = widget.repo.watch(widget.uid, owner: widget.owner);
  final rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  @override
  Widget build(BuildContext context) => StreamBuilder<List<BookingSummary>>(
    stream: stream,
    builder: (context, s) {
      if (s.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(
              () => stream = widget.repo.watch(widget.uid, owner: widget.owner),
            ),
            child: const Text('Muat ulang pengajuan'),
          ),
        );
      }
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final rows = s.requireData;
      if (rows.isEmpty) {
        return Center(
          child: Text(
            widget.owner
                ? 'Belum ada pengajuan yang menunggu pemilik.'
                : 'Belum ada pengajuan sewa.',
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final b = rows[i];
          return Card(
            child: ListTile(
              onTap: widget.owner
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            BookingReviewPage(booking: b, owner: widget.uid),
                      ),
                    )
                  : null,
              trailing: widget.owner
                  ? const Icon(Icons.chevron_right)
                  : b.status == 'MENUNGGU_TEMAN' &&
                        b.id.startsWith('${widget.uid}_')
                  ? TextButton(
                      child: const Text('Batalkan undangan'),
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Batalkan pengajuan patungan?'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Kembali'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Batalkan'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !mounted) return;
                        try {
                          await widget.repo.cancelInvitations(b.id);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Pengajuan gagal dibatalkan. Periksa status terbaru.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                    )
                  : null,
              title: Text(b.name),
              subtitle: Text(
                [
                  if (widget.owner) b.renter,
                  b.statusLabel,
                  '${b.people} orang · ${b.months} bulan · ${rupiah.format(b.monthlyShare)}/orang/bulan',
                ].join('\n'),
              ),
            ),
          );
        },
      );
    },
  );
}
