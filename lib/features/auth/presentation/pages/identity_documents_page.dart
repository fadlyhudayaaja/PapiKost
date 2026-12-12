// lib/features/auth/presentation/pages/identity_documents_page.dart
//
// UI-ONLY overhaul. Logika bisnis (pick, upload, submit) TIDAK diubah.

import 'package:dio/dio.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../data/models/picked_photo.dart';
import '../../../../data/models/user_model.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/cloudinary_repository.dart';
import '../providers/auth_provider.dart';

class IdentityDocumentsPage extends StatelessWidget {
  const IdentityDocumentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(title: const Text('Upload Berkas Identitas')),
      body:
          user == null ||
              !user.isActive ||
              !['OWNER', 'RENTER'].contains(user.role)
          ? const Center(child: Text('Silakan masuk kembali.'))
          : _PageBody(user: user),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final status = user.verificationStatus;
    final canEdit = status == 'BELUM_UPLOAD' || status == 'DITOLAK';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        // ── Status Banner ─────────────────────────────────────────────
        _StatusBanner(status: status, rejectionReason: user.rejectionReason),
        const SizedBox(height: 20),

        // ── Instruksi ─────────────────────────────────────────────────
        if (canEdit) ...[
          SectionCard(
            title: 'Panduan Pengiriman Berkas',
            icon: Icons.info_outline_rounded,
            children: [
              _infoItem(
                Icons.photo_size_select_actual_outlined,
                'Format file: JPG, PNG, atau WebP (maks. 5 MB per berkas)',
              ),
              const SizedBox(height: 8),
              _infoItem(
                Icons.lock_outline_rounded,
                'Dokumen dienkripsi sebelum diunggah demi keamanan data',
              ),
              const SizedBox(height: 8),
              _infoItem(
                Icons.visibility_outlined,
                'Hanya admin yang dapat melihat dokumen Anda',
              ),
            ],
          ),
          const SizedBox(height: 20),

          _DocumentForm(
            key: ValueKey((user.id, user.role, user.verificationStatus)),
            user: user,
          ),
        ],
      ],
    );
  }

  Widget _infoItem(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.grey600),
          ),
        ),
      ],
    );
  }
}

