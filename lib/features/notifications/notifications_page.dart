// lib/features/notifications/notifications_page.dart
//
// UI-ONLY overhaul. Logika bisnis (repo.inbox, markRead, answer) TIDAK diubah.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/booking_repository.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../data/repositories/notification_repository.dart';
import '../auth/presentation/providers/auth_provider.dart';

// ── Notification Bell (tidak diubah, sudah bagus) ─────────────────────────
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

// ══════════════════════════════════════════════════════════════════════════
// NOTIFICATIONS PAGE
// ══════════════════════════════════════════════════════════════════════════
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = context.watch<AuthProvider>().currentUser?.id;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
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
                    setState(() => notices = widget.repo.inbox(widget.uid)),
                child: const Text('Gagal memuat notifikasi. Coba lagi'),
              ),
            ],
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.requireData.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.notifications_off_outlined,
                size: 56,
                color: AppColors.grey300,
              ),
              const SizedBox(height: 12),
              Text(
                'Belum ada notifikasi.',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.grey500,
                ),
              ),
            ],
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: snapshot.requireData.length,
        itemBuilder: (context, i) {
          final n = snapshot.requireData[i];
          return _NotificationCard(
            notice: n,
            uid: widget.uid,
            repo: widget.repo,
          );
        },
      );
    },
  );
}

// ── Notification Card ─────────────────────────────────────────────────────
class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notice,
    required this.uid,
    required this.repo,
  });
  final AccountNotice notice;
  final String uid;
  final NotificationRepository repo;

  static final _timeFmt = DateFormat('dd MMM · HH:mm', 'id_ID');

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final isInvite = n.type == 'INVITE_PATUNGAN' && n.reference != null;
    final isUnread = !n.read;

    final (iconData, iconColor, iconBg) = _resolveIcon(n.type);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isUnread
            ? AppColors.primarySurface.withValues(alpha: 0.5)
            : AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isUnread
              ? AppColors.primary.withValues(alpha: 0.2)
              : const Color(0xFFE2E8F0),
          width: isUnread ? 1.2 : 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Ikon ────────────────────────────────────────────────
            Stack(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(iconData, color: iconColor, size: 22),
                ),
                if (isUnread)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.info,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),

            // ── Konten ──────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          style: AppTextStyles.labelLarge.copyWith(
                            color: AppColors.grey900,
                            fontWeight: isUnread
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isUnread)
                        IconButton(
                          tooltip: 'Tandai dibaca',
                          icon: const Icon(
                            Icons.done_all_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () async {
                            try {
                              await repo.markRead(n.id);
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Gagal menandai notifikasi.'),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),

                  // Body notifikasi
                  if (isInvite)
                    n.inviteStatus == 'PENDING' && n.isArchivedInvite(uid)
                        ? Text(
                            'Undangan versi lama. Hubungi pemohon untuk memperbarui pengajuan.',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.grey500,
                            ),
                          )
                        : _Invite(key: ValueKey(n.id), notice: n)
                  else
                    Text(
                      n.message,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.grey600,
                      ),
                    ),

                  const SizedBox(height: 6),
                  // Timestamp
                  Text(
                    _timeFmt.format(
                      DateTime.fromMillisecondsSinceEpoch(
                        n.created?.millisecondsSinceEpoch ??
                            DateTime.now().millisecondsSinceEpoch,
                      ),
                    ),
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  (IconData, Color, Color) _resolveIcon(String? type) {
    switch (type) {
      case 'INVITE_PATUNGAN':
        return (
          Icons.people_rounded,
          AppColors.secondary,
          AppColors.secondary.withValues(alpha: 0.1),
        );
      case 'RESERVATION_STATUS':
        return (
          Icons.receipt_long_rounded,
          AppColors.primary,
          AppColors.primarySurface,
        );
      case 'TICKET_STATUS':
        return (
          Icons.build_circle_rounded,
          AppColors.warning,
          AppColors.warningLight,
        );
      default:
        return (
          Icons.notifications_rounded,
          AppColors.info,
          AppColors.infoLight,
        );
    }
  }
}

// ── Invite Widget ─────────────────────────────────────────────────────────
class _Invite extends StatefulWidget {
  const _Invite({super.key, required this.notice});
  final AccountNotice notice;

  @override
  State<_Invite> createState() => _InviteState();
}

class _InviteState extends State<_Invite> {
  bool busy = false;
  String? confirmed;

  Future<void> answer(String value) async {
    if (busy || widget.notice.inviteStatus != 'PENDING') return;
    setState(() => busy = true);
    try {
      await context.read<BookingRepository>().answer(
        widget.notice.reference!,
        value,
        noticeId: widget.notice.id,
      );
      if (mounted) setState(() => confirmed = value);
    } on PendingRoomApplication catch (conflict) {
      if (!mounted) return;
      final cancel = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Ada pengajuan lain untuk kamar ini'),
          content: Text(
            '${conflict.message} Batalkan pengajuan Anda beserta undangannya agar Anda dapat menerima undangan ini.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Pertahankan pengajuan'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Batalkan pengajuan saya'),
            ),
          ],
        ),
      );
      if (cancel != true || !mounted) return;
      try {
        await context.read<BookingRepository>().cancelInvitations(
          conflict.bookingId,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Pengajuan lama dibatalkan. Tekan Terima untuk menerima undangan ini.',
              ),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Pembatalan belum terkonfirmasi. Periksa Riwayat Sewa.',
              ),
            ),
          );
        }
      }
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
    final status = n.inviteStatus == 'PENDING'
        ? confirmed ?? 'PENDING'
        : n.inviteStatus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n.message,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.grey600),
        ),
        if (n.monthlyShare != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.payments_outlined,
                  size: 14,
                  color: AppColors.secondaryDark,
                ),
                const SizedBox(width: 6),
                Text(
                  '${NumberFormat.currency(locale: "id_ID", symbol: "Rp ", decimalDigits: 0).format(n.monthlyShare)} / orang / bulan',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: AppColors.secondaryDark,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (status == 'PENDING')
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => answer('TOLAK'),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Tolak'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    minimumSize: const Size(0, 38),
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: busy ? null : () => answer('ACC'),
                  icon: busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Terima'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: AppColors.white,
                    minimumSize: const Size(0, 38),
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: status == 'ACC'
                  ? AppColors.successLight
                  : AppColors.errorLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  status == 'ACC'
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  size: 14,
                  color: status == 'ACC' ? AppColors.success : AppColors.error,
                ),
                const SizedBox(width: 6),
                Text(
                  switch (status) {
                    'ACC' => 'Anda menerima undangan.',
                    'TOLAK' => 'Anda menolak undangan.',
                    _ => 'Undangan sudah ditutup.',
                  },
                  style: AppTextStyles.labelSmall.copyWith(
                    color: status == 'ACC'
                        ? AppColors.success
                        : AppColors.error,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
