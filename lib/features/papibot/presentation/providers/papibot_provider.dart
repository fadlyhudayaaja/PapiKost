import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_ai/firebase_ai.dart';

import '../../catalog_search.dart';
import '../../bot_intent.dart';

import '../../../../core/config/cloudinary_config.dart';
import '../../../../core/config/local_firebase.dart';
import '../../../../data/repositories/kost_repository.dart';
import '../../../../data/models/kost_model.dart';

enum MessageSender { user, bot }

class ChatMessage {
  final String id;
  final String text;
  final MessageSender sender;
  final DateTime timestamp;
  final List<KostModel>? kostSuggestions;

  const ChatMessage({
    required this.id,
    required this.text,
    required this.sender,
    required this.timestamp,
    this.kostSuggestions,
  });
}

class PapibotProvider extends ChangeNotifier {
  final List<ChatMessage> _messages = [];
  bool _isBotTyping = false;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isBotTyping => _isBotTyping;

  final CloudinaryConfig config;
  final KostRepository catalog;
  String? _uid;
  int _generation = 0;
  CatalogSearch _criteria = CatalogSearch.empty;
  List<KostModel> _selection = [];
  BotAction? _lastAction;
  static const modelName = String.fromEnvironment(
    'PAPIBOT_MODEL',
    defaultValue: 'gemini-3.1-flash-lite',
  );

