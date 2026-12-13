// lib/features/admin/presentation/pages/admin_users_page.dart
//
// UI-ONLY overhaul. Logika bisnis (load, search, filterRole, filterStatus,
// setActive) TIDAK diubah.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../providers/admin_users_provider.dart';
import 'identity_queue_page.dart';
import '../../../../data/repositories/admin_user_repository.dart';
import '../../../../data/models/user_model.dart';

String _roleLabel(String role) => switch (role) {
  'OWNER' => 'Pemilik',
  'RENTER' => 'Penyewa',
  'ADMIN' => 'Admin',
  _ => role,
};

class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key});

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AdminUsersProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdminUsersProvider>();
    final users = provider.users;

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text('Manajemen Pengguna'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: provider.state == UsersLoadState.loading
                ? null
                : provider.load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Search & Filter ──────────────────────────────────────
          Container(
            color: AppColors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                // Search bar
                TextField(
                  onChanged: provider.search,
                  decoration: InputDecoration(
                    hintText: 'Cari nama, email, nomor HP, atau UID',
                    prefixIcon: const Icon(Icons.search_rounded),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.grey200),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.grey200),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    filled: true,
                    fillColor: AppColors.inputBg,
                  ),
                ),
                const SizedBox(height: 10),

                // Role filter chips
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final role in <String?>[
                        null,
                        'RENTER',
                        'OWNER',
                        'ADMIN',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(
                              role == null ? 'Semua' : _roleLabel(role),
                            ),
                            selected: provider.role == role,
                            onSelected: (_) => provider.filterRole(role),
                            selectedColor: AppColors.primary,
                            backgroundColor: AppColors.white,
                            labelStyle: AppTextStyles.labelMedium.copyWith(
                              color: provider.role == role
                                  ? AppColors.white
                                  : AppColors.grey700,
                            ),
                            side: BorderSide(
                              color: provider.role == role
                                  ? AppColors.primary
                                  : AppColors.grey300,
                            ),
                            checkmarkColor: AppColors.white,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Status filter
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final s in [
                        'ALL',
                        'BELUM_UPLOAD',
                        'MENUNGGU_VERIFIKASI',
                        'TERVERIFIKASI',
                        'DITOLAK',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(
                              s == 'ALL' ? 'Semua Status' : statusLabel(s),
                            ),
                            selected: (provider.status ?? 'ALL') == s,
                            onSelected: (_) =>
                                provider.filterStatus(s == 'ALL' ? null : s),
                            selectedColor: AppColors.secondary,
                            backgroundColor: AppColors.white,
                            labelStyle: AppTextStyles.labelMedium.copyWith(
                              color: (provider.status ?? 'ALL') == s
                                  ? AppColors.white
                                  : AppColors.grey700,
                              fontSize: 11,
                            ),
                            side: BorderSide(
                              color: (provider.status ?? 'ALL') == s
                                  ? AppColors.secondary
                                  : AppColors.grey300,
                            ),
                            checkmarkColor: AppColors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Count info ───────────────────────────────────────────
          if (provider.state == UsersLoadState.loaded)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Text(
                    '${users.length} dari ${provider.total} pengguna',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.grey500,
                    ),
                  ),
                ],
              ),
            ),

          // ── List ─────────────────────────────────────────────────
          Expanded(
            child: switch (provider.state) {
              UsersLoadState.initial || UsersLoadState.loading => const Center(
                child: CircularProgressIndicator(),
              ),
              UsersLoadState.error => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 48,
                        color: AppColors.grey400,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        provider.error!,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: provider.load,
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ),
              UsersLoadState.loaded =>
                users.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.person_search_rounded,
                              size: 56,
                              color: AppColors.grey300,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              provider.total == 0
                                  ? 'Belum ada pengguna terdaftar.'
                                  : 'Tidak ada pengguna yang cocok.',
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.grey500,
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: provider.load,
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: users.length,
                          itemBuilder: (context, index) {
                            final user = users[index];
                            return _UserCard(
                              user: user,
                              onTap: () => _showUser(context, user.id),
                            );
                          },
                        ),
                      ),
            },
          ),
        ],
      ),
    );
  }

  void _showUser(BuildContext context, String id) {
    final provider = context.read<AdminUsersProvider>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ChangeNotifierProvider.value(
        value: provider,
        child: _UserDetails(id: id),
      ),
    );
  }
}

