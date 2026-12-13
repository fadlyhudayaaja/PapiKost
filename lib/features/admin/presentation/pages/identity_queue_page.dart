// lib/features/admin/presentation/pages/identity_queue_page.dart
//
// UI-ONLY overhaul. Logika bisnis (applicants stream, review, decide) TIDAK diubah.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../core/widgets/private_photo_image.dart';
import '../../../../data/models/user_model.dart';
import '../../../../data/repositories/admin_user_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/cloudinary_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class IdentityQueuePage extends StatefulWidget {
  const IdentityQueuePage({super.key, required this.role});
  final String role;

  @override
  State<IdentityQueuePage> createState() => _IdentityQueuePageState();
}

class _IdentityQueuePageState extends State<IdentityQueuePage> {
  late Stream<List<UserModel>> users = context
      .read<AdminUserRepository>()
      .applicants(widget.role);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.scaffold,
    appBar: AppBar(
      title: Text(
        widget.role == 'OWNER' ? 'Verifikasi Owner' : 'Verifikasi Renter',
      ),
    ),
    body: Column(
      children: [
        if (widget.role == 'OWNER')
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Material(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: () => context.push(AppRoutes.adminVerifyOwners),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFE2E8F0),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primarySurface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.apartment_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Verifikasi Properti & Kamar',
                              style: AppTextStyles.labelLarge,
                            ),
                            Text(
                              'Periksa pengajuan kost owner',
                              style: AppTextStyles.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.grey400,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: StreamBuilder<List<UserModel>>(
            stream: users,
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
                        onPressed: () => setState(
                          () => users = context
                              .read<AdminUserRepository>()
                              .applicants(widget.role),
                        ),
                        child: const Text('Muat ulang pengajuan'),
                      ),
                    ],
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = snapshot.requireData;
              if (items.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.inbox_rounded,
                        size: 56,
                        color: AppColors.grey300,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Belum ada pengajuan berkas.',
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
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final u = items[i];
                  return _ApplicantCard(
                    user: u,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => _ReviewPage(user: u)),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}

// ── Applicant Card ─────────────────────────────────────────────────────────
class _ApplicantCard extends StatelessWidget {
  const _ApplicantCard({required this.user, required this.onTap});
  final UserModel user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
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
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.primarySurface,
              child: Text(
                user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                style: AppTextStyles.h4.copyWith(color: AppColors.primary),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.name, style: AppTextStyles.labelLarge),
                  Text(
                    user.email,
                    style: AppTextStyles.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  AppStatusBadge(status: user.verificationStatus),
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

String statusLabel(String status) => switch (status) {
  'BELUM_UPLOAD' => 'Belum upload',
  'MENUNGGU_VERIFIKASI' => 'Dalam proses',
  'TERVERIFIKASI' => 'Terverifikasi',
  'DITOLAK' => 'Ditolak',
  _ => status,
};

// ══════════════════════════════════════════════════════════════════════════
// REVIEW PAGE  — Detail Verifikasi Admin
// ══════════════════════════════════════════════════════════════════════════
class _ReviewPage extends StatefulWidget {
  const _ReviewPage({required this.user});
  final UserModel user;

  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage> {
  bool busy = false;
  late final adminId = context.read<AuthProvider>().currentUser?.id;
  late final updates = context.read<AdminUserRepository>().applicant(
    widget.user.id,
  );

  bool available(CloudinaryRepository media, UserModel user, String field) {
    final url = user.dokumen[field] ?? '';
    return media.isPrivatePhoto(url);
  }

  Future<void> decide(UserModel u, bool approve) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final reason = approve
          ? ''
          : await showDialog<String>(
              context: context,
              builder: (_) => const RejectionDialog(),
            );
      if (!mounted ||
          reason == null ||
          context.read<AuthProvider>().currentUser?.id != adminId) {
        return;
      }
      if (approve) {
        final media = context.read<CloudinaryRepository>();
        for (final key in [
          'ktpUrl',
          'kkUrl',
          if (u.role == 'OWNER') 'dokumenPendukungUrl',
        ]) {
          final url = u.dokumen[key];
          if (url == null || !available(media, u, key)) {
            throw const AuthFailure('Dokumen belum tersedia untuk diperiksa.');
          }
          await media.readPrivatePhoto(url);
          if (!mounted ||
              context.read<AuthProvider>().currentUser?.id != adminId) {
            return;
          }
        }
      }
      await context.read<AdminUserRepository>().review(
        u,
        approve: approve,
        reason: reason,
      );
      if (mounted) {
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
                const Text('Keputusan dan notifikasi tersimpan.'),
              ],
            ),
            backgroundColor: approve ? AppColors.success : AppColors.error,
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
  Widget build(BuildContext context) {
    final admin = context.watch<AuthProvider>().currentUser;
    if (admin?.role != 'ADMIN' || admin?.id != adminId) {
      return const Scaffold(body: Center(child: Text('Sesi admin berakhir.')));
    }
    return StreamBuilder<UserModel?>(
      stream: updates,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Verifikasi')),
            body: const Center(child: Text('Pengajuan tidak dapat dibuka.')),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Verifikasi')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final u = snapshot.data;
        if (u == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Verifikasi')),
            body: const Center(child: Text('Pengajuan tidak tersedia.')),
          );
        }
        final canReview =
            u.isActive &&
            u.verificationStatus == 'MENUNGGU_VERIFIKASI' &&
            !busy;
        final media = context.read<CloudinaryRepository>();

        return Scaffold(
          backgroundColor: AppColors.scaffold,
          appBar: AppBar(title: const Text('Detail Verifikasi')),
          body: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Header Profil ─────────────────────────────────
                    _ProfileHeaderCard(user: u),
                    const SizedBox(height: 14),

                    // ── Biodata ───────────────────────────────────────
                    SectionCard(
                      title: 'Biodata Pemohon',
                      icon: Icons.person_outline_rounded,
                      children: [
                        InfoRowTile(
                          icon: Icons.email_outlined,
                          label: 'Email',
                          value: u.email,
                        ),
                        InfoRowTile(
                          icon: Icons.phone_outlined,
                          label: 'Nomor HP',
                          value: u.phone.isEmpty ? '-' : u.phone,
                        ),
                        InfoRowTile(
                          icon: Icons.work_outline_rounded,
                          label: 'Pekerjaan',
                          value: u.pekerjaan.isEmpty ? '-' : u.pekerjaan,
                        ),
                        InfoRowTile(
                          icon: Icons.location_on_outlined,
                          label: 'Kota Asal',
                          value: u.kotaAsal.isEmpty ? '-' : u.kotaAsal,
                          isLast: u.rejectionReason == null,
                        ),
                        if (u.rejectionReason != null)
                          InfoRowTile(
                            icon: Icons.cancel_outlined,
                            label: 'Alasan Penolakan',
                            value: u.rejectionReason!,
                            iconColor: AppColors.error,
                            iconBg: AppColors.errorLight,
                            isLast: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ── Berkas Identitas ──────────────────────────────
                    SectionCard(
                      title: 'Berkas Identitas',
                      icon: Icons.folder_outlined,
                      children: [
                        for (final field in {
                          'ktpUrl': 'Kartu Tanda Penduduk (KTP)',
                          'kkUrl': 'Kartu Keluarga (KK)',
                          if (u.role == 'OWNER')
                            'dokumenPendukungUrl': 'Sertifikat Kost',
                        }.entries)
                          _AdminDocumentCard(
                            key: ValueKey(field.key),
                            field: field.key,
                            label: field.value,
                            user: u,
                            media: media,
                            adminId: adminId,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),

              // ── Action bar ────────────────────────────────────────────
              if (u.verificationStatus == 'MENUNGGU_VERIFIKASI')
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: StickyBottomActionBar(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: canReview ? () => decide(u, false) : null,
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
                          onPressed: canReview ? () => decide(u, true) : null,
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Verifikasi / ACC'),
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
          ),
        );
      },
    );
  }
}

// ── Profile Header Card ───────────────────────────────────────────────────
class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.08),
            AppColors.primary.withValues(alpha: 0.02),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.primarySurface,
            child: Text(
              user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
              style: AppTextStyles.h3.copyWith(color: AppColors.primary),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, style: AppTextStyles.h4),
                const SizedBox(height: 4),
                Row(
                  children: [
                    AppStatusBadge(
                      status: user.role,
                      size: AppStatusBadgeSize.small,
                    ),
                    const SizedBox(width: 6),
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
    );
  }
}

// ── Admin Document Card ───────────────────────────────────────────────────
class _AdminDocumentCard extends StatefulWidget {
  const _AdminDocumentCard({
    super.key,
    required this.field,
    required this.label,
    required this.user,
    required this.media,
    required this.adminId,
  });

  final String field;
  final String label;
  final UserModel user;
  final CloudinaryRepository media;
  final String? adminId;

  @override
  State<_AdminDocumentCard> createState() => _AdminDocumentCardState();
}

class _AdminDocumentCardState extends State<_AdminDocumentCard> {
  bool _expanded = false;

  bool get _available {
    final url = widget.user.dokumen[widget.field] ?? '';
    return widget.media.isPrivatePhoto(url);
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.user.dokumen[widget.field];

    return DocumentPreviewCard(
      label: widget.label,
      isAvailable: _expanded && _available,
      onLoad: null,
      child: _available && url != null
          ? (_expanded
                ? GestureDetector(
                    onTap: () => _showZoom(context, url),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: PrivatePhotoImage(
                            url: url,
                            repository: widget.media,
                            height: 180,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          right: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.zoom_in_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Perbesar',
                                  style: AppTextStyles.caption.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : GestureDetector(
                    onTap: () => setState(() => _expanded = true),
                    child: Container(
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppColors.primarySurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.visibility_outlined,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Tampilkan ${widget.label}',
                              style: AppTextStyles.labelMedium.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ))
          : Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Pratinjau belum tersedia.',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.grey500,
                ),
              ),
            ),
    );
  }

  void _showZoom(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Consumer<AuthProvider>(
          builder: (_, auth, _) {
            if (auth.currentUser?.id != widget.adminId || !auth.isAdmin) {
              return const Text(
                'Sesi berakhir.',
                style: TextStyle(color: Colors.white),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
                Flexible(
                  child: InteractiveViewer(
                    maxScale: 6,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: PrivatePhotoImage(
                        url: url,
                        repository: widget.media,
                        height: 500,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ── Rejection Dialog ──────────────────────────────────────────────────────
class RejectionDialog extends StatefulWidget {
  const RejectionDialog({super.key});

  @override
  State<RejectionDialog> createState() => _RejectionDialogState();
}

class _RejectionDialogState extends State<RejectionDialog> {
  final form = GlobalKey<FormState>();
  String reason = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tolak Pengajuan'),
    content: Form(
      key: form,
      child: TextFormField(
        autofocus: true,
        maxLines: 3,
        maxLength: 500,
        decoration: const InputDecoration(
          labelText: 'Alasan penolakan',
          hintText: 'Jelaskan alasan penolakan berkas...',
        ),
        onChanged: (value) => reason = value.trim(),
        validator: (v) =>
            (v ?? '').trim().isEmpty ? 'Alasan wajib diisi.' : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, reason);
          }
        },
        style: FilledButton.styleFrom(backgroundColor: AppColors.error),
        child: const Text('Kirim Keputusan'),
      ),
    ],
  );
}
