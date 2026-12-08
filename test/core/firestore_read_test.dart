import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papikost_mobile/core/services/firestore_read.dart';

void main() {
  test('uses the cache after a network failure', () async {
    final sources = <Source>[];
    final value = await readWithOfflineCache((options) async {
      sources.add(options.source);
      if (options.source == Source.server) {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      }
      return 'cached';
    });
    expect(value, 'cached');
    expect(sources, [Source.server, Source.cache]);
  });

  test('a server permission error never triggers a cache read', () async {
    final sources = <Source>[];
    final error = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
    await expectLater(readWithOfflineCache((options) async {
      sources.add(options.source);
      throw error;
    }), throwsA(same(error)));
    expect(sources, [Source.server]);
  });
}
