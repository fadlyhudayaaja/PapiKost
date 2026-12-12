import '../../data/models/kost_model.dart';
import '../../data/repositories/kost_repository.dart';

class CatalogSearch {
  final String? type;
  final String? area;
  final Set<String> facilities;
  final bool split;
  final double? price;
  final bool below;
  final bool exact;

  const CatalogSearch._(
    this.type,
    this.area,
    this.facilities,
    this.split,
    this.price,
    this.below,
    this.exact,
  );

  static const empty = CatalogSearch._(
    null,
    null,
    {},
    false,
    null,
    false,
    false,
  );

  bool get hasCriteria =>
      type != null ||
      area != null ||
      price != null ||
      split ||
      facilities.isNotEmpty;

  Map<String, dynamic> get criteria => {
    if (type != null) 'type': type,
    if (area != null) 'area': area,
    if (price != null) 'budget': price,
    if (price != null)
      'limit': exact
          ? 'exact'
          : below
          ? 'below'
          : 'max',
    if (facilities.isNotEmpty) 'facilities': facilities.toList(),
    if (split) 'sharing': true,
  };

  // Missing fields retain their previous value. An explicit null clears one.
  CatalogSearch update(Map changes) {
    final fields = {...criteria, ...changes};
    if (changes.containsKey('budget') && !changes.containsKey('limit')) {
      fields['limit'] = 'max';
    }
    final kind = fields['type'];
    final location = fields['area'];
    final budget = fields['budget'];
    final required = fields['facilities'] ?? [];
    final sharing = fields['sharing'] ?? false;
    final limit = fields['limit'] ?? 'max';
    final allowed = KostRepository.facilities
        .map((f) => f.toLowerCase())
        .toSet();
    if (fields.keys.any(
          (k) => !{
            'type',
            'area',
            'budget',
            'facilities',
            'sharing',
            'limit',
          }.contains(k),
        ) ||
        !{null, 'PUTRI', 'PUTRA', 'CAMPUR'}.contains(kind) ||
        (location != null &&
            (location is! String ||
                location.trim().isEmpty ||
                location.length > 100)) ||
        (budget != null &&
            (budget is! num || !budget.isFinite || budget <= 0)) ||
        required is! List ||
        required.any(
          (f) => f is! String || !allowed.contains(f.toLowerCase()),
        ) ||
        sharing is! bool ||
        !{'below', 'exact', 'max'}.contains(limit)) {
      throw const FormatException();
    }
    return CatalogSearch._(
      kind,
      location?.toLowerCase(),
      required.cast<String>().map((f) => f.toLowerCase()).toSet(),
      sharing,
      budget?.toDouble(),
      limit == 'below',
      limit == 'exact',
    );
  }

  static final _words = {
    ...'halo hai hallo bot papibot kamu aku mahasiswa mahasiswi terima kasih makasih thanks apa bantuannya bisa ngapain panduan cara booking ajukan aplikasi sewa bandingin dibanding per orang total dibagi bagi bertiga berempat orangnya fasilitasnya stok tersedia ulang baru tetap hapus semua selain alternatif'
        .split(' '),
    ...'cari carikan kost kos kosan kostan kamar murah termurah harga mahal lebih paling yang yg dengan dgn dan ada punya pakai pake bisa boleh ga gak nggak tidak tanpa harus kalau kalo dekat deket dkt sekitar di daerah lokasi kampus usu medan universitas sumatera utara maksimal maks max budget bujet anggaran bawah kurang dari sampai rp juta jt ribu rb per bulan bulanan putri putra campur cewek cowok perempuan laki patungan sharing berdua sendiri solo rekomendasi rekomendasikan pilihan bantu saya mau pengen ingin dong aja saja tadi itu ini ganti tambah fasilitas gimana bagaimana apakah berapa wifi wifii ac parkiran motor mobil pertama kedua ketiga satu dua tiga nomor kartu tadi sebelumnya cocok lihat bandingkan rekomendasiin nyari cariin kosnya kamarnya fasilitasnya harganya berapaan cewe cowo putrii putrra wipi wify dekatt murahh campurr kostt kmar'
        .split(' '),
    ...KostRepository.facilities.join(' ').toLowerCase().split(' '),
  };

  // Only domain vocabulary and budget expressions leave the device.
  static bool containsPrivateData(String text) => RegExp(
    r'\b(ktp|kk|nik|npwp|paspor|password|sandi|pin|otp|token|kredensial|rekening|alamat rumah|nama lengkap|tanggal lahir)\b|https?://|\S+@\S+|\d{9,}',
    caseSensitive: false,
  ).hasMatch(text);

  static String privateQuestion(String text, Map<String, String> aliases) {
    if (containsPrivateData(text)) return '[pesan privat]';
    final tokens = RegExp(
      r'\brp\.?\s*\d{1,8}(?:[.]\d{3})*\b|\b\d{1,2}\s+orang\b|(?<![\w.,])\d{1,4}(?:[.,]\d{1,2})?\s*(?:jt|juta|rb|ribu)\b|[a-z]+|<=|<|>|\?',
    ).allMatches(text.toLowerCase());
    return tokens
        .map((m) {
          final word = m[0]!;
          if (_words.contains(word) ||
              word.startsWith(RegExp(r'rp\.?\s*\d')) ||
              !RegExp(r'^[a-z]').hasMatch(word)) {
            return word;
          }
          for (final entry in aliases.entries) {
            if (entry.value == word) return entry.key;
          }
          final key = 'token${aliases.length}';
          aliases[key] = word;
          return key;
        })
        .join(' ');
  }

