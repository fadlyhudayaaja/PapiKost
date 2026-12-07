import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papikost_mobile/core/config/cloudinary_config.dart';
import 'package:papikost_mobile/data/models/kost_model.dart';
import 'package:papikost_mobile/features/papibot/presentation/providers/papibot_provider.dart';

import '../support/fixtures/kost_fixtures.dart';

void main() {
  final catalog = MockKostRepository();
  late PapibotProvider bot;
  setUp(() {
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
    test('AI catalog context and quota fallback: $fail', () async {
      when(
        catalog.readBotCatalog,
      ).thenAnswer((_) async => (cached: false, rooms: [testKost]));
      var calls = 0;
      final bot = PapibotProvider(
        const CloudinaryConfig(),
        catalog,
        generate: (prompt) async {
          calls++;
          expect(prompt, contains(testKost.pricePerMonth.toString()));
          expect(prompt, isNot(contains('1234567890123456')));
          expect(prompt, isNot(contains(testKost.ownerId)));
          if (fail) throw Exception('quota');
          return 'Rekomendasi untuk penyewa';
        },
      )..bindUser('renter');
      await bot.sendMessage(
        'Bantu rekomendasikan pilihan untuk saya 1234567890123456',
      );
      expect(calls, 1);
      expect(bot.messages.last.kostSuggestions, [testKost]);
      expect(
        bot.messages.last.text,
        contains(fail ? 'katalog' : 'Rekomendasi'),
      );
    });
  }
}
