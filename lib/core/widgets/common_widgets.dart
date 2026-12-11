// lib/core/widgets/common_widgets.dart
//
// Design System komponen reusable untuk PapiKost Mobile.
// HANYA berisi UI — tidak ada logika bisnis.
//
// Komponen:
//  • SectionCard       — kartu putih pembungkus setiap grup informasi
//  • InfoRowTile       — baris ikon + label + nilai untuk biodata
//  • StatusBadge       — pill berwarna semantik untuk semua status
//  • DocumentPreviewCard — kartu dokumen identitas dengan tap-to-zoom
//  • StickyBottomActionBar — bar aksi bawah layar dengan tombol aksi

import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SECTION CARD
// Container putih dengan border halus, shadow lembut, dan header section.
// ═══════════════════════════════════════════════════════════════════════════
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.icon,
    required this.children,
    this.padding,
    this.headerAction,
  });

  final String? title;
  final IconData? icon;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final Widget? headerAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.primarySurface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, size: 17, color: AppColors.primary),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      title!,
                      style: AppTextStyles.h4.copyWith(
                        fontSize: 15,
                        color: AppColors.grey900,
                      ),
                    ),
                  ),
                  if (headerAction != null) headerAction!,
                ],
              ),
            ),
          if (title != null)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 16),
            ),
          Padding(
            padding: padding ?? const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// INFO ROW TILE
// Baris informasi dengan ikon kotak bulat, label abu-abu, dan nilai tebal.
// ═══════════════════════════════════════════════════════════════════════════
class InfoRowTile extends StatelessWidget {
  const InfoRowTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
    this.iconBg,
    this.isLast = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? iconColor;
  final Color? iconBg;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final effectiveIconColor = iconColor ?? AppColors.primary;
    final effectiveIconBg = iconBg ?? AppColors.primary.withValues(alpha: 0.08);
    final isEmpty = value.isEmpty || value == '-';

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: effectiveIconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: effectiveIconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.grey500,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isEmpty ? 'Belum diisi' : value,
                  style: isEmpty
                      ? AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.grey400,
                          fontStyle: FontStyle.italic,
                        )
                      : AppTextStyles.labelLarge.copyWith(
                          color: AppColors.grey800,
                          fontWeight: FontWeight.w600,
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

// ═══════════════════════════════════════════════════════════════════════════
// INFO ROW (simple, digunakan oleh SectionCard di profil)
// ═══════════════════════════════════════════════════════════════════════════
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
    this.iconBg,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? iconColor;
  final Color? iconBg;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InfoRowTile(
        icon: icon,
        label: label,
        value: value,
        iconColor: iconColor,
        iconBg: iconBg,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// MENU TILE (digunakan di profil untuk navigasi pengaturan)
// ═══════════════════════════════════════════════════════════════════════════
class MenuTile extends StatelessWidget {
  const MenuTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.iconColor,
    this.iconBg,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? subtitle;
  final Color? iconColor;
  final Color? iconBg;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final effectiveIconColor = iconColor ?? AppColors.primary;
    final effectiveIconBg = iconBg ?? AppColors.primary.withValues(alpha: 0.08);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: effectiveIconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: effectiveIconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.grey900,
                      ),
                    ),
                    if (subtitle != null)
                      Text(subtitle!, style: AppTextStyles.bodySmall),
                  ],
                ),
              ),
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.grey400,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// STATUS BADGE
// Pill berwarna semantik untuk semua status aplikasi.
// ═══════════════════════════════════════════════════════════════════════════
class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({
    super.key,
    required this.status,
    this.size = AppStatusBadgeSize.medium,
  });

  final String status;
  final AppStatusBadgeSize size;

  @override
  Widget build(BuildContext context) {
    final config = _resolve(status);
    final hPad = size == AppStatusBadgeSize.small ? 8.0 : 10.0;
    final vPad = size == AppStatusBadgeSize.small ? 3.0 : 5.0;
    final fontSize = size == AppStatusBadgeSize.small ? 9.0 : 11.0;
    final iconSize = size == AppStatusBadgeSize.small ? 10.0 : 12.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      decoration: BoxDecoration(
        color: config.bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: iconSize, color: config.fg),
          const SizedBox(width: 4),
          Text(
            config.label,
            style: AppTextStyles.labelSmall.copyWith(
              color: config.fg,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  _BadgeConfig _resolve(String s) {
    switch (s.toUpperCase()) {
      case 'TERVERIFIKASI':
      case 'ACC':
      case 'DISETUJUI':
      case 'SELESAI':
        return _BadgeConfig(
          label: _label(s),
          icon: Icons.check_circle_rounded,
          bg: const Color(0xFFDCFCE7),
          fg: const Color(0xFF15803D),
        );
      case 'MENUNGGU_VERIFIKASI':
      case 'MENUNGGU_OWNER':
      case 'PENDING':
      case 'MENUNGGU':
      case 'PROSES':
        return _BadgeConfig(
          label: _label(s),
          icon: Icons.hourglass_empty_rounded,
          bg: const Color(0xFFFEF3C7),
          fg: const Color(0xFFB45309),
        );
      case 'DIPROSES':
        return _BadgeConfig(
          label: 'Diproses',
          icon: Icons.pending_rounded,
          bg: const Color(0xFFDBEAFE),
          fg: const Color(0xFF1D4ED8),
        );
      case 'DITOLAK':
      case 'TOLAK':
        return _BadgeConfig(
          label: 'Ditolak',
          icon: Icons.cancel_rounded,
          bg: const Color(0xFFFEE2E2),
          fg: const Color(0xFFB91C1C),
        );
      case 'PATUNGAN':
      case 'SPLIT':
        return _BadgeConfig(
          label: 'Patungan',
          icon: Icons.people_rounded,
          bg: AppColors.secondary.withValues(alpha: 0.12),
          fg: AppColors.secondaryDark,
        );
      case 'SOLO':
        return _BadgeConfig(
          label: 'Solo',
          icon: Icons.person_rounded,
          bg: AppColors.primarySurface,
          fg: AppColors.primary,
        );
      case 'RENTER':
        return _BadgeConfig(
          label: 'Penyewa',
          icon: Icons.search_rounded,
          bg: AppColors.primarySurface,
          fg: AppColors.primary,
        );
      case 'OWNER':
        return _BadgeConfig(
          label: 'Pemilik',
          icon: Icons.house_rounded,
          bg: AppColors.secondary.withValues(alpha: 0.1),
          fg: AppColors.secondaryDark,
        );
      case 'ADMIN':
        return _BadgeConfig(
          label: 'Admin',
          icon: Icons.admin_panel_settings_rounded,
          bg: const Color(0xFFF3E8FF),
          fg: const Color(0xFF7C3AED),
        );
      case 'BELUM_UPLOAD':
        return _BadgeConfig(
          label: 'Belum Upload',
          icon: Icons.upload_file_outlined,
          bg: AppColors.grey100,
          fg: AppColors.grey600,
        );
      default:
        return _BadgeConfig(
          label: s,
          icon: Icons.info_outline_rounded,
          bg: AppColors.grey100,
          fg: AppColors.grey600,
        );
    }
  }

  String _label(String s) {
    switch (s.toUpperCase()) {
      case 'TERVERIFIKASI':
        return 'Terverifikasi';
      case 'ACC':
        return 'Disetujui';
      case 'DISETUJUI':
        return 'Disetujui';
      case 'SELESAI':
        return 'Selesai';
      case 'MENUNGGU_VERIFIKASI':
        return 'Menunggu';
      case 'MENUNGGU_OWNER':
        return 'Menunggu Owner';
      case 'PENDING':
        return 'Menunggu';
      case 'MENUNGGU':
        return 'Menunggu';
      case 'PROSES':
        return 'Diproses';
      default:
        return s;
    }
  }
}

enum AppStatusBadgeSize { small, medium }

class _BadgeConfig {
  final String label;
  final IconData icon;
  final Color bg, fg;

  const _BadgeConfig({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
  });
}

// ═══════════════════════════════════════════════════════════════════════════
// DOCUMENT PREVIEW CARD
// Kartu khusus dokumen identitas dengan preview gambar dan tap-to-zoom.
// Mendukung baik MemoryImage (bytes) maupun NetworkImage (url).
// ═══════════════════════════════════════════════════════════════════════════
class DocumentPreviewCard extends StatefulWidget {
  const DocumentPreviewCard({
    super.key,
    required this.label,
    this.isAvailable = false,
    this.imageProvider,
    this.onLoad,
    this.isLoading = false,
    this.errorMessage,
    this.status,
    this.child,
  });

  final String label;
  final bool isAvailable;
  final ImageProvider? imageProvider;
  final VoidCallback? onLoad;
  final bool isLoading;
  final String? errorMessage;
  final String? status;
  // Jika ingin menyediakan widget kustom (misal PrivatePhotoImage)
  final Widget? child;

  @override
  State<DocumentPreviewCard> createState() => _DocumentPreviewCardState();
}

class _DocumentPreviewCardState extends State<DocumentPreviewCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          InkWell(
            onTap: widget.isAvailable || widget.child != null
                ? () => setState(() => _expanded = !_expanded)
                : widget.onLoad,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.badge_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label,
                          style: AppTextStyles.labelLarge.copyWith(
                            fontSize: 13,
                          ),
                        ),
                        if (widget.status != null)
                          AppStatusBadge(
                            status: widget.status!,
                            size: AppStatusBadgeSize.small,
                          ),
                      ],
                    ),
                  ),
                  if (widget.isLoading)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (!widget.isAvailable && widget.child == null)
                    TextButton.icon(
                      onPressed: widget.onLoad,
                      icon: const Icon(Icons.visibility_outlined, size: 14),
                      label: const Text('Lihat'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    )
                  else
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: AppColors.grey500,
                      size: 20,
                    ),
                ],
              ),
            ),
          ),

          // Preview (expand/collapse)
          if (_expanded && (widget.isAvailable || widget.child != null)) ...[
            const Divider(height: 1),
            if (widget.child != null)
              Padding(padding: const EdgeInsets.all(12), child: widget.child)
            else if (widget.imageProvider != null)
              GestureDetector(
                onTap: () => _showFullscreen(context),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image(
                          image: widget.imageProvider!,
                          width: double.infinity,
                          height: 180,
                          fit: BoxFit.cover,
                          errorBuilder: (ctx, err, stack) => _placeholder(),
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
                ),
              ),
          ],

          if (widget.errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Text(
                widget.errorMessage!,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
              ),
            ),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(
    height: 180,
    decoration: BoxDecoration(
      color: AppColors.grey100,
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Center(
      child: Icon(Icons.image_not_supported_outlined, color: AppColors.grey400),
    ),
  );

  void _showFullscreen(BuildContext context) {
    if (widget.imageProvider == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dlgCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.pop(dlgCtx),
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                maxScale: 6,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image(
                    image: widget.imageProvider!,
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, stack) => const Text(
                      'Berkas tidak dapat dibaca.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// STICKY BOTTOM ACTION BAR
// Bar aksi bawah layar di atas navigation bar.
// ═══════════════════════════════════════════════════════════════════════════
class StickyBottomActionBar extends StatelessWidget {
  const StickyBottomActionBar({
    super.key,
    required this.children,
    this.padding,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          padding ??
          EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.of(context).padding.bottom + 12,
          ),
      decoration: BoxDecoration(
        color: AppColors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(children: children),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// DASHED UPLOAD BOX
// Kotak upload dengan border putus-putus, digunakan di halaman upload berkas.
// ═══════════════════════════════════════════════════════════════════════════
class DashedUploadBox extends StatelessWidget {
  const DashedUploadBox({
    super.key,
    required this.label,
    required this.icon,
    this.subtitle,
    this.onTap,
    this.isLoading = false,
    this.isUploaded = false,
    this.previewImage,
    this.accentColor,
  });

  final String label;
  final IconData icon;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool isLoading;
  final bool isUploaded;
  final Widget? previewImage;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? AppColors.primary;

    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isUploaded ? color.withValues(alpha: 0.04) : AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isUploaded ? color : AppColors.grey300,
            width: isUploaded ? 1.5 : 1,
            // Dashed simulation via custom painter is complex; use solid w/ softer color
          ),
        ),
        child: Column(
          children: [
            if (previewImage != null) ...[
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(13),
                ),
                child: SizedBox(
                  height: 160,
                  width: double.infinity,
                  child: previewImage,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_rounded, size: 16, color: color),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: AppTextStyles.labelMedium.copyWith(color: color),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '(Ganti)',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.grey400,
                      ),
                    ),
                  ],
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    if (isLoading)
                      const SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      )
                    else
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 28, color: color),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      label,
                      style: AppTextStyles.labelMedium.copyWith(
                        color: AppColors.grey700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.grey400,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// STAT CARD  (untuk dashboard grid 2x2)
// ═══════════════════════════════════════════════════════════════════════════
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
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
          border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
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

// ═══════════════════════════════════════════════════════════════════════════
// PROFILE HEADER SLIVER APP BAR  (reusable untuk Renter & Owner)
// ═══════════════════════════════════════════════════════════════════════════
class ProfileSliverHeader extends StatelessWidget {
  const ProfileSliverHeader({
    super.key,
    required this.name,
    required this.subtitle,
    this.verificationStatus,
    this.avatarUrl,
    this.onCollapsedTitle,
  });

  final String name;
  final String subtitle;
  final String? verificationStatus;
  final String? avatarUrl;
  final String? onCollapsedTitle;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 220,
      pinned: true,
      automaticallyImplyLeading: false,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: Container(
          decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 8),
                CircleAvatar(
                  radius: 42,
                  foregroundImage: avatarUrl != null
                      ? NetworkImage(avatarUrl!)
                      : null,
                  backgroundColor: AppColors.white.withValues(alpha: 0.2),
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: AppColors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                    if (verificationStatus != null) ...[
                      const SizedBox(width: 6),
                      AppStatusBadge(
                        status: verificationStatus!,
                        size: AppStatusBadgeSize.small,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      title: Text(
        onCollapsedTitle ?? name,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.white,
        ),
      ),
    );
  }
}