// ── Status Banner ──────────────────────────────────────────────────────────
class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.status, this.rejectionReason});
  final String status;
  final String? rejectionReason;

  @override
  Widget build(BuildContext context) {
    if (status == 'BELUM_UPLOAD') return const SizedBox.shrink();

    final config = switch (status) {
      'MENUNGGU_VERIFIKASI' => (
        icon: Icons.hourglass_top_rounded,
        color: AppColors.warning,
        bg: const Color(0xFFFEF3C7),
        title: 'Berkas Sedang Ditinjau',
        subtitle: 'Admin kami akan memverifikasi berkas Anda segera.',
      ),
      'TERVERIFIKASI' => (
        icon: Icons.verified_rounded,
        color: AppColors.success,
        bg: const Color(0xFFDCFCE7),
        title: 'Berkas Terverifikasi',
        subtitle: 'Identitas Anda telah diverifikasi. Selamat!',
      ),
      'DITOLAK' => (
        icon: Icons.cancel_rounded,
        color: AppColors.error,
        bg: const Color(0xFFFEE2E2),
        title: 'Berkas Ditolak',
        subtitle: rejectionReason ?? 'Perbaiki berkas dan kirim ulang.',
      ),
      _ => (
        icon: Icons.info_outline_rounded,
        color: AppColors.grey500,
        bg: AppColors.grey100,
        title: 'Status Tidak Dikenali',
        subtitle: 'Hubungi admin untuk informasi lebih lanjut.',
      ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: config.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: config.color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: config.color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(config.icon, color: config.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  config.title,
                  style: AppTextStyles.labelLarge.copyWith(color: config.color),
                ),
                const SizedBox(height: 4),
                Text(
                  config.subtitle,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: config.color.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Document Form ─────────────────────────────────────────────────────────
class _DocumentForm extends StatefulWidget {
  const _DocumentForm({super.key, required this.user});
  final UserModel user;
  @override
  State<_DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<_DocumentForm> {
  final _selected = <String, PickedPhoto>{};
  final _uploaded = <String, String>{};
  final _cancel = CancelToken();
  bool _busy = false;
  String? _progress;

  Map<String, String> get _labels => {
    'ktpUrl': 'Kartu Tanda Penduduk (KTP)',
    'kkUrl': 'Kartu Keluarga (KK)',
    if (widget.user.role == 'OWNER')
      'dokumenPendukungUrl': 'Sertifikat / Bukti Kepemilikan',
  };

  Map<String, IconData> get _icons => {
    'ktpUrl': Icons.credit_card_rounded,
    'kkUrl': Icons.family_restroom_rounded,
    'dokumenPendukungUrl': Icons.home_work_rounded,
  };

  @override
  void dispose() {
    _cancel.cancel();
    for (final photo in _selected.values) {
      MemoryImage(photo.bytes).evict();
    }
    super.dispose();
  }

  void _message(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AuthRepository.errorMessage(error)),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<void> _pick(String field) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final photo = await context.read<CloudinaryRepository>().pickImageFile();
      if (!mounted || photo == null) return;
      final previous = _selected[field];
      if (previous != null) MemoryImage(previous.bytes).evict();
      setState(() {
        _selected[field] = photo;
        _uploaded.remove(field);
      });
    } catch (error) {
      _message(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final auth = context.read<AuthProvider>();
    final media = context.read<CloudinaryRepository>();
    final uid = widget.user.id;
    setState(() => _busy = true);
    try {
      if (!media.canUpload(PhotoPurpose.identity)) {
        throw const AuthFailure('Preset unggah berkas belum diisi.');
      }
      for (final field in _labels.entries) {
        if (!mounted ||
            auth.currentUser?.id != uid ||
            media.currentUid != uid) {
          throw const AuthFailure('Sesi berubah. Silakan masuk kembali.');
        }
        if (_uploaded.containsKey(field.key)) continue;
        setState(() => _progress = 'Mengunggah ${field.value}…');
        final url = await media.uploadPhoto(
          _selected[field.key]!,
          PhotoPurpose.identity,
          cancelToken: _cancel,
        );
        if (!mounted) return;
        _uploaded[field.key] = url;
      }
      setState(() => _progress = 'Mengirim pengajuan…');
      try {
        await auth.submitIdentity(uid, {
          'dokumenPendukungUrl': null,
          ..._uploaded,
        });
      } on FirebaseException catch (error) {
        if (error.code == 'permission-denied') {
          throw const AuthFailure(
            'Foto sudah diunggah. Firestore menolak perubahan status pengajuan.',
          );
        }
        rethrow;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: AppColors.white,
                size: 18,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Berkas berhasil dikirim. Menunggu verifikasi admin.',
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (error) {
      _message(error);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _selected.length == _labels.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Upload boxes ──────────────────────────────────────────────
        for (final entry in _labels.entries) ...[
          _buildUploadCard(entry.key, entry.value),
          const SizedBox(height: 12),
        ],

        const SizedBox(height: 8),

        // ── Progress ──────────────────────────────────────────────────
        if (_progress != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primarySurface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _progress!,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // ── Submit ────────────────────────────────────────────────────
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _busy || !allSelected ? null : _submit,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: Text(
              widget.user.verificationStatus == 'DITOLAK'
                  ? 'Kirim Ulang Berkas'
                  : 'Kirim Berkas',
              style: AppTextStyles.button,
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUploadCard(String field, String label) {
    final photo = _selected[field];
    final uploaded = _uploaded.containsKey(field);
    final icon = _icons[field] ?? Icons.upload_file_outlined;

    return DashedUploadBox(
      label: label,
      icon: icon,
      subtitle: uploaded ? 'Berhasil diunggah ✓' : 'Ketuk untuk memilih foto',
      isLoading: _busy,
      isUploaded: photo != null || uploaded,
      accentColor: uploaded ? AppColors.success : AppColors.primary,
      onTap: () => _pick(field),
      previewImage: photo != null
          ? Image.memory(
              photo.bytes,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Center(child: Text('Pratinjau tidak tersedia.')),
            )
          : null,
    );
  }
}
