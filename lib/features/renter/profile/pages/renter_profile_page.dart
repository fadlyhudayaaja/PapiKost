import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../../data/models/user_model.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';

enum _ProfileState { loading, error, success }

class RenterProfilePage extends StatefulWidget {
  const RenterProfilePage({super.key});

  @override
  State<RenterProfilePage> createState() => _RenterProfilePageState();
}

class _RenterProfilePageState extends State<RenterProfilePage> {
  _ProfileState _state = _ProfileState.loading;
  UserModel? _user;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _state = _ProfileState.loading;
      _error = '';
    });
    try {
      final auth = context.read<AuthProvider>();
      await auth.refreshProfile();
      if (!mounted) return;
      setState(() {
        _user = auth.currentUser!;
        _state = _ProfileState.success;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AuthRepository.errorMessage(e);
        _state = _ProfileState.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: switch (_state) {
          _ProfileState.loading => _buildSkeleton(),
          _ProfileState.error => ErrorState(message: _error, onRetry: _load),
          _ProfileState.success => _buildProfile(_user!),
        },
      ),
    );
  }

  Widget _buildSkeleton() {
    return ListView(
      children: const [
        ShimmerBox(height: 220, borderRadius: 0),
        Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              ShimmerBox(height: 20, width: 160),
              SizedBox(height: 10),
              ShimmerBox(height: 14, width: 220),
              SizedBox(height: 24),
              ShimmerBox(height: 100),
              SizedBox(height: 12),
              ShimmerBox(height: 160),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfile(UserModel user) {
    final auth = context.read<AuthProvider>();

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          expandedHeight: 220,
          pinned: true,
          automaticallyImplyLeading: false,
          flexibleSpace: FlexibleSpaceBar(
            collapseMode: CollapseMode.pin,
            background: Container(
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
              ),
              child: SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 8),
                    CircleAvatar(
                      radius: 42,
                        foregroundImage: user.avatarUrl == null ? null : NetworkImage(user.avatarUrl!),
                      backgroundColor: AppColors.white.withValues(alpha: 0.2),
                      child: Text(
                        user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      user.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Penyewa Kost',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          title: Text(
            user.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.white,
            ),
          ),
        ),

        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // ── Status verifikasi banner ──────────────────────────────
              if (!user.hasVerifiedIdentity) ...[
                _VerificationBanner(
                  onTap: () => context.push(AppRoutes.renterDocuments),
                ),
                const SizedBox(height: 16),
              ],

              // ── Informasi Akun ────────────────────────────────────────
              SectionCard(
                title: 'Informasi Akun',
                icon: Icons.person_outline_rounded,
                children: [
                  InfoRow(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    value: user.email.isNotEmpty ? user.email : '-',
                  ),
                  InfoRow(
                    icon: Icons.phone_outlined,
                    label: 'Nomor HP',
                    value: user.phone.isNotEmpty ? user.phone : '-',
                  ),
                  if (user.bio != null && user.bio!.isNotEmpty)
                    InfoRow(
                      icon: Icons.description_outlined,
                      label: 'Bio',
                      value: user.bio!,
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Aktivitas ─────────────────────────────────────────────
              SectionCard(
                title: 'Aktivitas',
                icon: Icons.history_rounded,
                children: [
                  MenuTile(
                    icon: Icons.receipt_long_outlined,
                    label: 'Riwayat Reservasi',
                    onTap: () => context.push(AppRoutes.renterReservations),
                  ),
                  MenuTile(
                    icon: Icons.build_outlined,
                    label: 'Laporan Kerusakan',
                    onTap: () => context.push(AppRoutes.renterTickets),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Pengaturan ────────────────────────────────────────────
              SectionCard(
                title: 'Pengaturan',
                icon: Icons.settings_outlined,
                children: [
                  MenuTile(
                    icon: Icons.folder_shared_outlined,
                    label: 'Upload Berkas Identitas',
                    subtitle: user.hasVerifiedIdentity
                        ? 'Terverifikasi'
                        : 'Belum diverifikasi',
                    iconColor: user.hasVerifiedIdentity
                        ? AppColors.success
                        : AppColors.warning,
                    iconBg: user.hasVerifiedIdentity
                        ? AppColors.successLight
                        : AppColors.warningLight,
                    onTap: () => context.push(AppRoutes.renterDocuments),
                  ),
                  MenuTile(
                    icon: Icons.edit_outlined,
                    label: 'Edit Profil',
                    onTap: () async {
                      final updated = await context.push<bool>(
                        AppRoutes.editProfileRenter,
                      );
                      if (updated == true) _load();
                    },
                  ),
                  MenuTile(
                    icon: Icons.notifications_outlined,
                    label: 'Notifikasi',
                    onTap: () => context.push('/renter/notifications'),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Logout ────────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context, auth),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Keluar dari Akun'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ],
    );
  }

  void _confirmLogout(BuildContext ctx, AuthProvider auth) {
    showDialog<void>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: const Text('Keluar'),
        content: const Text('Apakah Anda yakin ingin keluar?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(d);
              await auth.logout();
              if (ctx.mounted) ctx.go(AppRoutes.login);
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }
}

// ── Verification banner ───────────────────────────────────────────────────────
class _VerificationBanner extends StatelessWidget {
  const _VerificationBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.warningLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.warning,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Upload berkas identitas untuk bisa melakukan reservasi.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.warning,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.warning,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}
