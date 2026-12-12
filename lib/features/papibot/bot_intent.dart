import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';

import '../../data/repositories/kost_repository.dart';
import 'catalog_search.dart';

enum BotAction {
  greet,
  help,
  thanks,
  booking,
  clarify,
  search,
  cheaper,
  detail,
  split,
  compare,
}

class BotIntent {
  final BotAction action;
  final CatalogSearch criteria;
  final int? card;
  final int? people;
  const BotIntent(this.action, this.criteria, {this.card, this.people});

  static final schema = Schema.object(
    properties: {
      'action': Schema.enumString(
        enumValues: BotAction.values.map((a) => a.name).toList(),
      ),
      'fresh': Schema.boolean(),
      'criteria': Schema.object(
        properties: {
          'type': Schema.enumString(
            enumValues: ['PUTRI', 'PUTRA', 'CAMPUR'],
            nullable: true,
          ),
          'area': Schema.string(nullable: true),
          'budget': Schema.integer(nullable: true),
          'limit': Schema.enumString(enumValues: ['max', 'below', 'exact']),
          'facilities': Schema.array(
            items: Schema.enumString(enumValues: KostRepository.facilities),
          ),
          'sharing': Schema.boolean(),
        },
        optionalProperties: [
          'type',
          'area',
          'budget',
          'limit',
          'facilities',
          'sharing',
        ],
      ),
      'card': Schema.integer(minimum: 1, maximum: 3),
      'people': Schema.integer(minimum: 2, maximum: 20),
    },
    optionalProperties: ['fresh', 'criteria', 'card', 'people'],
  );

  static BotIntent decode(
    String? raw,
    CatalogSearch memory,
    Map<String, String> aliases,
  ) {
    final data = jsonDecode(raw ?? '');
    if (data is! Map ||
        data.keys.any(
          (k) => !{'action', 'criteria', 'fresh', 'card', 'people'}.contains(k),
        )) {
      throw const FormatException();
    }
    final action = BotAction.values
        .where((a) => a.name == data['action'])
        .firstOrNull;
    final card = data['card'];
    final people = data['people'];
    if (action == null ||
        (data.containsKey('fresh') && data['fresh'] is! bool) ||
        (card != null && (card is! int || card < 1 || card > 3)) ||
        (people != null && (people is! int || people < 2 || people > 20))) {
      throw const FormatException();
    }
    final fields = data['criteria'] ?? {};
    if (fields is! Map) throw const FormatException();
    final changes = Map.of(fields);
    if (changes['area'] case final String area) {
      changes['area'] = area.replaceAllMapped(
        RegExp(r'\btoken\d+\b'),
        (m) => aliases[m[0]] ?? (throw const FormatException()),
      );
    }
    final base = data['fresh'] == true ? CatalogSearch.empty : memory;
    return BotIntent(action, base.update(changes), card: card, people: people);
  }

  static BotIntent fallback(String text, CatalogSearch memory) {
    var q = text.toLowerCase().trim().replaceAll(RegExp(r'[!.?]+$'), '');
    BotIntent simple(BotAction a) => BotIntent(a, memory);
    if (RegExp(
      r'^(halo|hai|hi|hallo|selamat pagi|selamat malam)( bot| papibot)?$',
    ).hasMatch(q)) {
      return simple(BotAction.greet);
    }
    if (RegExp(
      r'^(makasih|terima kasih|thanks)( ya| bot| papibot)*$',
    ).hasMatch(q)) {
      return simple(BotAction.thanks);
    }
    if (RegExp(r'(bisa apa|bisa bantu apa|ngapain|bantuan)').hasMatch(q)) {
      return simple(BotAction.help);
    }
    if (RegExp(r'(cara|caranya) .*?(booking|sewa)').hasMatch(q)) {
      return simple(BotAction.booking);
    }
    if (RegExp(r'bandingkan|bandingin').hasMatch(q)) {
      return simple(BotAction.compare);
    }
    if (q.contains('patungan') &&
        RegExp(r'berapa|gimana|berdua|bertiga|berempat|orang').hasMatch(q)) {
      final n = int.tryParse(
        RegExp(r'\b(\d{1,2}) orang').firstMatch(q)?[1] ?? '',
      );
      return BotIntent(
        BotAction.split,
        memory,
        people:
            n ??
            (q.contains('berdua')
                ? 2
                : q.contains('bertiga')
                ? 3
                : q.contains('berempat')
                ? 4
                : null),
      );
    }
    if (q.contains('lebih murah')) return simple(BotAction.cheaper);
    q = q
        .replaceAll(RegExp(r'\b(yg|yang)\b'), 'yang')
        .replaceAll(RegExp(r'\b(ada|dong|aja|aku|mahasiswa|mahasiswi)\b'), ' ')
        .replaceAll(RegExp(r'\bdeket\b'), 'dekat')
        .replaceAll(RegExp(r'\b(?:cewek|putrii)\b'), 'putri')
        .replaceAll(RegExp(r'\b(?:cowok|putraa)\b'), 'putra')
        .replaceAll(RegExp(r'\b(wifii|wify)\b'), 'wifi')
        .replaceAll(', ', ' ');
    if (q.contains('usu') && !RegExp(r'(dekat|di|sekitar)\s+usu').hasMatch(q)) {
      q = q.replaceFirst('usu', 'di usu');
    }
    final parsed = CatalogSearch.parse(q) ?? CatalogSearch.parse('kost $q');
    if (parsed == null ||
        (!parsed.hasCriteria &&
            !RegExp(r'\b(cari|rekomendasi)\b').hasMatch(q))) {
      return simple(BotAction.clarify);
    }
    return BotIntent(
      BotAction.search,
      memory.update({
        ...parsed.criteria,
        if (parsed.facilities.isNotEmpty)
          'facilities': {...memory.facilities, ...parsed.facilities}.toList(),
      }),
    );
  }
}
