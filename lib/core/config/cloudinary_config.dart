import '../services/identity_document_cipher.dart';

class CloudinaryConfig {
  const CloudinaryConfig({
    this.uploadPreset = const String.fromEnvironment(
      'CLOUDINARY_UPLOAD_PRESET',
      defaultValue: 'papikost_identity',
    ),
  });
  static const environment = CloudinaryConfig();
  static const cloud = 'u4uspioj';
  final String uploadPreset;
  Uri get uploadUri =>
      Uri.https('api.cloudinary.com', '/v1_1/$cloud/image/upload');
  String get demoUploadPreset => const String.fromEnvironment(
    'CLOUDINARY_DEMO_PRESET',
    defaultValue: 'papikost_identity',
  );
  static bool isDemoDocument(String url) => RegExp(
    r'^https://res[.]cloudinary[.]com/u4uspioj/image/upload/v[0-9]+/papikost/demo(identity|verification)/[\w-]+/[a-f0-9-]{36}[.]png$',
  ).hasMatch(url);
  static bool isReviewDocument(String value) =>
      IdentityDocumentRef.parse(value) != null || isDemoDocument(value);
  static bool isPublicTicket(String url) => RegExp(
    r'^https://res[.]cloudinary[.]com/u4uspioj/image/upload/v[0-9]+/papikost/(ticket|roomTicket)/[\w-]+/[a-f0-9-]{36}[.](png|jpe?g|webp)$',
  ).hasMatch(url);
  bool isPrivatePhoto(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.path.contains('/v1/media/') ||
            uri.path.contains('/image/authenticated/'));
  }
}
