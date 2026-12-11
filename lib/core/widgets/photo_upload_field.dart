import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/models/picked_photo.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/cloudinary_repository.dart';
import '../utils/image_url.dart';
import 'app_text_field.dart';
import 'url_image.dart';

enum _PhotoSource { gallery, camera, url, remove }

class PhotoUploadField extends StatefulWidget {
  const PhotoUploadField({
    super.key,
    required this.controller,
    required this.label,
    required this.purpose,
    required this.urlKey,
    this.required = false,
    this.readOnly = false,
    this.onBusyChanged,
    this.repository,
    this.bookingId,
  });

  final TextEditingController controller;
  final String label;
  final String? bookingId;
  final PhotoPurpose purpose;
  final Key urlKey;
  final bool required;
  final bool readOnly;
  final ValueChanged<bool>? onBusyChanged;
  final CloudinaryRepository? repository;

  @override
  State<PhotoUploadField> createState() => _PhotoUploadFieldState();
}

class _PhotoUploadFieldState extends State<PhotoUploadField> {
  late CloudinaryRepository _repository;
  PickedPhoto? _photo;
  String? _uploadedUrl;
  String? _error;
  bool _picking = false;
  bool _uploading = false;
  bool _reportedBusy = false;
  bool _showingSources = false;
  int _operation = 0;
  CancelToken? _cancel;
  final _fieldKey = GlobalKey<FormFieldState<String>>();
  bool get _busy => _picking || _uploading;

