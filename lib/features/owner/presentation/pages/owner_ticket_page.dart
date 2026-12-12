import '../../../../core/widgets/status_badge.dart';
import 'package:papikost_mobile/core/widgets/url_image.dart';
import '../../../../core/config/cloudinary_config.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../../data/models/ticket_model.dart';
import '../providers/owner_provider.dart';

class OwnerTicketPage extends StatefulWidget {
  const OwnerTicketPage({super.key});

  @override
  State<OwnerTicketPage> createState() => _OwnerTicketPageState();
}

class _OwnerTicketPageState extends State<OwnerTicketPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<OwnerProvider>().fetchTickets();
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OwnerProvider>();

    final pending = provider.tickets
        .where((t) => t.status == AppConstants.ticketStatusPending)
        .toList();
    final inProgress = provider.tickets
        .where((t) => t.status == AppConstants.ticketStatusInProgress)
        .toList();
    final done = provider.tickets
        .where((t) => t.status == AppConstants.ticketStatusDone)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text('Pusat Tiket Kerusakan'),
        automaticallyImplyLeading: false,
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Menunggu'),
                  const SizedBox(width: 4),
                  if (pending.isNotEmpty)
                    _CountBadge(pending.length, AppColors.warning),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Diproses'),
                  const SizedBox(width: 4),
                  if (inProgress.isNotEmpty)
                    _CountBadge(inProgress.length, AppColors.info),
                ],
              ),
            ),
            const Tab(text: 'Selesai'),
          ],
        ),
      ),
      body: SafeArea(
        child: provider.ticketLoading
            ? ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: 4,
                itemBuilder: (_, _) => const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: ListItemShimmer(),
                ),
              )
            : provider.ticketError != null
            ? ErrorState(
                message: provider.ticketError!,
                onRetry: provider.fetchTickets,
              )
            : TabBarView(
                controller: _tabCtrl,
                children: [
                  _TicketList(tickets: pending, provider: provider),
                  _TicketList(tickets: inProgress, provider: provider),
                  _TicketList(tickets: done, provider: provider),
                ],
              ),
      ),
    );
  }
}

class _TicketList extends StatelessWidget {
  final List<TicketModel> tickets;
  final OwnerProvider provider;

  const _TicketList({required this.tickets, required this.provider});

