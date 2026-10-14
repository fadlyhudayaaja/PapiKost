import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/repositories/cloudinary_repository.dart';
import 'private_photo_image.dart';
import 'url_image.dart';

/// Documents and room photos use the same URL resolver, including Drive links.
class VerificationDocumentImage extends StatelessWidget {
  const VerificationDocumentImage({
    super.key,
    required this.reference,
    this.height,
    this.fit = BoxFit.contain,
    this.private = false,
  });
  final String reference;
  final double? height;
  final BoxFit fit;
  final bool private;

  @override
  Widget build(BuildContext context) {
    if (private) {
      final photos =
          context.read<CloudinaryRepository?>() ??
          CloudinaryRepository.instance;
      if (!photos.isPrivatePhoto(reference)) {
        return const Text('Dokumen ini belum memiliki referensi privat.');
      }
      return PrivatePhotoImage(
        url: reference,
        repository: photos,
        width: double.infinity,
        height: height,
        fit: fit,
      );
    }
    return UrlImage(
      imageUrl: reference,
      height: height,
      width: double.infinity,
      fit: fit,
    );
  }
}
