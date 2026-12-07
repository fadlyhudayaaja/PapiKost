import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../../data/models/reservation_model.dart';
import '../../../../data/repositories/booking_repository.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';
import '../providers/owner_provider.dart';
import 'kost_management_page.dart';

class OwnerDashboardPage extends StatefulWidget {
  const OwnerDashboardPage({super.key});

  @override
  State<OwnerDashboardPage> createState() => _OwnerDashboardPageState();
}

class _OwnerDashboardPageState extends State<OwnerDashboardPage> {
  Stream<List<BookingSummary>>? _queue;
  String? _queueUid;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uid = context.watch<AuthProvider>().currentUser?.id;
    if (uid != _queueUid) {
      _queueUid = uid;
      _queue = uid == null
          ? null
          : context.read<BookingRepository?>()?.watch(uid, owner: true);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<OwnerProvider>().fetchDashboard();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OwnerProvider>();
    final auth = context.watch<AuthProvider>();
    final name = auth.currentUser?.name ?? 'Pemilik';

    return StreamBuilder<List<BookingSummary>>(
      key: ValueKey(_queueUid),
      stream: _queue,
      builder: (context, snapshot) => Scaffold(
        backgroundColor: AppColors.scaffold,
        body: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => provider.fetchDashboard(),
          child: CustomScrollView(
            slivers: [
              // ── Header ──────────────────────────────────────────────────
              SliverAppBar(
                expandedHeight: 190,
                pinned: true,
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    icon: const Icon(
                      Icons.home_work_rounded,
                      color: AppColors.white,
                    ),
                    tooltip: 'Kelola Properti',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const KostManagementPage(),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_rounded, color: AppColors.white),
                    tooltip: 'Tambah Kost',
                    onPressed: () {
                      if (provider.canManageRooms) {
                        context.push(AppRoutes.ownerAddKost);
                      } else {
                        context.push(AppRoutes.ownerDocuments);
                      }
                    },
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.pin,
                  background: Container(
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                    ),
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Halo, $name 👋',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Kelola properti dan reservasi Anda',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.white.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Quick action chips
                        Row(
                          children: [
                            _QuickChip(
                              icon: Icons.list_alt_rounded,
                              label: 'Reservasi',
                              onTap: () =>
                                  context.go(AppRoutes.reservationManagement),
                            ),
                            const SizedBox(width: 8),
                            _QuickChip(
                              icon: Icons.build_outlined,
                              label: 'Tiket',
                              onTap: () => context.go(AppRoutes.ownerTickets),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                title: const Text('Dashboard'),
              ),

              // ── Loading shimmer ───────────────────────────────────────
              if (provider.isLoading)
                SliverPadding(
                  padding: const EdgeInsets.all(20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, _) => const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: ShimmerBox(height: 80),
                      ),
                      childCount: 4,
                    ),
                  ),
                )
              else ...[
                // ── Stat cards ──────────────────────────────────────────
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  sliver: SliverGrid(
                    delegate: SliverChildListDelegate([
                      _StatCard(
                        icon: Icons.house_rounded,
                        label: 'Total Kamar',
                        value: '${provider.stats?.totalRooms ?? 0}',
                        color: AppColors.primary,
                      ),
                      _StatCard(
                        icon: Icons.people_rounded,
                        label: 'Kamar Terisi',
                        value: '${provider.stats?.occupiedRooms ?? 0}',
                        subtitle:
                            '${provider.stats?.occupancyRate.toStringAsFixed(0)}%',
                        color: AppColors.success,
                      ),
                      _StatCard(
                        icon: Icons.pending_actions_rounded,
                        label: 'Pengajuan',
                        value:
                            snapshot.hasError ||
                                (_queue != null && !snapshot.hasData)
                            ? '—'
                            : '${(provider.stats?.pendingReservations ?? 0) + (snapshot.data?.length ?? 0)}',
                        color: AppColors.warning,
                        onTap: () =>
                            context.go(AppRoutes.reservationManagement),
                      ),
                      _StatCard(
                        icon: Icons.build_circle_rounded,
                        label: 'Tiket Aktif',
                        value: '${provider.stats?.pendingTickets ?? 0}',
                        color: AppColors.error,
                        onTap: () => context.go(AppRoutes.ownerTickets),
                      ),
                    ]),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.25,
                        ),
                  ),
                ),

                // ── Reservasi pending ────────────────────────────────────
                if (provider.pendingReservations.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Reservasi Menunggu',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppColors.grey900,
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                context.go(AppRoutes.reservationManagement),
                            child: const Text('Lihat Semua'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (_, i) {
                          final res = provider.pendingReservations[i];
                          return _ReservationItem(res: res);
                        },
                        childCount: provider.pendingReservations.take(3).length,
                      ),
                    ),
                  ),
                ] else
                  const SliverPadding(
                    padding: EdgeInsets.only(bottom: 32),
                    sliver: SliverToBoxAdapter(child: SizedBox.shrink()),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Quick chip ────────────────────────────────────────────────────────────────
class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.white.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: AppColors.white),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Stat card ─────────────────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.grey200, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x08000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: color,
                        height: 1,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 11,
                            color: color.withValues(alpha: 0.7),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.grey500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Reservation item ──────────────────────────────────────────────────────────
class _ReservationItem extends StatelessWidget {
  const _ReservationItem({required this.res});
  final ReservationModel res;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.grey200, width: 0.8),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
            child: Text(
              res.renterName.isNotEmpty ? res.renterName[0].toUpperCase() : 'A',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  res.renterName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.grey900,
                  ),
                ),
                Text(
                  res.isSplitBill
                      ? 'Patungan • ${res.splitMemberCount ?? 0} orang'
                      : 'Sewa solo',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.grey500,
                  ),
                ),
              ],
            ),
          ),
          if (res.isSplitBill)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.people_rounded,
                size: 14,
                color: AppColors.secondary,
              ),
            ),
        ],
      ),
    );
  }
}
