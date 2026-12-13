import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:papikost_mobile/core/widgets/photo_upload_field.dart';
import 'package:papikost_mobile/data/models/picked_photo.dart';
import 'package:papikost_mobile/data/repositories/auth_repository.dart';
import 'package:papikost_mobile/data/repositories/cloudinary_repository.dart';

import '../../support/helpers/test_fonts.dart';
import '../../support/images/image_fixtures.dart';
import '../../support/helpers/photo_upload_helpers.dart';

class _Photos extends CloudinaryRepository {
  PickedPhoto? selected = CloudinaryRepository.photoFromBytes(testImageBytes());
  Future<String> Function()? performUpload;
  final purposes = <PhotoPurpose>[];
  final sources = <ImageSource>[];

  @override
  Future<PickedPhoto?> pickPhoto(ImageSource source) async {
    sources.add(source);
    return selected;
  }

  @override
  Future<String> uploadPhoto(
    PickedPhoto photo,
    PhotoPurpose purpose, {
    String? bookingId,
    CancelToken? cancelToken,
    ProgressCallback? onProgress,
  }) async {
    purposes.add(purpose);
    return performUpload == null
        ? 'https://res.cloudinary.com/demo/image/upload/v1/room.png'
        : performUpload!();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Photos photos;
  late TextEditingController url;
  late GlobalKey<FormState> form;
  late bool saved;
  late bool busy;

  setUp(() {
    configureTestFonts();
    configureTestImages();
    photos = _Photos();
    url = TextEditingController();
    form = GlobalKey<FormState>();
    saved = false;
    busy = false;
  });

  Future<void> open(
    WidgetTester tester, {
    bool required = false,
    PhotoPurpose purpose = PhotoPurpose.kost,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  children: [
                    PhotoUploadField(
                      controller: url,
                      label: 'Foto Kamar',
                      purpose: purpose,
                      urlKey: const Key('photo-url'),
                      repository: photos,
                      required: required,
                      onBusyChanged: (value) => setState(() {
                        busy = value;
                      }),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () {
                              saved = form.currentState!.validate();
                            },
                      child: const Text('Simpan'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      url.dispose();
    });
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Simpan'));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'ticket photo shows privacy, preview, replace and remove actions',
    (tester) async {
      await open(tester, purpose: PhotoPurpose.roomTicket);
      expect(find.textContaining('URL foto bersifat publik'), findsOneWidget);
      await tester.tap(find.text('Tambah foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      await tester.tap(find.text('Ganti foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamera'));
      await tester.pumpAndSettle();
      expect(photos.sources, [ImageSource.gallery, ImageSource.camera]);
      await tester.tap(find.text('Hapus foto'));
      await tester.pumpAndSettle();
      expect(url.text, isEmpty);
      expect(find.text('Tambah foto'), findsOneWidget);
    },
  );

  testWidgets(
    'photo sources appear only after pressing upload and do not select automatically',
    (tester) async {
      await open(tester);
      expect(find.text('Pilih sumber foto'), findsNothing);
      expect(find.text('Pilih dari Galeri'), findsNothing);
      expect(find.text('Kamera'), findsNothing);
      expect(find.text('Gunakan URL'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(photos.sources, isEmpty);

      final upload = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Upload gambar'),
      );
      upload.onPressed!();
      upload.onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('Pilih sumber foto'), findsOneWidget);
      expect(find.text('Pilih dari Galeri'), findsOneWidget);
      expect(find.text('Kamera'), findsOneWidget);
      expect(find.text('Gunakan URL'), findsOneWidget);
      expect(photos.sources, isEmpty);
      expect(photos.purposes, isEmpty);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Pilih sumber foto'), findsNothing);
      expect(photos.sources, isEmpty);
      expect(url.text, isEmpty);
    },
  );

  testWidgets(
    'optional photo permits an empty value and URL remains available',
    (tester) async {
      await open(tester);
      await save(tester);
      expect(saved, isTrue);
      expect(photos.purposes, isEmpty);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Pilih dari Galeri'), findsNothing);
      expect(find.text('Kamera'), findsNothing);
      await enterPhotoUrl(
        tester,
        const Key('photo-url'),
        'https://res.cloudinary.com/u4uspioj/image/upload/photo.png',
      );
      expect(
        url.text,
        'https://res.cloudinary.com/u4uspioj/image/upload/photo.png',
      );
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets('gallery selection uploads and uses the resulting reference', (
    tester,
  ) async {
    await open(tester);
    await choosePhotoSource(
      tester,
      const Key('photo-url'),
      'Pilih dari Galeri',
    );
    await tester.pumpAndSettle();
    expect(photos.sources, [ImageSource.gallery]);
    expect(photos.purposes, [PhotoPurpose.kost]);
    expect(url.text, contains('res.cloudinary.com'));
    expect(find.text('Foto berhasil diunggah.'), findsOneWidget);
    await save(tester);
    expect(saved, isTrue);
  });

  testWidgets(
    'failed upload retains the photo, blocks saving, and retries successfully',
    (tester) async {
      photos.performUpload = () async =>
          throw const AuthFailure('Koneksi terputus.');
      await open(tester);
      await choosePhotoSource(
        tester,
        const Key('photo-url'),
        'Pilih dari Galeri',
      );
      await tester.pumpAndSettle();
      expect(find.text('Koneksi terputus.'), findsOneWidget);
      await save(tester);
      expect(saved, isFalse);
      photos.performUpload = () async =>
          'https://res.cloudinary.com/demo/image/upload/v1/retried.png';
      await tester.ensureVisible(find.text('Coba Unggah Lagi'));
      await tester.tap(find.text('Coba Unggah Lagi'));
      await tester.pumpAndSettle();
      await save(tester);
      expect(saved, isTrue);
      expect(url.text, endsWith('retried.png'));
    },
  );

  testWidgets('a late upload cannot overwrite a manually entered URL', (
    tester,
  ) async {
    final completion = Completer<String>();
    photos.performUpload = () => completion.future;
    await open(tester);
    await choosePhotoSource(
      tester,
      const Key('photo-url'),
      'Pilih dari Galeri',
    );
    await tester.pump();
    expect(busy, isTrue);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await choosePhotoSource(tester, const Key('photo-url'), 'Gunakan URL');
    final field = find.byType(TextFormField);
    await tester.ensureVisible(field);
    await tester.enterText(
      field,
      'https://res.cloudinary.com/u4uspioj/image/upload/manual.png',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Gunakan URL'));
    await tester.pump();
    completion.complete(
      'https://res.cloudinary.com/demo/image/upload/v1/late.png',
    );
    await tester.pumpAndSettle();
    expect(
      url.text,
      'https://res.cloudinary.com/u4uspioj/image/upload/manual.png',
    );
    expect(busy, isFalse);
    await save(tester);
    expect(saved, isTrue);
  });

  testWidgets('cancelling the camera keeps an existing URL without uploading', (
    tester,
  ) async {
    photos.selected = null;
    url.text = 'https://example.com/existing.png';
    await open(tester);
    await choosePhotoSource(tester, const Key('photo-url'), 'Kamera');
    await tester.pumpAndSettle();
    expect(url.text, 'https://example.com/existing.png');
    expect(photos.sources, [ImageSource.camera]);
    expect(photos.purposes, isEmpty);
    expect(busy, isFalse);
  });

  testWidgets('required catalog photo accepts an existing Cloudinary asset', (
    tester,
  ) async {
    await open(tester, required: true);
    await save(tester);
    expect(saved, isFalse);
    expect(find.text('Pilih foto atau isi URL gambar.'), findsOneWidget);
    await enterPhotoUrl(
      tester,
      const Key('photo-url'),
      'https://res.cloudinary.com/u4uspioj/image/upload/catalog.png',
    );
    await save(tester);
    expect(saved, isTrue);
    expect(photos.purposes, isEmpty);
  });

  testWidgets('dismissing source and URL dialogs retains the existing photo', (
    tester,
  ) async {
    url.text = 'https://example.com/existing.png';
    await open(tester);
    await tester.tap(find.text('Upload gambar'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(photos.sources, isEmpty);
    await choosePhotoSource(tester, const Key('photo-url'), 'Gunakan URL');
    await tester.enterText(
      find.byType(TextFormField),
      'https://example.com/unsaved.png',
    );
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(url.text, 'https://example.com/existing.png');
  });

  testWidgets('removing an uploaded required photo blocks saving', (
    tester,
  ) async {
    await open(tester, required: true);
    await choosePhotoSource(
      tester,
      const Key('photo-url'),
      'Pilih dari Galeri',
    );
    await tester.pumpAndSettle();
    await choosePhotoSource(tester, const Key('photo-url'), 'Hapus gambar');
    await tester.pumpAndSettle();
    expect(url.text, isEmpty);
    await save(tester);
    expect(saved, isFalse);
  });
}
