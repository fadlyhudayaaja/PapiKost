import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/booking_repository.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../data/repositories/notification_repository.dart';
import '../auth/presentation/providers/auth_provider.dart';

class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider?>();
    final uid = auth?.currentUser?.id;
    final repo = context.read<NotificationRepository?>();
    if (uid == null || repo == null) return const SizedBox.shrink();
    return _Badge(
      key: ValueKey(uid),
      uid: uid,
      repo: repo,
      route: auth!.isOwner ? '/owner/notifications' : '/renter/notifications',
    );
  }
}

class _Badge extends StatefulWidget {
  const _Badge({
    super.key,
    required this.uid,
    required this.repo,
    required this.route,
  });
  final String uid, route;
  final NotificationRepository repo;
  @override
  State<_Badge> createState() => _BadgeState();
}

class _BadgeState extends State<_Badge> {
  late final count = widget.repo.unread(widget.uid);
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: count,
    builder: (context, snap) => IconButton(
      tooltip: 'Notifikasi',
      onPressed: () => context.push(widget.route),
      icon: Badge.count(
        count: snap.data ?? 0,
        isLabelVisible: !snap.hasError && (snap.data ?? 0) > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
    ),
  );
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = context.watch<AuthProvider>().currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: uid == null
          ? const SizedBox.shrink()
          : _Inbox(
              key: ValueKey(uid),
              uid: uid,
              repo: context.read<NotificationRepository>(),
            ),
    );
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox({super.key, required this.uid, required this.repo});
  final String uid;
  final NotificationRepository repo;
  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  late Stream<List<AccountNotice>> notices = widget.repo.inbox(widget.uid);
  @override
  Widget build(BuildContext context) => StreamBuilder<List<AccountNotice>>(
    stream: notices,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: () =>
                setState(() => notices = widget.repo.inbox(widget.uid)),
            child: const Text('Gagal memuat notifikasi. Coba lagi'),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.requireData.isEmpty) {
        return const Center(child: Text('Belum ada notifikasi.'));
      }
      return ListView.builder(
        itemCount: snapshot.requireData.length,
        itemBuilder: (context, i) {
          final n = snapshot.requireData[i];
          return Card(
            child: ListTile(
              leading: Icon(
                n.read
                    ? Icons.drafts_outlined
                    : Icons.mark_email_unread_outlined,
              ),
              title: Text(n.title),
              subtitle: n.type == 'INVITE_PATUNGAN' && n.reference != null
                  ? _Invite(key: ValueKey(n.id), notice: n)
                  : Text(n.message),
              trailing: n.read
                  ? null
                  : IconButton(
                      tooltip: 'Tandai dibaca',
                      icon: const Icon(Icons.done),
                      onPressed: () async {
                        try {
                          await widget.repo.markRead(n.id);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Gagal menandai notifikasi. Coba lagi.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                    ),
            ),
          );
        },
      );
    },
  );
}

class _Invite extends StatefulWidget {
  const _Invite({super.key, required this.notice});
  final AccountNotice notice;
  @override
  State<_Invite> createState() => _InviteState();
}

class _InviteState extends State<_Invite> {
  bool busy = false;
  Future<void> answer(String value) async {
    if (busy || widget.notice.inviteStatus != 'PENDING') return;
    setState(() => busy = true);
    try {
      await context.read<BookingRepository>().answer(
        widget.notice.reference!,
        value,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is AuthFailure
                  ? e.message
                  : 'Jawaban belum terkonfirmasi. Coba lagi.',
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
    final n = widget.notice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(n.message),
        if (n.monthlyShare != null)
          Text(
            '${NumberFormat.currency(locale: "id_ID", symbol: "Rp ", decimalDigits: 0).format(n.monthlyShare)} per orang per bulan',
          ),
        if (n.inviteStatus == 'PENDING')
          Wrap(
            children: [
              TextButton(
                onPressed: busy ? null : () => answer('ACC'),
                child: const Text('ACC'),
              ),
              TextButton(
                onPressed: busy ? null : () => answer('TOLAK'),
                child: const Text('Tolak'),
              ),
              if (busy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          )
        else
          Text(switch (n.inviteStatus) {
            'ACC' => 'Anda menerima undangan.',
            'TOLAK' => 'Anda menolak undangan.',
            _ => 'Undangan sudah ditutup.',
          }),
      ],
    );
  }
}