// ── User Card ─────────────────────────────────────────────────────────────
class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onTap});
  final UserModel user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isActive = user.isActive;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isActive ? AppColors.white : AppColors.grey50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? const Color(0xFFE2E8F0) : AppColors.grey200,
            width: 0.8,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: isActive
                      ? AppColors.primarySurface
                      : AppColors.grey100,
                  child: Text(
                    user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                    style: AppTextStyles.h4.copyWith(
                      color: isActive ? AppColors.primary : AppColors.grey400,
                    ),
                  ),
                ),
                if (!isActive)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: const BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.block_rounded,
                        size: 9,
                        color: AppColors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name.isEmpty ? '(tanpa nama)' : user.name,
                    style: AppTextStyles.labelLarge.copyWith(
                      color: isActive ? AppColors.grey900 : AppColors.grey500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    user.email,
                    style: AppTextStyles.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      AppStatusBadge(
                        status: user.role,
                        size: AppStatusBadgeSize.small,
                      ),
                      AppStatusBadge(
                        status: user.verificationStatus,
                        size: AppStatusBadgeSize.small,
                      ),
                      if (!isActive)
                        const AppStatusBadge(
                          status: 'DITOLAK',
                          size: AppStatusBadgeSize.small,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.grey400,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

// ── User Details Bottom Sheet ─────────────────────────────────────────────
class _UserDetails extends StatelessWidget {
  const _UserDetails({required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AdminUsersProvider>().userById(id);
    if (user == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Data pengguna tidak tersedia.'),
        ),
      );
    }
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppColors.primarySurface,
                  child: Text(
                    user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                    style: AppTextStyles.h3.copyWith(color: AppColors.primary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name, style: AppTextStyles.h4),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        children: [
                          AppStatusBadge(
                            status: user.role,
                            size: AppStatusBadgeSize.small,
                          ),
                          AppStatusBadge(
                            status: user.verificationStatus,
                            size: AppStatusBadgeSize.small,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Info
            SectionCard(
              title: 'Detail Pengguna',
              icon: Icons.person_outline_rounded,
              children: [
                InfoRowTile(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: user.email,
                ),
                InfoRowTile(
                  icon: Icons.phone_outlined,
                  label: 'Nomor HP',
                  value: user.phone.isEmpty ? '-' : user.phone,
                ),
                InfoRowTile(
                  icon: Icons.work_outline_rounded,
                  label: 'Pekerjaan',
                  value: user.pekerjaan.isEmpty ? '-' : user.pekerjaan,
                ),
                InfoRowTile(
                  icon: Icons.location_on_outlined,
                  label: 'Kota Asal',
                  value: user.kotaAsal.isEmpty ? '-' : user.kotaAsal,
                ),
                InfoRowTile(
                  icon: Icons.fingerprint_rounded,
                  label: 'UID',
                  value: user.id,
                ),
                InfoRowTile(
                  icon: Icons.toggle_on_rounded,
                  label: 'Status Akun',
                  value: user.isActive ? 'Aktif' : 'Suspend',
                  iconColor: user.isActive
                      ? AppColors.success
                      : AppColors.error,
                  iconBg: user.isActive
                      ? AppColors.successLight
                      : AppColors.errorLight,
                ),
                if (user.role == 'OWNER')
                  InfoRowTile(
                    icon: Icons.verified_rounded,
                    label: 'Verifikasi Properti',
                    value: user.isVerified
                        ? 'Terverifikasi'
                        : 'Belum terverifikasi',
                    iconColor: user.isVerified
                        ? AppColors.success
                        : AppColors.warning,
                    iconBg: user.isVerified
                        ? AppColors.successLight
                        : AppColors.warningLight,
                  ),
                if (user.createdAt != null)
                  InfoRowTile(
                    icon: Icons.calendar_today_outlined,
                    label: 'Terdaftar',
                    value: DateFormat(
                      'dd MMM yyyy HH:mm',
                      'id_ID',
                    ).format(user.createdAt!),
                    isLast: true,
                  ),
                if (user.bio?.isNotEmpty == true)
                  InfoRowTile(
                    icon: Icons.description_outlined,
                    label: 'Bio',
                    value: user.bio!,
                    isLast: true,
                  ),
              ],
            ),
            const SizedBox(height: 14),

            if (user.role == 'OWNER')
              ElevatedButton.icon(
                icon: const Icon(Icons.verified_user_outlined, size: 18),
                label: const Text('Buka Verifikasi Pemilik'),
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  router.push(AppRoutes.adminVerifyOwners);
                },
              ),

            if (user.id != context.read<AdminUsersProvider>().adminId) ...[
              const SizedBox(height: 10),
              _AccountActions(user: user),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Account Actions ───────────────────────────────────────────────────────
class _AccountActions extends StatefulWidget {
  const _AccountActions({required this.user});
  final UserModel user;

  @override
  State<_AccountActions> createState() => _AccountActionsState();
}

class _AccountActionsState extends State<_AccountActions> {
  bool busy = false;

  Future<void> change() async {
    if (busy) return;
    final user = widget.user;
    final provider = context.read<AdminUsersProvider>();
    final adminId = provider.adminId;
    final verb = user.isActive ? 'Suspend' : 'Aktifkan';
    setState(() => busy = true);
    try {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('$verb akun?'),
          content: Text(
            '$verb akses PapiKost untuk ${user.email}? Profil dan login Authentication tetap tersimpan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: user.isActive
                    ? AppColors.error
                    : AppColors.success,
              ),
              child: Text(verb),
            ),
          ],
        ),
      );
      if (yes != true || !mounted || provider.adminId != adminId) return;
      await provider.setActive(user.id, !user.isActive);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Perubahan akun tersimpan.'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AdminUserRepository.errorMessage(e)),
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
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy ? null : change,
    icon: Icon(
      widget.user.isActive ? Icons.block_rounded : Icons.check_circle_outline,
      size: 18,
    ),
    label: Text(widget.user.isActive ? 'Suspend Akun' : 'Aktifkan Akun'),
    style: OutlinedButton.styleFrom(
      foregroundColor: widget.user.isActive
          ? AppColors.error
          : AppColors.success,
      side: BorderSide(
        color: widget.user.isActive ? AppColors.error : AppColors.success,
      ),
      minimumSize: const Size(double.infinity, 46),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
