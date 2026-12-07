import 'dart:typed_data';
import '../../data/models/picked_photo.dart';
import '../../data/repositories/auth_repository.dart';

class CloudinaryService {
  static const maxBytes = 5 * 1024 * 1024;

  static PickedPhoto photoFromBytes(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const AuthFailure('Pilih foto berukuran 1 byte sampai 5 MB.');
    }
    String? type;
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      type = 'image/jpeg';
    } else if (bytes.length >= 8 &&
        bytes.take(8).join(',') == '137,80,78,71,13,10,26,10') {
      type = 'image/png';
    } else if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
      type = 'image/webp';
    }
    if (type == null) {
      throw const AuthFailure('Gunakan foto JPG, PNG, atau WebP.');
    }
    return PickedPhoto(bytes: bytes, contentType: type);
  }
}
