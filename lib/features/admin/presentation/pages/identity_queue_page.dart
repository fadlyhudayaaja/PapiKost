import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../../core/router/app_router.dart';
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
    appBar: AppBar(
      title: Text(
        widget.role == 'OWNER' ? 'Verifikasi Owner' : 'Verifikasi Renter',
      ),
    ),
    body: Column(
      children: [
        if (widget.role == 'OWNER')
          ListTile(
            leading: const Icon(Icons.apartment),
            title: const Text('Verifikasi properti dan kamar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.adminVerifyOwners),
          ),
        Expanded(
          child: StreamBuilder<List<UserModel>>(
            stream: users,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(
                      () => users = context
                          .read<AdminUserRepository>()
                          .applicants(widget.role),
                    ),
                    child: const Text('Muat ulang pengajuan'),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = snapshot.requireData;
              if (items.isEmpty) {
                return const Center(child: Text('Belum ada pengajuan berkas.'));
              }
              return ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final u = items[i];
                  return ListTile(
                    title: Text(u.name),
                    subtitle: Text(
                      '${u.email}\n${statusLabel(u.verificationStatus)}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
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

String statusLabel(String status) => switch (status) {
  'BELUM_UPLOAD' => 'Belum upload',
  'MENUNGGU_VERIFIKASI' => 'Dalam proses',
  'TERVERIFIKASI' => 'Terverifikasi',
  'DITOLAK' => 'Ditolak',
  _ => status,
};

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

  Widget document(CloudinaryRepository media, String url, double height) =>
      PrivatePhotoImage(
        url: url,
        repository: media,
        height: height,
        fit: BoxFit.contain,
      );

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
          const SnackBar(content: Text('Keputusan dan notifikasi tersimpan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AdminUserRepository.errorMessage(e))),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Detail verifikasi')),
      body: StreamBuilder<UserModel?>(
        stream: updates,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Pengajuan tidak dapat dibuka.'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final u = snapshot.data;
          if (u == null) {
            return const Center(child: Text('Pengajuan tidak tersedia.'));
          }
          final canReview =
              u.isActive &&
              u.verificationStatus == 'MENUNGGU_VERIFIKASI' &&
              !busy;
          final media = context.read<CloudinaryRepository>();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(u.name, style: Theme.of(context).textTheme.headlineSmall),
              Text(statusLabel(u.verificationStatus)),
              for (final field in {
                'Email': u.email,
                'Nomor HP': u.phone,
                'Pekerjaan': u.pekerjaan,
                'Kota asal': u.kotaAsal,
                if (u.rejectionReason != null)
                  'Alasan penolakan': u.rejectionReason!,
              }.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(field.key),
                  subtitle: Text(
                    field.value.isEmpty ? 'Belum diisi' : field.value,
                  ),
                ),
              for (final field in {
                'ktpUrl': 'KTP',
                'kkUrl': 'Kartu Keluarga',
                if (u.role == 'OWNER') 'dokumenPendukungUrl': 'Sertifikat kost',
              }.entries)
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(field.value),
                        trailing: const Icon(Icons.zoom_in),
                        onTap: available(media, u, field.key)
                            ? () => showDialog<void>(
                                context: context,
                                builder: (ctx) => Dialog(
                                  child: Consumer<AuthProvider>(
                                    builder: (ctx, auth, _) {
                                      if (auth.currentUser?.id != adminId ||
                                          !auth.isAdmin) {
                                        return const Text('Sesi berakhir.');
                                      }
                                      return InteractiveViewer(
                                        maxScale: 5,
                                        child: document(
                                          media,
                                          u.dokumen[field.key]!,
                                          420,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              )
                            : null,
                      ),
                      if (available(media, u, field.key))
                        document(media, u.dokumen[field.key]!, 140)
                      else
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('Pratinjau belum tersedia.'),
                        ),
                    ],
                  ),
                ),
              if (u.verificationStatus == 'MENUNGGU_VERIFIKASI') ...[
                FilledButton(
                  onPressed: canReview ? () => decide(u, true) : null,
                  child: const Text('Setujui'),
                ),
                OutlinedButton(
                  onPressed: canReview ? () => decide(u, false) : null,
                  child: const Text('Tolak'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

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
    title: const Text('Tolak pengajuan'),
    content: Form(
      key: form,
      child: TextFormField(
        autofocus: true,
        maxLines: 3,
        maxLength: 500,
        decoration: const InputDecoration(labelText: 'Alasan penolakan'),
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
          if (form.currentState!.validate()) Navigator.pop(context, reason);
        },
        child: const Text('Kirim keputusan'),
      ),
    ],
  );
}