  (String, List<KostModel>) alternative(List<KostModel> rooms) {
    for (final relaxed in ['harga', 'lokasi', 'fasilitas']) {
      final candidate = CatalogSearch._(
        type,
        relaxed == 'lokasi' ? null : area,
        relaxed == 'fasilitas' ? {} : facilities,
        split,
        relaxed == 'harga' ? null : price,
        below,
        exact,
      );
      if (candidate.area == null &&
          candidate.price == null &&
          candidate.facilities.isEmpty &&
          type == null &&
          !split) {
        continue;
      }
      final alternatives = candidate.matches(rooms);
      if (alternatives.isNotEmpty) {
        return (
          'Belum ada kamar yang memenuhi semua syarat. Berikut alternatif jika syarat $relaxed dilonggarkan.',
          alternatives,
        );
      }
    }
    return (
      'Belum ada kamar yang cocok. Mau mencoba daerah lain atau mengubah anggaran?',
      [],
    );
  }

  // Leave requests with unrecognised criteria to the conversational backend.
  static CatalogSearch? parse(String message) {
    var rest = message.toLowerCase().trim().replaceFirst(RegExp(r'[!?]$'), '');
    if (!RegExp(r'\b(kost?|kamar)\b').hasMatch(rest)) return null;
    final amount = RegExp(
      r'(?:(<=|<|di bawah|dibawah|kurang dari|maksimal|maks|budget|anggaran)\s*)?'
      r'(?:rp\.?\s*)?(\d+(?:[.,]\d+)?)\s*(juta|jt|ribu|rb)\b',
    ).firstMatch(rest);
    double? price;
    var exact = false;
    var below = false;
    if (amount != null) {
      final unit = amount[3]!;
      price =
          double.parse(amount[2]!.replaceAll(',', '.')) *
          (unit == 'juta' || unit == 'jt' ? 1000000 : 1000);
      below = {'<', 'di bawah', 'dibawah', 'kurang dari'}.contains(amount[1]);
      exact = amount[1] == null;
      rest = rest.replaceRange(amount.start, amount.end, ' ');
    }
    final kind = RegExp(r'\b(putri|putra|campur)\b').firstMatch(rest);
    if (kind != null) rest = rest.replaceRange(kind.start, kind.end, ' ');
    final split = RegExp(r'\bpatungan\b').hasMatch(rest);
    final facilities = <String>{};
    for (final facility in KostRepository.facilities) {
      final pattern = RegExp(
        r'\b' + RegExp.escape(facility.toLowerCase()) + r'\b',
      );
      if (pattern.hasMatch(rest)) {
        facilities.add(facility.toLowerCase());
        rest = rest.replaceAll(pattern, ' ');
      }
    }
    if (price == null && RegExp(r'\bmurah\b').hasMatch(rest)) {
      price = 1000000;
      rest = rest.replaceFirst(RegExp(r'\bmurah\b'), ' ');
    }
    rest = rest
        .replaceAll(
          RegExp(
            r'\b(cari|kost?|kamar|harga|yang|dengan|dan|bisa|patungan|per bulan)\b',
          ),
          ' ',
        )
        .trim();
    String? area;
    if (rest.isNotEmpty) {
      final location = RegExp(
        r'^(?:dekat|di|sekitar)\s+([a-z]+(?:\s+[a-z]+)*)$',
      ).firstMatch(rest);
      if (location == null) return null;
      area = location[1]!.replaceAll(RegExp(r'\s+'), ' ');
    }
    return CatalogSearch._(
      kind?[1]?.toUpperCase(),
      area,
      facilities,
      split,
      price,
      below,
      exact,
    );
  }

  List<KostModel> matches(List<KostModel> rooms) {
    final result = rooms.where((room) {
      final amount = price;
      final location = [
        room.name,
        room.address,
        room.city,
      ].join(' ').toLowerCase().replaceAll('universitas sumatera utara', 'usu');
      final requiredArea = area?.replaceAll(
        'universitas sumatera utara',
        'usu',
      );
      return room.verificationStatus == 'ACC' &&
          room.availableRooms > 0 &&
          (type == null || room.type == type) &&
          (amount == null ||
              (exact
                  ? room.pricePerMonth == amount
                  : below
                  ? room.pricePerMonth < amount
                  : room.pricePerMonth <= amount)) &&
          (!split || room.isSplitBillAvailable) &&
          (requiredArea == null || location.contains(requiredArea)) &&
          room.facilities
              .map((f) => f.trim().toLowerCase())
              .toSet()
              .containsAll(facilities);
    }).toList()..sort((a, b) => a.pricePerMonth.compareTo(b.pricePerMonth));
    return result.take(3).toList();
  }
}
