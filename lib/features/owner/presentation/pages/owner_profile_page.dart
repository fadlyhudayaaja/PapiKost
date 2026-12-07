import '../../../../data/models/picked_photo.dart';
import '../../../../core/widgets/photo_upload_field.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../features/auth/presentation/providers/auth_provider.dart';

class OwnerProfilePage extends StatelessWidget {
  const OwnerProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) return const SizedBox.shrink();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: CustomScrollView(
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
                        foregroundImage: user.avatarUrl == null
                            ? null
                            : NetworkImage(user.avatarUrl!),
                        backgroundColor: AppColors.white.withValues(alpha: 0.2),
                        child: Text(
                          user.name.isNotEmpty
                              ? user.name[0].toUpperCase()
                              : 'O',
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              user.isVerified
                                  ? Icons.verified_rounded
                                  : Icons.pending_outlined,
                              size: 13,
                              color: AppColors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              user.isVerified
                                  ? 'Pemilik Terverifikasi'
                                  : 'Pemilik Kost',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.white,
                              ),
                            ),
                          ],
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
                // ── Verification banner ─────────────────────────────────
                if (!user.isVerified) ...[
                  _VerifBanner(
                    onTap: () => context.push(AppRoutes.ownerVerification),
                  ),
                  const SizedBox(height: 14),
                ],

                // ── Informasi akun ───────────────────────────────────────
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

                // ── Verifikasi & Berkas ──────────────────────────────────
                SectionCard(
                  title: 'Verifikasi',
                  icon: Icons.shield_outlined,
                  children: [
                    MenuTile(
                      icon: Icons.verified_user_outlined,
                      label: 'Verifikasi Properti',
                      subtitle: user.isVerified
                          ? 'Terverifikasi'
                          : 'Ajukan verifikasi',
                      iconColor: user.isVerified
                          ? AppColors.success
                          : AppColors.warning,
                      iconBg: user.isVerified
                          ? AppColors.successLight
                          : AppColors.warningLight,
                      onTap: () async {
                        await context.push(AppRoutes.ownerVerification);
                        if (!context.mounted) return;
                        try {
                          await auth.refreshProfile();
                        } catch (_) {}
                      },
                    ),
                    MenuTile(
                      icon: Icons.folder_shared_outlined,
                      label: 'Upload Berkas Identitas',
                      onTap: () => context.push(AppRoutes.ownerDocuments),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Pengaturan ───────────────────────────────────────────
                SectionCard(
                  title: 'Pengaturan',
                  icon: Icons.settings_outlined,
                  children: [
                    MenuTile(
                      icon: Icons.edit_outlined,
                      label: 'Edit Profil',
                      onTap: () => _showEditProfile(context, auth),
                    ),
                    MenuTile(
                      icon: Icons.notifications_outlined,
                      label: 'Notifikasi',
                      onTap: () => context.push('/owner/notifications'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Logout ───────────────────────────────────────────────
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
      ),
    );
  }

  void _showEditProfile(BuildContext context, AuthProvider auth) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: auth,
          child: const _OwnerEditProfilePage(),
        ),
      ),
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
class _VerifBanner extends StatelessWidget {
  const _VerifBanner({required this.onTap});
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
              Icons.info_outline_rounded,
              color: AppColors.warning,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Ajukan verifikasi properti agar bisa menambah kost.',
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

// ── Edit profil owner (inline page) ──────────────────────────────────────────
class _OwnerEditProfilePage extends StatefulWidget {
  const _OwnerEditProfilePage();

  @override
  State<_OwnerEditProfilePage> createState() => _OwnerEditProfilePageState();
}

class _OwnerEditProfilePageState extends State<_OwnerEditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _avatar;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().currentUser!;
    _nameCtrl = TextEditingController(text: user.name);
    _phoneCtrl = TextEditingController(text: user.phone);
    _avatar = TextEditingController(text: user.avatarUrl);
    _bioCtrl = TextEditingController(text: user.bio ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _avatar.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_uploading || !_formKey.currentState!.validate()) return;
    final prov = context.read<AuthProvider>();
    final ok = await prov.updateProfile(
      avatarUrl: _avatar.text,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      bio: _bioCtrl.text.trim().isEmpty ? null : _bioCtrl.text.trim(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Profil berhasil diperbarui'
              : (prov.errorMessage ?? 'Gagal menyimpan'),
        ),
        backgroundColor: ok ? AppColors.success : AppColors.error,
      ),
    );
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profil')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              PhotoUploadField(
                controller: _avatar,
                label: 'Foto profil',
                purpose: PhotoPurpose.avatar,
                urlKey: const Key('owner-avatar'),
                onBusyChanged: (v) => setState(() => _uploading = v),
              ),
              AppTextField(
                controller: _nameCtrl,
                label: 'Nama Lengkap',
                prefixIcon: Icons.person_outline_rounded,
                textInputAction: TextInputAction.next,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Nama wajib diisi';
                  if (v.trim().length < 3) return 'Nama minimal 3 karakter';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _phoneCtrl,
                label: 'Nomor HP',
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                maxLength: 15,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Nomor HP wajib diisi';
                  }
                  if (v.trim().length < 10) return 'Nomor HP minimal 10 digit';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _bioCtrl,
                label: 'Bio (Opsional)',
                prefixIcon: Icons.description_outlined,
                maxLines: 3,
                maxLength: 200,
              ),
              const SizedBox(height: 28),
              AppButton(
                text: 'Simpan Perubahan',
                icon: Icons.save_rounded,
                isFullWidth: true,
                isLoading: prov.isUpdatingProfile,
                onPressed: prov.isUpdatingProfile ? null : _save,
              ),
              const SizedBox(height: 10),
              AppButton(
                text: 'Batal',
                isFullWidth: true,
                isOutlined: true,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
