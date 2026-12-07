import 'package:flutter/material.dart';
import 'package:firebase_ai/firebase_ai.dart';

import '../../catalog_search.dart';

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

  void bindUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    clearMessages();
  }

  final Future<String?> Function(String) _generate;
  static Future<String?> _gemini(String prompt) async {
    final model = FirebaseAI.googleAI().generativeModel(
      model: const String.fromEnvironment(
        'PAPIBOT_MODEL',
        defaultValue: 'gemini-3.1-flash-lite',
      ),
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
    final question = message.trim().toLowerCase();
    if (RegExp(
      r'^(halo|hai|hi|hallo|selamat pagi|selamat malam)( papibot)?[!.?]*$',
    ).hasMatch(question)) {
      return (
        'Halo! Mau cari kost di daerah mana? Anda juga bisa tanya cara sewa solo atau patungan.',
        <KostModel>[],
      );
    }
    if (RegExp(
      r'^(bagaimana |gimana )?(cara|caranya) (mengajukan |ajukan )?(sewa|booking)( solo| sendiri| patungan)?[?.!]*$',
    ).hasMatch(question)) {
      return (
        question.contains('patungan')
            ? 'Pilih kost yang mendukung patungan. Di detail kost, pilih sewa patungan, undang teman yang sudah terverifikasi, lalu kirim pengajuan. Pemilik bisa meninjau setelah teman menyetujui undangan.'
            : 'Dari detail kost, pilih Sewa Solo, isi durasi dan tanggal mulai, lalu tekan Ajukan sewa. Akun penyewa harus terverifikasi. Anda bisa melihat statusnya di riwayat pengajuan.',
        <KostModel>[],
      );
    }
    final search = CatalogSearch.parse(message);
    if (search != null) {
      final snapshot = await catalog.readBotCatalog();
      final rooms = search.matches(snapshot.rooms);
      if (snapshot.cached && snapshot.rooms.isEmpty) {
        return (
          'Belum ada katalog tersimpan di HP. Buka katalog saat terhubung ke internet.',
          rooms,
        );
      }
      final answer = rooms.isEmpty
          ? 'Belum ada kamar yang cocok. Coba ubah lokasi, fasilitas, atau harga.'
          : 'Berikut kamar yang sesuai dengan pencarian Anda.';
      return (
        snapshot.cached
            ? '$answer Data tersimpan di HP. Harga dan ketersediaan bisa berubah.'
            : answer,
        rooms,
      );
    }
    final snapshot = await catalog.readBotCatalog();
    final rooms = snapshot.rooms
        .where((r) => r.availableRooms > 0 && r.verificationStatus == 'ACC')
        .take(4)
        .toList();
    if (!localEmulators &&
        !snapshot.cached &&
        _uid != null &&
        rooms.isNotEmpty) {
      try {
        // Use only structured catalog attributes. Free-form user text can contain identity data.
        final topic = question.contains('fasilitas')
            ? 'fasilitas'
            : question.contains('harga')
            ? 'harga'
            : 'pilihan kamar';
        final rows = rooms.indexed.map(
          (entry) =>
              'Kamar ${entry.$1 + 1}: Rp ${entry.$2.pricePerMonth} per bulan, fasilitas ${entry.$2.facilities.where(const {"AC", "WiFi", "TV", "Laundry", "Dapur Bersama"}.contains).join(", ")}',
        );
        final result = await _generate(
          'Jelaskan $topic kepada penyewa dalam bahasa Indonesia berdasarkan daftar ini. Gunakan nomor urut kamar. ${rows.join("; ")}',
        ).timeout(const Duration(seconds: 20));
        if (result != null && result.isNotEmpty) return (result, rooms);
      } on Exception {
        // Quota, attestation and connectivity failures share the catalog fallback.
      }
    }
    return (
      rooms.isEmpty
          ? 'Belum ada kamar tersedia.'
          : 'Berikut pilihan dari katalog yang dapat Anda bandingkan.',
      rooms,
    );
  }

  void clearMessages() {
    _generation++;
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
