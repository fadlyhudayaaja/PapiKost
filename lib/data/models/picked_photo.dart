import 'dart:typed_data';

enum PhotoPurpose {
  kost,
  room,
  facility,
  avatar,
  ticket,
  roomTicket,
  verification,
  identity;

  bool get isPublic =>
      const {kost, room, facility, avatar, ticket, roomTicket}.contains(this);
}

class PickedPhoto {
  PickedPhoto({required this.bytes, required this.contentType});

  final Uint8List bytes;
  final String contentType;

  String get fileName => switch (contentType) {
    'image/png' => 'photo.png',
    'image/webp' => 'photo.webp',
    _ => 'photo.jpg',
  };
}
