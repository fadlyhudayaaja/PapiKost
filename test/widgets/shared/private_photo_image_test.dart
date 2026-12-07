import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papikost_mobile/core/config/cloudinary_config.dart';
import 'package:papikost_mobile/core/widgets/private_photo_image.dart';
import 'package:papikost_mobile/core/widgets/url_image.dart';
import 'package:papikost_mobile/data/repositories/auth_repository.dart';
import 'package:papikost_mobile/data/repositories/cloudinary_repository.dart';

import '../../support/images/image_fixtures.dart';

class _User extends Mock implements User {}

class _Photos extends CloudinaryRepository {
  _Photos() : super(config: const CloudinaryConfig(uploadPreset: ''));
  final changes = StreamController<User?>.broadcast();
  User? viewer;
  @override
  String? get currentUid => viewer?.uid;
  @override
  Stream<User?> get authChanges => changes.stream;
  @override
  Future<Uint8List> readPrivatePhoto(String url) async {
    if (viewer == null) throw const AuthFailure('Silakan login kembali.');
    return testImageBytes();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'private images use the protected reader and disappear after logout',
    (tester) async {
      final repository = _Photos();
      final user = _User();
      when(() => user.uid).thenReturn('owner-a');
      repository.viewer = user;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UrlImage(
              imageUrl:
                  'https://photos.example.com/v1/media/verification/owner-a/photo.png',
              photoRepository: repository,
              height: 150,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PrivatePhotoImage), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      repository.viewer = null;
      repository.changes.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await repository.changes.close();
      expect(tester.takeException(), isNull);
    },
  );
}
