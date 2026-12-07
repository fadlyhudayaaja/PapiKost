import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papikost_mobile/core/widgets/photo_upload_field.dart';

Future<void> choosePhotoSource(
  WidgetTester tester,
  Key urlKey,
  String source,
) async {
  final photo = find.byWidgetPredicate(
    (widget) => widget is PhotoUploadField && widget.urlKey == urlKey,
  );
  final button = find.descendant(
    of: photo,
    matching: find.widgetWithText(OutlinedButton, 'Upload gambar'),
  );
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.widgetWithText(ListTile, source));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> enterPhotoUrl(
  WidgetTester tester,
  Key urlKey,
  String value,
) async {
  await choosePhotoSource(tester, urlKey, 'Gunakan URL');
  final field = find.descendant(
    of: find.byKey(urlKey),
    matching: find.byType(TextFormField),
  );
  await tester.enterText(field, value);
  await tester.tap(find.widgetWithText(FilledButton, 'Gunakan URL'));
  await tester.pumpAndSettle();
}
