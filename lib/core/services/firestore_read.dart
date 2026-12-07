import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Use the device cache only when the server cannot be reached.
Future<T> readWithOfflineCache<T>(Future<T> Function(GetOptions) read) async {
  try {
    return await read(
      const GetOptions(source: Source.server),
    ).timeout(const Duration(seconds: 5));
  } on FirebaseException catch (error) {
    if (!{'unavailable', 'deadline-exceeded'}.contains(error.code)) rethrow;
  } on TimeoutException {
    // A connection can stall before Firestore reports it as unavailable.
  }
  return read(const GetOptions(source: Source.cache));
}