  Future<void> _showSources() async {
    if (widget.readOnly || _showingSources) return;
    if (!widget.purpose.isPublic) {
      await _choose(null);
      return;
    }
    _showingSources = true;
    final source = await showModalBottomSheet<_PhotoSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pilih sumber foto',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari Galeri'),
              enabled: !_busy,
              onTap: _busy
                  ? null
                  : () => Navigator.pop(context, _PhotoSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Kamera'),
              enabled: !_busy,
              onTap: _busy
                  ? null
                  : () => Navigator.pop(context, _PhotoSource.camera),
            ),
            if (widget.purpose == PhotoPurpose.kost)
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Gunakan URL'),
                onTap: () => Navigator.pop(context, _PhotoSource.url),
              ),
            if (_photo != null || widget.controller.text.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Hapus gambar'),
                onTap: () => Navigator.pop(context, _PhotoSource.remove),
              ),
          ],
        ),
      ),
    ).whenComplete(() => _showingSources = false);
    if (!mounted || widget.readOnly) return;
    switch (source) {
      case _PhotoSource.gallery:
        await _choose(ImageSource.gallery);
      case _PhotoSource.camera:
        await _choose(ImageSource.camera);
      case _PhotoSource.url:
        final value = await showDialog<String>(
          context: context,
          builder: (_) => _PhotoUrlDialog(
            initialValue: widget.controller.text,
            urlKey: widget.urlKey,
            required: widget.required,
          ),
        );
        if (mounted && !widget.readOnly && value != null) _useUrl(value);
      case _PhotoSource.remove:
        _useUrl('');
      case null:
        break;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _repository =
        widget.repository ??
        context.read<CloudinaryRepository?>() ??
        CloudinaryRepository.instance;
  }

  void _reportBusy() {
    if (_reportedBusy == _busy) return;
    _reportedBusy = _busy;
    widget.onBusyChanged?.call(_busy);
  }

  Future<void> _choose(ImageSource? source) async {
    if (_busy || widget.readOnly) return;
    final operation = ++_operation;
    setState(() {
      _picking = true;
      _error = null;
    });
    _reportBusy();
    try {
      final photo = source == null
          ? await _repository.pickImageFile()
          : await _repository.pickPhoto(source);
      if (!mounted || operation != _operation || photo == null) return;
      setState(() {
        _photo = photo;
        _uploadedUrl = null;
      });
      await _upload();
    } catch (error) {
      if (mounted && operation == _operation) {
        setState(() {
          _error = AuthRepository.errorMessage(error);
        });
      }
    } finally {
      if (mounted && operation == _operation) {
        setState(() {
          _picking = false;
        });
        _reportBusy();
      }
    }
  }

  Future<void> _upload() async {
    final photo = _photo;
    if (photo == null || _uploading) return;
    final operation = _operation;
    _cancel = CancelToken();
    setState(() {
      _uploading = true;
      _error = null;
    });
    _reportBusy();
    try {
      final url = await _repository.uploadPhoto(
        photo,
        widget.purpose,
        bookingId: widget.bookingId,
        cancelToken: _cancel,
      );
      if (!mounted || operation != _operation) return;
      setState(() {
        widget.controller.text = url;
        _uploadedUrl = url;
      });
      _fieldKey.currentState?.didChange(url);
    } catch (error) {
      if (mounted &&
          operation == _operation &&
          !(error is DioException && CancelToken.isCancel(error))) {
        setState(() {
          _error = AuthRepository.errorMessage(error);
        });
      }
    } finally {
      if (mounted && operation == _operation) {
        setState(() {
          _uploading = false;
        });
        _reportBusy();
      }
    }
  }

  void _useUrl(String value) {
    _operation++;
    _cancel?.cancel();
    setState(() {
      widget.controller.text = value;
      _photo = null;
      _uploadedUrl = null;
      _error = null;
      _picking = false;
      _uploading = false;
    });
    _fieldKey.currentState?.didChange(value);
    _reportBusy();
  }

  String? _validate() {
    if (_busy) return 'Tunggu hingga foto selesai diunggah.';
    if (_photo != null && _uploadedUrl == null) {
      return 'Unggah ulang foto atau pilih sumber gambar lain.';
    }
    final value = widget.controller.text;
    if (widget.required && value.trim().isEmpty) {
      return widget.purpose == PhotoPurpose.kost
          ? 'Pilih foto atau isi URL gambar.'
          : 'Pilih foto dokumen.';
    }
    if (!widget.purpose.isPublic && _repository.isPrivatePhoto(value)) {
      return null;
    }
    return ImageUrl.validate(value, required: widget.required);
  }

  @override
  void dispose() {
    _operation++;
    _cancel?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = ImageUrl.normalizeInput(widget.controller.text);
    final ticket =
        widget.purpose == PhotoPurpose.ticket ||
        widget.purpose == PhotoPurpose.roomTicket;
    final hasPhoto = _photo != null || url.isNotEmpty;
    return FormField<String>(
      key: _fieldKey,
      initialValue: widget.controller.text,
      validator: (_) => _validate(),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (ticket) ...[
            CustomPaint(
              painter: const _UploadBorder(),
              child: TextButton.icon(
                key: ValueKey('${widget.urlKey}-upload'),
                onPressed: widget.readOnly ? null : _showSources,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(hasPhoto ? 'Ganti foto' : 'Tambah foto'),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'URL foto bersifat publik. Hindari wajah dan data pribadi.',
            ),
            if (hasPhoto)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.readOnly ? null : () => _useUrl(''),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Hapus foto'),
                ),
              ),
          ] else
            OutlinedButton.icon(
              key: ValueKey('${widget.urlKey}-upload'),
              onPressed: widget.readOnly ? null : _showSources,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Upload gambar'),
            ),
          const SizedBox(height: 8),
          const Text('JPG, PNG, atau WebP. Maksimal 5 MB.'),
          if (_busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            Text(
              _picking && !_uploading
                  ? 'Membuka pemilih foto...'
                  : 'Mengunggah foto...',
            ),
          ],
          if (_photo != null ||
              ImageUrl.isValid(url) ||
              (!widget.purpose.isPublic &&
                  _repository.isPrivatePhoto(url))) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _photo != null
                  ? Image.memory(
                      _photo!.bytes,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox(
                        height: 150,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    )
                  : UrlImage(
                      requirePrivate: !widget.purpose.isPublic,
                      imageUrl: url,
                      height: 150,
                      width: double.infinity,
                      photoRepository: _repository,
                    ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            if (_photo != null)
              TextButton(
                onPressed: _busy || widget.readOnly ? null : _upload,
                child: const Text('Coba Unggah Lagi'),
              ),
          ],
          if (_uploadedUrl != null) const Text('Foto berhasil diunggah.'),
          if (_photo != null && _uploadedUrl == null)
            TextButton(
              onPressed: widget.readOnly
                  ? null
                  : () => _useUrl(widget.controller.text),
              child: const Text('Batalkan pilihan foto'),
            ),
          if (field.hasError) ...[
            const SizedBox(height: 8),
            Text(
              field.errorText!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _UploadBorder extends CustomPainter {
  const _UploadBorder();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(14),
        ),
      );
    final paint = Paint()
      ..color = const Color(0xff8394aa)
      ..style = PaintingStyle.stroke;
    for (final edge in path.computeMetrics()) {
      for (double start = 0; start < edge.length; start += 9) {
        canvas.drawPath(edge.extractPath(start, start + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_UploadBorder oldDelegate) => false;
}

class _PhotoUrlDialog extends StatefulWidget {
  const _PhotoUrlDialog({
    required this.initialValue,
    required this.urlKey,
    required this.required,
  });

  final String initialValue;
  final Key urlKey;
  final bool required;

  @override
  State<_PhotoUrlDialog> createState() => _PhotoUrlDialogState();
}

class _PhotoUrlDialogState extends State<_PhotoUrlDialog> {
  late final _controller = TextEditingController(text: widget.initialValue);
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Gunakan URL gambar'),
      content: Form(
        key: _formKey,
        child: AppTextField(
          key: widget.urlKey,
          controller: _controller,
          label: 'URL gambar',
          hint: 'Tempel tautan HTTPS gambar',
          prefixIcon: Icons.link,
          keyboardType: TextInputType.url,
          validator: (value) {
            final error = ImageUrl.validate(value, required: widget.required);
            if (error != null) return error;
            final url = ImageUrl.normalizeInput(value ?? '');
            if (url.isNotEmpty &&
                url != widget.initialValue &&
                !RegExp(
                  r'^https://res[.]cloudinary[.]com/u4uspioj/image/upload/[^?#]+$',
                ).hasMatch(url)) {
              return 'Gunakan tautan foto Cloudinary PapiKost.';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(context, ImageUrl.normalizeInput(_controller.text));
            }
          },
          child: const Text('Gunakan URL'),
        ),
      ],
    );
  }
}
