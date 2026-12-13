import 'package:flutter_test/flutter_test.dart';
import 'package:papikost_mobile/core/config/cloudinary_config.dart';

void main() {
  const config = CloudinaryConfig.environment;
  test('unsigned upload targets existing cloud', () {
    expect(config.uploadPreset, isNotEmpty);
    expect(
      config.uploadUri.toString(),
      'https://api.cloudinary.com/v1_1/u4uspioj/image/upload',
    );
    expect(
      config.isPrivatePhoto(
        'https://historical.example/v1/media/identity/u/photo.png',
      ),
      isTrue,
    );
  });
}
