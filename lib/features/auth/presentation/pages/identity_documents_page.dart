import 'package:dio/dio.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
      appBar: AppBar(title: const Text('Upload Berkas')),
      body:
          user == null ||
              !user.isActive ||
              !['OWNER', 'RENTER'].contains(user.role)
          ? const Center(child: Text('Silakan masuk kembali.'))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (user.verificationStatus != 'BELUM_UPLOAD')
                  Text(switch (user.verificationStatus) {
                    'MENUNGGU_VERIFIKASI' =>
                      'Berkas terkirim. Menunggu verifikasi admin.',
                    'TERVERIFIKASI' => 'Berkas Anda telah terverifikasi.',
                    'DITOLAK' => 'Pengajuan ditolak. Unggah berkas perbaikan.',
                    _ => 'Status pengajuan belum dikenali.',
                  }, style: Theme.of(context).textTheme.titleMedium),
                if (user.verificationStatus == 'DITOLAK')
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        user.rejectionReason ??
                            'Hubungi admin untuk informasi perbaikan.',
                      ),
                    ),
                  ),
                if ([
                  'BELUM_UPLOAD',
                  'DITOLAK',
                ].contains(user.verificationStatus))
                  _DocumentForm(
                    key: ValueKey((
                      user.id,
                      user.role,
                      user.verificationStatus,
                    )),
                    user: user,
                  ),
              ],
            ),
    );
  }
}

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
    'ktpUrl': 'KTP',
    'kkUrl': 'Kartu Keluarga (KK)',
    if (widget.user.role == 'OWNER')
      'dokumenPendukungUrl': 'Sertifikat / bukti kepemilikan kost',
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
        SnackBar(content: Text(AuthRepository.errorMessage(error))),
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
            'Foto sudah diunggah. Firestore menolak perubahan status pengajuan. Minta pengelola memeriksa status akun dan Rules verifikasi.',
          );
        }
        rethrow;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Berkas berhasil dikirim. Menunggu verifikasi admin.'),
          duration: Duration(seconds: 4),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Pilih foto dari perangkat (JPG, PNG, atau WebP, maksimal 5 MB per berkas). Foto dienkripsi sebelum diunggah untuk verifikasi.',
        ),
        for (final field in _labels.entries) ...[
          const SizedBox(height: 16),
          if (_selected[field.key] case final photo?)
            Image.memory(
              photo.bytes,
              height: 120,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Text('Pratinjau tidak tersedia.'),
            ),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_a_photo_outlined),
            onPressed: _busy ? null : () => _pick(field.key),
            label: Text(
              '${_selected.containsKey(field.key) ? 'Ganti' : 'Pilih'} ${field.value}',
            ),
          ),
          if (_uploaded.containsKey(field.key)) const Text('Berhasil diunggah'),
        ],
        if (_progress != null) ...[
          const LinearProgressIndicator(),
          Text(_progress!),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy || _selected.length != _labels.length
              ? null
              : _submit,
          child: Text(
            widget.user.verificationStatus == 'DITOLAK'
                ? 'Kirim ulang berkas'
                : 'Kirim berkas',
          ),
        ),
      ],
    );
  }
}
