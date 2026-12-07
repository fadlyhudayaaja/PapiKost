import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:papikost_mobile/core/services/identity_document_cipher.dart';

void main() {
  test(
    'private reference decrypts the selected bytes and is bound to one asset',
    () async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jWWQAAAAASUVORK5CYII=',
      );
      const id = '81233a74-f308-4456-bba0-e1ea341ec1ed';
      final sealed = await IdentityDocumentCipher.seal(
        bytes,
        'papikost/sealedidentity/user/$id',
      );
      final ref = IdentityDocumentRef('user', id, '123', sealed.key);
      expect(sealed.png, isNot(orderedEquals(bytes)));
      expect(ref.deliveryUrl, isNot(contains(ref.key)));
      expect(
        await IdentityDocumentCipher.open(
          sealed.png,
          IdentityDocumentRef.parse(ref.value)!,
        ),
        orderedEquals(bytes),
      );
      for (final invalid in [
        IdentityDocumentRef('other', id, '123', ref.key),
        IdentityDocumentRef('user', id, '123', base64UrlEncode(Uint8List(32))),
      ]) {
        await expectLater(
          IdentityDocumentCipher.open(sealed.png, invalid),
          throwsA(anything),
        );
      }
    },
  );
}