  @override
  Widget build(BuildContext context) {
    if (tickets.isEmpty) {
      return EmptyState(
        icon: Icons.build_outlined,
        title: 'Tidak Ada Tiket',
        subtitle: 'Tidak ada tiket kerusakan pada kategori ini.',
        buttonLabel: 'Muat Ulang',
        onButtonTap: provider.fetchTickets,
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => provider.fetchTickets(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: tickets.length,
        itemBuilder: (context, i) => _OwnerTicketCard(
          ticket: tickets[i],
          busy: provider.isSubmitting,
          onStatusChange: (id, status) =>
              _changeStatus(context, provider, id, status),
        ),
      ),
    );
  }

  Future<void> _changeStatus(
    BuildContext context,
    OwnerProvider provider,
    String ticketId,
    String newStatus,
  ) async {
    if (provider.isSubmitting) return;
    var note =
        tickets.firstWhere((item) => item.id == ticketId).ownerNote ?? '';
    final confirmedNote = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          newStatus == AppConstants.ticketStatusDone
              ? 'Selesaikan Laporan'
              : 'Proses Laporan',
        ),
        content: TextFormField(
          initialValue: note,
          maxLength: 2000,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Catatan untuk Penyewa (opsional)',
          ),
          onChanged: (value) => note = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, note),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (confirmedNote == null || !context.mounted) return;
    final success = await provider.updateTicketStatus(
      ticketId,
      newStatus,
      ownerNote: confirmedNote,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Status tiket diperbarui'
              : (provider.errorMessage ?? 'Gagal memperbarui status'),
        ),
        backgroundColor: success ? AppColors.success : AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  final Color color;
  const _CountBadge(this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Text(
          '$count',
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

// ── Ticket Card ──────────────────────────────────────────────────────────────
class _OwnerTicketCard extends StatelessWidget {
  final TicketModel ticket;
  final void Function(String, String) onStatusChange;
  final bool busy;

  const _OwnerTicketCard({
    required this.ticket,
    required this.onStatusChange,
    required this.busy,
  });

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy', 'id_ID');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _getCategoryColor(
                      ticket.category,
                    ).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _getCategoryIcon(ticket.category),
                    color: _getCategoryColor(ticket.category),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ticket.title, style: AppTextStyles.labelLarge),
                      Text(
                        'dari: ${ticket.renterName}',
                        style: AppTextStyles.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: _buildStatusDropdown(context),
          ),
          // Description
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Text(
              ticket.description,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.grey600),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Photos
          if (ticket.imageUrls.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: SizedBox(
                height: 90,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ticket.imageUrls.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    return GestureDetector(
                      onTap: () => _viewImage(context, ticket.imageUrls[i]),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: UrlImage(
                          requirePrivate: !CloudinaryConfig.isPublicTicket(
                            ticket.imageUrls[i],
                          ),
                          imageUrl: ticket.imageUrls[i],
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              const ShimmerBox(width: 90, height: 90),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],

          // Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 13,
                  color: AppColors.grey400,
                ),
                const SizedBox(width: 4),
                Text(
                  dateFmt.format(ticket.createdAt),
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusDropdown(BuildContext context) {
    final statuses = [
      AppConstants.ticketStatusPending,
      AppConstants.ticketStatusInProgress,
      AppConstants.ticketStatusDone,
    ];

    final labels = {
      AppConstants.ticketStatusPending: 'Menunggu',
      AppConstants.ticketStatusInProgress: 'Diproses',
      AppConstants.ticketStatusDone: 'Selesai',
    };

    final colors = {
      AppConstants.ticketStatusPending: AppColors.statusPending,
      AppConstants.ticketStatusInProgress: AppColors.statusInProgress,
      AppConstants.ticketStatusDone: AppColors.statusDone,
    };

    final bgs = {
      AppConstants.ticketStatusPending: AppColors.statusPendingBg,
      AppConstants.ticketStatusInProgress: AppColors.statusInProgressBg,
      AppConstants.ticketStatusDone: AppColors.statusDoneBg,
    };

    return GestureDetector(
      onTap: busy || ticket.status == AppConstants.ticketStatusDone
          ? null
          : () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                builder: (sheetCtx) => SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: AppColors.grey300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Text('Update Status Tiket', style: AppTextStyles.h4),
                        const SizedBox(height: 16),
                        ...statuses.map((s) {
                          final isCurrent = ticket.status == s;
                          final allowed =
                              (ticket.status ==
                                      AppConstants.ticketStatusPending &&
                                  s == AppConstants.ticketStatusInProgress) ||
                              (ticket.status ==
                                      AppConstants.ticketStatusInProgress &&
                                  s == AppConstants.ticketStatusDone);
                          return ListTile(
                            enabled: allowed || isCurrent,
                            onTap: !allowed
                                ? null
                                : () {
                                    Navigator.pop(sheetCtx);
                                    if (!isCurrent) {
                                      onStatusChange(ticket.id, s);
                                    }
                                  },
                            leading: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: bgs[s],
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                _getStatusIcon(s),
                                color: colors[s],
                                size: 18,
                              ),
                            ),
                            title: Text(
                              labels[s]!,
                              style: AppTextStyles.labelLarge,
                            ),
                            trailing: isCurrent
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: colors[s],
                                  )
                                : null,
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              );
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TicketStatusBadge(status: ticket.status),
            if (!busy && ticket.status != AppConstants.ticketStatusDone)
              const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    );
  }

  void _viewImage(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: UrlImage(
            requirePrivate: !CloudinaryConfig.isPublicTicket(url),
            imageUrl: url,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case AppConstants.ticketStatusInProgress:
        return Icons.pending_rounded;
      case AppConstants.ticketStatusDone:
        return Icons.check_circle_rounded;
      default:
        return Icons.hourglass_empty_rounded;
    }
  }

  Color _getCategoryColor(String cat) => switch (cat) {
    'AIR' => AppColors.catAir,
    'LISTRIK' => AppColors.catListrik,
    'MEBEL' => AppColors.catMebel,
    'STRUKTUR' => AppColors.catStruktur,
    _ => AppColors.catLainnya,
  };

  IconData _getCategoryIcon(String cat) => switch (cat) {
    'AIR' => Icons.water_drop_rounded,
    'LISTRIK' => Icons.bolt_rounded,
    'MEBEL' => Icons.chair_rounded,
    'STRUKTUR' => Icons.foundation_rounded,
    _ => Icons.build_outlined,
  };

  Map<String, String> get labels => {
    AppConstants.ticketStatusPending: 'Menunggu',
    AppConstants.ticketStatusInProgress: 'Diproses',
    AppConstants.ticketStatusDone: 'Selesai',
  };

  Map<String, Color> get bgs => {
    AppConstants.ticketStatusPending: AppColors.statusPendingBg,
    AppConstants.ticketStatusInProgress: AppColors.statusInProgressBg,
    AppConstants.ticketStatusDone: AppColors.statusDoneBg,
  };

  Map<String, Color> get colors => {
    AppConstants.ticketStatusPending: AppColors.statusPending,
    AppConstants.ticketStatusInProgress: AppColors.statusInProgress,
    AppConstants.ticketStatusDone: AppColors.statusDone,
  };
}
