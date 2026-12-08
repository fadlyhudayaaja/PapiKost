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
      return room.availableRooms > 0 &&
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
