import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papikost_mobile/core/config/cloudinary_config.dart';
import 'package:papikost_mobile/data/models/kost_model.dart';
import 'package:papikost_mobile/features/papibot/presentation/providers/papibot_provider.dart';

import '../support/fixtures/kost_fixtures.dart';

void main() {
  late MockKostRepository catalog;
  late PapibotProvider bot;
  setUp(() {
    catalog = MockKostRepository();
    bot = PapibotProvider(const CloudinaryConfig(uploadPreset: ''), catalog);
  });

  test(
    'USU quick search uses cached listings and applies a strict upper price',
    () async {
      KostModel room(
        String id,
        int price, {
        String type = 'PUTRI',
        String address = 'Dekat Universitas Sumatera Utara',
      }) => KostModel.fromJson({
        ...testKost.toJson(),
        'id': id,
        'type': type,
        'address': address,
        'pricePerMonth': price,
      });
      when(catalog.readBotCatalog).thenAnswer(
        (_) async => (
          cached: true,
          rooms: [
            room('match', 900000),
            room('boundary', 1000000),
            room('wrong-type', 800000, type: 'PUTRA'),
            room('elsewhere', 700000, address: 'Jl. Merdeka'),
          ],
        ),
      );
      await bot.sendMessage('Kost putri dekat USU < 1 juta');
      expect(bot.messages.last.kostSuggestions!.single.id, 'match');
      expect(bot.messages.last.text, contains('tersimpan'));
    },
  );

  test('offline first search explains how to fill an empty cache', () async {
    when(
      catalog.readBotCatalog,
    ).thenAnswer((_) async => (cached: true, rooms: <KostModel>[]));
    await bot.sendMessage('Kost dengan AC dan WiFi');
    expect(bot.messages.last.text, contains('Buka katalog'));
  });

  test('greeting and booking help work without a running backend', () async {
    await bot.sendMessage('Halo PapiBot!');
    expect(bot.messages.last.text, contains('Halo!'));
    await bot.sendMessage('Bagaimana cara sewa solo?');
    expect(bot.messages.last.text, contains('Ajukan sewa'));
    await bot.sendMessage('Cara sewa patungan?');
    expect(bot.messages.last.text, contains('undang teman'));
  });
  for (final fail in [false, true]) {
    test(
      'Gemini precedes keyword search and fallback handles failure: $fail',
      () async {
        when(
          catalog.readBotCatalog,
        ).thenAnswer((_) async => (cached: false, rooms: [testKost]));
        var calls = 0;
        final bot = PapibotProvider(
          const CloudinaryConfig(),
          catalog,
          generate: (prompt) async {
            calls++;
            if (fail) throw Exception('quota');
            return '{"action":"search","criteria":{"type":"PUTRI"}}';
          },
        )..bindUser('renter');
        await bot.sendMessage('kost campur');
        expect(calls, 1);
        expect(bot.messages.last.kostSuggestions, fail ? [testKost] : isNull);
      },
    );
  }

  test(
    'private follow-up preserves search intent and uses Firestore alternatives',
    () async {
      when(
        catalog.readBotCatalog,
      ).thenAnswer((_) async => (cached: false, rooms: [testKost]));
      var calls = 0;
      final bot = PapibotProvider(
        const CloudinaryConfig(),
        catalog,
        generate: (prompt) async {
          calls++;
          expect(prompt, isNot(contains('1234567890123456')));
          expect(prompt, isNot(contains('rahma')));
          expect(prompt, contains('kos campur'));
          if (calls == 1) return '{"action":"clarify"}';
          expect(prompt, contains('900rb'));
          return '{"action":"search","criteria":{"type":"CAMPUR","budget":900000}}';
        },
      )..bindUser('renter');
      await bot.sendMessage('Rahma 1234567890123456 kos campur');
      expect(calls, 0);
      await bot.sendMessage('Rahma kos campur');
      expect(bot.messages.last.kostSuggestions, isNull);
      verifyNever(catalog.readBotCatalog);
      await bot.sendMessage('yg maks 900rb dong');
      expect(bot.messages.last.kostSuggestions, [testKost]);
      expect(bot.messages.last.text, contains('harga dilonggarkan'));
    },
  );
  test('detail about first card uses refreshed catalog data', () async {
    when(
      catalog.readBotCatalog,
    ).thenAnswer((_) async => (cached: false, rooms: [testKost]));
    var calls = 0;
    final bot = PapibotProvider(
      const CloudinaryConfig(),
      catalog,
      generate: (_) async => ++calls == 1
          ? '{"action":"search","criteria":{"type":"CAMPUR"}}'
          : '{"action":"detail","card":1}',
    )..bindUser('renter');
    await bot.sendMessage('Cari kos dong');
    await bot.sendMessage('Yang pertama fasilitasnya apa?');
    expect(bot.messages.last.text, contains('WiFi'));
    verify(catalog.readBotCatalog).called(2);
  });
  for (final offline in [false, true]) {
    test('ten-turn renter conversation, fallback=$offline', () async {
      KostModel room(String id, int price) => KostModel.fromJson({
        ...testKost.toJson(),
        'id': id,
        'name': id,
        'type': 'PUTRA',
        'pricePerMonth': price,
        'address': 'Dekat USU',
        'isSplitBillAvailable': true,
      });
      when(catalog.readBotCatalog).thenAnswer(
        (_) async => (
          cached: false,
          rooms: [
            room('Melati', 600000),
            room('Mawar', 700000),
            room('Lebih Mahal', 800000),
            testKost,
          ],
        ),
      );
      final actions = [
        '{"action":"greet"}',
        '{"action":"help"}',
        '{"action":"search","criteria":{"area":"usu","budget":700000}}',
        '{"action":"search","criteria":{"type":"PUTRA"}}',
        '{"action":"search","criteria":{"facilities":["WiFi"]}}',
        '{"action":"cheaper"}',
        '{"action":"split","people":2}',
        '{"action":"compare"}',
        '{"action":"clarify"}',
        '{"action":"thanks"}',
      ];
      var calls = 0;
      final bot = PapibotProvider(
        const CloudinaryConfig(),
        catalog,
        generate: (prompt) async {
          final result = actions[calls++];
          if (offline) throw Exception('quota');
          if (calls == 6) {
            expect(prompt, contains('"budget":700000'));
            expect(prompt, contains('"type":"PUTRA"'));
            expect(prompt, contains('"area":"usu"'));
            expect(prompt, contains('"wifi"'));
          }
          return result;
        },
      )..bindUser('renter');
      final conversation = [
        'Halo bot.',
        'Kamu bisa apa?',
        'Aku mahasiswa USU, budget 700rb.',
        'Kost putra.',
        'Yang ada WiFi.',
        'Ada yang lebih murah?',
        'Kalau patungan berdua gimana?',
        'Bandingkan kost tadi.',
        'Bot te.',
        'Makasih.',
      ];
      for (var i = 0; i < conversation.length; i++) {
        await bot.sendMessage(conversation[i]);
        final answer = bot.messages.last;
        if (i >= 2 && i <= 4) {
          expect(answer.kostSuggestions?.map((r) => r.id), [
            'Melati',
            'Mawar',
          ], reason: conversation[i]);
        } else {
          expect(answer.kostSuggestions, isNull, reason: conversation[i]);
        }
        expect(
          answer.text,
          contains(
            [
              'Halo',
              'bandingkan',
              'pilihan',
              'pilihan',
              'pilihan',
              'lebih murah',
              '300000',
              'Mawar',
              'Mau',
              'Sama-sama',
            ][i],
          ),
          reason: conversation[i],
        );
      }
      expect(calls, 10);
    });
  }
}
