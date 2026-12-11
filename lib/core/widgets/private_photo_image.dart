import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/repositories/cloudinary_repository.dart';

/// Private images bypass the public on-disk cache.
class PrivatePhotoImage extends StatefulWidget {
  const PrivatePhotoImage({
    super.key,
    required this.url,
    required this.repository,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });
  final String url;
  final CloudinaryRepository repository;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  State<PrivatePhotoImage> createState() => _PrivatePhotoImageState();
}

class _PrivatePhotoImageState extends State<PrivatePhotoImage> {
  StreamSubscription<dynamic>? _subscription;
  Future<Uint8List?>? _bytes;
  String? _uid;
  Uint8List? _displayedBytes;

  void _evict() {
    final bytes = _displayedBytes;
    _displayedBytes = null;
    if (bytes != null) MemoryImage(bytes).evict();
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _uid = widget.repository.currentUid;
    _bytes = _load();
    _subscription = widget.repository.authChanges.listen((user) {
      if (!mounted || user?.uid == _uid) return;
      _evict();
      setState(() {
        _uid = user?.uid;
        _bytes = _load();
      });
    });
  }

  Future<Uint8List?> _load() async {
    try {
      return await widget.repository.readPrivatePhoto(widget.url);
    } catch (_) {
      // A logout can invalidate the request before FutureBuilder is rebuilt.
      // Represent failed access as an empty result instead of an unhandled error.
      return null;
    }
  }

  @override
  void didUpdateWidget(covariant PrivatePhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.repository != widget.repository) {
      _subscription?.cancel();
      _evict();
      _listen();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: widget.height,
    child: FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Center(
            child: IconButton(
              tooltip:
                  'Foto privat belum dapat dibuka. Ketuk untuk mencoba lagi.',
              icon: const Icon(Icons.broken_image_outlined),
              onPressed: () => setState(() {
                _bytes = _load();
              }),
            ),
          );
        }
        _displayedBytes = snapshot.data!;
        return Image.memory(
          snapshot.data!,
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          gaplessPlayback: false,
          errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
        );
      },
    ),
  );
}
