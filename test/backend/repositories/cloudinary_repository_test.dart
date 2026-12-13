import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papikost_mobile/core/config/cloudinary_config.dart';
import 'package:papikost_mobile/data/models/picked_photo.dart';
import 'package:papikost_mobile/data/repositories/auth_repository.dart';
import 'package:papikost_mobile/data/repositories/cloudinary_repository.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Picker extends Mock implements ImagePicker {}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Future<ResponseBody> Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    if (stream != null) await stream.drain<void>();
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg==',
);
const publicUrl = 'https://res.cloudinary.com/demo/image/upload/v1/photo.png';
const privateUrl =
    'https://photos.example.com/v1/media/verification/owner-a/id.png';
ResponseBody jsonBody(Map<String, dynamic> value, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(value),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

void main() {
  for (final purpose in PhotoPurpose.values) {
    test('upload policy for ${purpose.name}', () async {
      final auth = _Auth(), user = _User();
      when(() => auth.currentUser).thenReturn(purpose.isPublic ? user : null);
      when(() => user.uid).thenReturn('user');
      var calls = 0;
      final dio = Dio()
        ..httpClientAdapter = _Adapter((options) async {
          calls++;
          expect(options.uri, const CloudinaryConfig().uploadUri);
          expect(options.headers.containsKey('Authorization'), false);
          expect(
            options.headers.keys.map((h) => h.toLowerCase()),
            isNot(contains('user-agent')),
          );
          expect(
            Map.fromEntries((options.data as FormData).fields)['upload_preset'],
            'demo',
          );
          return jsonBody({'secure_url': 'https://other.example/file.jpg'});
        });
      final repo = CloudinaryRepository(
        config: const CloudinaryConfig(uploadPreset: 'demo'),
        auth: auth,
        dio: dio,
      );
      await expectLater(
        repo.uploadPhoto(
          CloudinaryRepository.photoFromBytes(png),
          purpose,
          bookingId: 'room',
        ),
        throwsA(isA<AuthFailure>()),
      );
      expect(calls, purpose.isPublic ? 1 : 0);
    });
  }
  test('Cloudinary upload preserves the provider status and message', () async {
    final auth = _Auth(), user = _User();
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.uid).thenReturn('renter');
    final dio = Dio()
      ..httpClientAdapter = _Adapter((options) async {
        expect(
          options.contentType,
          startsWith('multipart/form-data; boundary='),
        );
        final form = options.data as FormData;
        expect(form.files.single.key, 'file');
        expect(
          form.fields.map((e) => e.key),
          unorderedEquals(['upload_preset', 'public_id']),
        );
        return jsonBody({
          'error': {'message': 'Upload preset not found'},
        }, 400);
      });
    final repo = CloudinaryRepository(
      auth: auth,
      dio: dio,
      config: const CloudinaryConfig(uploadPreset: 'example'),
    );
    await expectLater(
      repo.uploadPhoto(
        CloudinaryRepository.photoFromBytes(png),
        PhotoPurpose.avatar,
      ),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.message,
          'message',
          contains('HTTP 400): Upload preset not found'),
        ),
      ),
    );
  });

  test('gallery selection resizes images and preserves cancellation', () async {
    final picker = _Picker();
    when(
      () => picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        requestFullMetadata: false,
      ),
    ).thenAnswer((_) async => XFile.fromData(png));
    final repository = CloudinaryRepository(picker: picker);
    expect((await repository.pickPhoto(ImageSource.gallery))!.bytes, png);
    when(
      () => picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        requestFullMetadata: false,
      ),
    ).thenAnswer((_) async => null);
    expect(await repository.pickPhoto(ImageSource.camera), isNull);
  });

  test('camera permission failures provide a useful message', () async {
    final picker = _Picker();
    when(
      () => picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        requestFullMetadata: false,
      ),
    ).thenThrow(PlatformException(code: 'camera_access_denied'));
    await expectLater(
      CloudinaryRepository(picker: picker).pickPhoto(ImageSource.camera),
      throwsA(isA<AuthFailure>()),
    );
  });

  test(
    'a response received after logout cannot reveal private image bytes',
    () async {
      final auth = _Auth();
      final user = _User();
      when(() => auth.currentUser).thenReturn(user);
      when(() => user.uid).thenReturn('owner-a');
      when(() => user.getIdToken()).thenAnswer((_) async => 'token');
      final dio = Dio()
        ..httpClientAdapter = _Adapter((_) async {
          when(() => auth.currentUser).thenReturn(null);
          return ResponseBody.fromBytes(png, 200);
        });
      final repository = CloudinaryRepository(
        auth: auth,
        dio: dio,
        config: const CloudinaryConfig(uploadPreset: 'demo'),
      );
      await expectLater(
        repository.readPrivatePhoto(privateUrl),
        throwsA(isA<AuthFailure>()),
      );
    },
  );
}
