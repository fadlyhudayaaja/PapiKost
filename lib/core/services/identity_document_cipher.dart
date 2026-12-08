import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:image/image.dart' as img;

import 'cloudinary_service.dart';

/// A private Firestore value. Only deliveryUrl may be sent to Cloudinary.
class IdentityDocumentRef {
  IdentityDocumentRef(this.uid, this.id, this.version, this.key);
  final String uid, id, version, key;
  String get deliveryUrl =>
      'https://res.cloudinary.com/u4uspioj/image/upload/v$version/papikost/sealedidentity/$uid/$id.png';
  String get value => 'pkid1:$uid:$id:$version:$key';

  static final _pattern = RegExp(
    r'^pkid1:([\w-]{1,128}):([a-f0-9-]{36}):([0-9]{1,20}):([A-Za-z0-9_-]{43}=)$',
  );
  static IdentityDocumentRef? parse(String value) {
    final match = _pattern.firstMatch(value);
    return match == null
        ? null
        : IdentityDocumentRef(match[1]!, match[2]!, match[3]!, match[4]!);
  }
}

/// Lossless RGB pixels carry only authenticated ciphertext through the existing
/// image-only preset. The four-byte length excludes zero padding on the last row.
class IdentityDocumentCipher {
  static final _aes = AesGcm.with256bits();
  static const _width = 256;
  static const _stride = _width * 3;
  static const _overhead = 12 + 16;
  static const maxContainerBytes = 6 * 1024 * 1024;

  static Future<({Uint8List png, String key})> seal(
    Uint8List bytes,
    String path,
  ) async {
    CloudinaryService.photoFromBytes(bytes);
    final key = await _aes.newSecretKey();
    final box = await _aes.encrypt(
      bytes,
      secretKey: key,
      aad: utf8.encode(path),
    );
    final payload = box.concatenation();
    final height = (4 + payload.length + _stride - 1) ~/ _stride;
    final pixels = Uint8List(height * _stride);
    ByteData.sublistView(pixels).setUint32(0, payload.length);
    pixels.setRange(4, 4 + payload.length, payload);
    final image = img.Image.fromBytes(
      width: _width,
      height: height,
      bytes: pixels.buffer,
      numChannels: 3,
    );
    return (
      png: img.encodePng(image, level: 0),
      key: base64UrlEncode(await key.extractBytes()),
    );
  }

  static Future<Uint8List> open(Uint8List png, IdentityDocumentRef ref) async {
    if (png.length < 33 || png.length > maxContainerBytes) {
      throw const FormatException('Ukuran berkas tidak valid.');
    }
    final header = ByteData.sublistView(png);
    final height = header.getUint32(20);
    if (header.getUint32(16) != _width ||
        height < 1 ||
        height >
            (CloudinaryService.maxBytes + _overhead + 4 + _stride - 1) ~/
                _stride ||
        png[24] != 8 ||
        png[25] != 2) {
      throw const FormatException('Format berkas terenkripsi tidak valid.');
    }
    final image = img.decodePng(png, frame: 0);
    if (image == null) throw const FormatException('PNG tidak valid.');
    final pixels = image.getBytes(order: img.ChannelOrder.rgb);
    final size = ByteData.sublistView(pixels).getUint32(0);
    if (size <= _overhead ||
        size > CloudinaryService.maxBytes + _overhead ||
        size > pixels.length - 4) {
      throw const FormatException('Panjang berkas tidak valid.');
    }
    final box = SecretBox.fromConcatenation(
      Uint8List.sublistView(pixels, 4, 4 + size),
      nonceLength: 12,
      macLength: 16,
    );
    final bytes = await _aes.decrypt(
      box,
      secretKey: SecretKey(base64Url.decode(ref.key)),
      aad: utf8.encode('papikost/sealedidentity/${ref.uid}/${ref.id}'),
    );
    return CloudinaryService.photoFromBytes(Uint8List.fromList(bytes)).bytes;
  }
}