  void bindUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    clearMessages();
  }

  final Future<String?> Function(String) _generate;
  static Future<String?> _gemini(String prompt) async {
    final model = FirebaseAI.googleAI().generativeModel(
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: BotIntent.schema,
        temperature: 0,
      ),
      model: modelName,
    );
    return (await model.generateContent([Content.text(prompt)])).text;
  }

  PapibotProvider(
    this.config,
    this.catalog, {
    Future<String?> Function(String)? generate,
  }) : _generate = generate ?? _gemini {
    _messages.add(
      ChatMessage(
        id: 'welcome',
        text:
            'Halo! Saya PapiBot 🤖\n\n'
            'Asisten AI PapiKost yang siap membantu Anda mencari kost di Medan.\n\n'
            'Coba tanyakan:\n'
            '• "Cari kost putri dekat USU harga di bawah 1.2 juta"\n'
            '• "Kost yang bisa patungan"\n'
            '• "Kost campur dengan WiFi dan AC"',
        sender: MessageSender.bot,
        timestamp: DateTime.now(),
      ),
    );
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty || _isBotTyping) return;
    final generation = _generation;

    _messages.add(
      ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        text: text,
        sender: MessageSender.user,
        timestamp: DateTime.now(),
      ),
    );
    _isBotTyping = true;
    notifyListeners();

    try {
      final (response, suggestions) = await _chat(text);
      if (generation != _generation) return;

      _isBotTyping = false;
      _messages.add(
        ChatMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}_bot',
          text: response,
          sender: MessageSender.bot,
          timestamp: DateTime.now(),
          kostSuggestions: suggestions.isNotEmpty ? suggestions : null,
        ),
      );
    } catch (error) {
      if (generation != _generation) return;
      _isBotTyping = false;
      _messages.add(
        ChatMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}_err',
          text: error is FormatException
              ? error.message
              : 'PapiBot belum dapat menjawab. Silakan coba lagi.',
          sender: MessageSender.bot,
          timestamp: DateTime.now(),
        ),
      );
    }
    notifyListeners();
  }

  Future<(String, List<KostModel>)> _chat(String message) async {
    if (message.length > 1500) {
      throw const FormatException('Gunakan pesan maksimal 1500 karakter.');
    }
    if (CatalogSearch.containsPrivateData(message)) {
      return (
        'Untuk mencari kost cukup sebutkan daerah, fasilitas, atau budget. Simpan data pribadi dan dokumen identitasmu ya.',
        <KostModel>[],
      );
    }
    final epoch = _generation;
    final previous = List<KostModel>.of(_selection);
    final memory = _criteria;
    final aliases = <String, String>{};
    final context = {
      ...memory.criteria,
      if (memory.area != null)
        'area': CatalogSearch.privateQuestion(memory.area!, aliases),
    };
    BotIntent? intent;
    if (!localEmulators && _uid != null) {
      final turns = _messages.reversed
          .where((m) => m.sender == MessageSender.user && m.text.length <= 1500)
          .take(4)
          .toList()
          .reversed
          .map((m) => CatalogSearch.privateQuestion(m.text, aliases))
          .toList();
      try {
        final raw = await _generate(
          'Kamu menafsirkan maksud penyewa PapiKost. Pesan terakhir adalah permintaan aktif. '
          'Pahami bahasa santai, singkatan, typo, negasi dan rujukan. Pilih greet, thanks, help (kemampuan), '
          'booking (panduan), clarify (ambigu, obrolan lain atau kebutuhan belum jelas), search (mencari atau memperbarui syarat), '
          'cheaper (lebih murah dari hasil tadi), detail, split (hitung bagian per orang), compare. '
          'Jangan pilih search untuk sapaan atau pertanyaan umum. Budget dan kampus pengguna merupakan kebutuhan kost. '
          'criteria hanya berisi perubahan eksplisit. Untuk fasilitas, berikan daftar lengkap setelah perubahan. '
          'Gunakan fresh hanya jika memulai pencarian baru. Budget rupiah per bulan. Pertahankan token anonim lokasi. '
          'Untuk split, people hanya jika jumlah orang disebut. card adalah nomor pilihan yang disebut. '
          'Konteks: ${jsonEncode(context)}. Aksi sebelumnya: ${_lastAction?.name}. '
          'Jumlah pilihan: ${previous.length}. Pesan dari lama ke baru: ${jsonEncode(turns)}',
        ).timeout(const Duration(seconds: 20));
        intent = BotIntent.decode(raw, memory, aliases);
        debugPrint(
          'PapiBot source=gemini model=$modelName action=${intent.action.name}',
        );
      } catch (e) {
        debugPrint(
          'PapiBot source=fallback model=$modelName reason=${_failure(e)}',
        );
      }
    } else {
      debugPrint(
        'PapiBot source=fallback reason=${localEmulators ? "emulator" : "signed_out"}',
      );
    }
    if (epoch != _generation) return ('', <KostModel>[]);
    intent ??= BotIntent.fallback(message, memory);
    final action = intent.action;
    final search = intent.criteria;
    _lastAction = action;
    switch (action) {
      case BotAction.greet:
        return ('Halo! Lagi cari kost di daerah mana?', <KostModel>[]);
      case BotAction.thanks:
        return ('Sama-sama! Semoga ketemu kost yang cocok, ya.', <KostModel>[]);
      case BotAction.help:
        return (
          'Aku bisa bantu cari kost sesuai budget, bandingkan pilihan, hitung patungan, atau jelaskan cara sewa. Mau mulai dari mana?',
          <KostModel>[],
        );
      case BotAction.booking:
        return (
          message.toLowerCase().contains('patungan')
              ? 'Pilih kost yang mendukung patungan, pilih sewa patungan, lalu undang teman yang sudah terverifikasi. Pemilik bisa meninjau setelah teman menyetujui undangan.'
              : 'Buka detail kost, pilih Sewa Solo, isi durasi dan tanggal mulai, lalu tekan Ajukan sewa. Statusnya bisa dilihat di riwayat pengajuan.',
          <KostModel>[],
        );
      case BotAction.clarify:
        if (search.hasCriteria) _criteria = search;
        return (
          search.hasCriteria
              ? 'Mau menambah syarat kost atau membahas pilihan yang tadi?'
              : 'Maksudnya mau cari kost atau tanya cara sewa? Kalau mau cari, sebutkan daerah atau budget bulananmu.',
          <KostModel>[],
        );
      default:
        break;
    }
    if (action == BotAction.search && !search.hasCriteria) {
      return (
        'Mau cari di daerah mana, atau berapa budget per bulanmu?',
        <KostModel>[],
      );
    }
    if (action == BotAction.search) _criteria = search;
    if (action == BotAction.compare && previous.length < 2) {
      return (
        'Untuk membandingkan, aku perlu minimal dua pilihan. Mau cari kost lain dengan kebutuhan yang sama?',
        <KostModel>[],
      );
    }
    if (action == BotAction.split &&
        (intent.people == null || intent.people! < 2)) {
      return ('Mau patungan berapa orang?', <KostModel>[]);
    }
    if ((action == BotAction.split ||
            action == BotAction.detail ||
            action == BotAction.cheaper) &&
        previous.isEmpty) {
      return (
        'Kost mana yang mau kamu bahas? Sebutkan daerah atau budget untuk mencari pilihan dulu.',
        <KostModel>[],
      );
    }
    final card = intent.card;
    if ((action == BotAction.detail && card == null && previous.length != 1) ||
        (card != null && card > previous.length)) {
      return ('Pilihan nomor berapa yang kamu maksud?', <KostModel>[]);
    }
    final ({List<KostModel> rooms, bool cached}) snapshot;
    try {
      snapshot = await catalog.readBotCatalog();
    } catch (error) {
      debugPrint(
        'PapiBot data=firestore status=failed reason=${_failure(error)}',
      );
      return (
        'Katalog belum bisa dibuka. Coba lagi saat koneksinya stabil, ya.',
        <KostModel>[],
      );
    }
    if (epoch != _generation) return ('', <KostModel>[]);
    debugPrint(
      'PapiBot data=firestore source=${snapshot.cached ? "cache" : "server"} action=${action.name}',
    );
    final note = snapshot.cached
        ? ' Data tersimpan di HP. Harga dan ketersediaan bisa berubah.'
        : '';
    if (snapshot.cached && snapshot.rooms.isEmpty) {
      return (
        'Belum ada katalog tersimpan di HP. Buka katalog saat terhubung ke internet.',
        <KostModel>[],
      );
    }
    if (action == BotAction.search || action == BotAction.cheaper) {
      final limit = action == BotAction.cheaper
          ? previous.map((r) => r.pricePerMonth).reduce((a, b) => a < b ? a : b)
          : null;
      final candidates = limit == null
          ? snapshot.rooms
          : snapshot.rooms.where((r) => r.pricePerMonth < limit).toList();
      var rooms = search.matches(candidates);
      var answer =
          'Ini pilihan yang cocok, mulai dari Rp ${rooms.isEmpty ? 0 : rooms.first.pricePerMonth.round()} per bulan.';
      if (rooms.isEmpty && limit != null) {
        return (
          'Belum ada yang lebih murah dari Rp ${limit.round()} dengan syarat tadi. Mau ubah lokasi atau fasilitas?$note',
          <KostModel>[],
        );
      }
      if (rooms.isEmpty) {
        final alt = search.alternative(snapshot.rooms);
        answer = alt.$1;
        rooms = alt.$2;
      }
      _selection = rooms;
      return ('$answer$note', rooms);
    }
    final selected = card == null ? previous : [previous[card - 1]];
    final available = {
      for (final r in snapshot.rooms)
        if (r.verificationStatus == 'ACC' && r.availableRooms > 0) r.id: r,
    };
    final rooms = selected
        .map((r) => available[r.id])
        .whereType<KostModel>()
        .toList();
    if (rooms.isEmpty || (action == BotAction.compare && rooms.length < 2)) {
      return (
        'Pilihan tadi sudah tidak cukup tersedia untuk permintaan ini. Mau cari lagi?$note',
        <KostModel>[],
      );
    }
    final lines = <String>[];
    for (final r in rooms) {
      if (action == BotAction.split) {
        final n = intent.people!;
        lines.add(
          !r.isSplitBillAvailable || n > r.maxOccupants
              ? '${r.name} tidak mendukung patungan $n orang.'
              : '${r.name}: Rp ${r.pricePerMonth.round()} dibagi $n, sekitar Rp ${(r.pricePerMonth / n).round()} per orang per bulan.',
        );
      } else {
        lines.add(
          '${r.name} — Rp ${r.pricePerMonth.round()}/bulan, ${r.type}, ${[r.address, r.city].where((v) => v.isNotEmpty).join(", ")}. '
          'Fasilitas: ${r.facilities.isEmpty ? "belum tercantum" : r.facilities.join(", ")}. Tersedia ${r.availableRooms} kamar.',
        );
      }
    }
    return ('${lines.join("\n")}$note', <KostModel>[]);
  }

  static String _failure(Object e) {
    final msg = e.toString().toLowerCase();
    if (e is TimeoutException) return 'timeout';
    if (e is FormatException) return 'invalid_output';
    if (msg.contains('appcheck') ||
        msg.contains('app check') ||
        msg.contains('attestation')) {
      return 'app_check';
    }
    if (e is QuotaExceeded ||
        msg.contains('429') ||
        msg.contains('quota') ||
        msg.contains('resource_exhausted')) {
      return 'quota_or_rate_limit';
    }
    if (e is ServiceApiNotEnabled || msg.contains('service_disabled')) {
      return 'api_disabled';
    }
    if (e is InvalidApiKey) return 'invalid_api_key';
    if (msg.contains('404') ||
        msg.contains('not found') ||
        msg.contains('not_found')) {
      return 'model_or_endpoint_unavailable';
    }
    if (msg.contains('401') || msg.contains('unauthenticated')) {
      return 'unauthenticated';
    }
    if (msg.contains('403') || msg.contains('permission')) {
      return 'permission_denied';
    }
    if (msg.contains('socket') || msg.contains('connection')) return 'network';
    return e.runtimeType.toString();
  }

  void clearMessages() {
    _generation++;
    _criteria = CatalogSearch.empty;
    _selection = [];
    _lastAction = null;
    _isBotTyping = false;
    _messages.clear();
    _messages.add(
      ChatMessage(
        id: 'welcome_${DateTime.now().millisecondsSinceEpoch}',
        text: 'Halo! Saya PapiBot 🤖\n\nAda yang bisa saya bantu?',
        sender: MessageSender.bot,
        timestamp: DateTime.now(),
      ),
    );
    notifyListeners();
  }
}
