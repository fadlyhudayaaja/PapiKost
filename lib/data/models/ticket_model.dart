import 'package:equatable/equatable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class TicketModel extends Equatable {
  final String id;
  final String ownerId;
  final String reservationId;
  final String bookingId;
  final DateTime incidentDate;
  final String title;
  final String description;
  final String category;
  final String status;
  final List<String> imageUrls;
  final String renterId;
  final String renterName;
  final String kostId;
  final String kostName;
  final String? ownerNote;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const TicketModel({
    required this.id,
    this.ownerId = '',
    this.reservationId = '',
    this.bookingId = '',
    DateTime? incidentDate,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    required this.imageUrls,
    required this.renterId,
    required this.renterName,
    required this.kostId,
    required this.kostName,
    this.ownerNote,
    required this.createdAt,
    this.updatedAt,
  }) : incidentDate = incidentDate ?? createdAt;

  factory TicketModel.fromJson(Map<String, dynamic> json) {
    return TicketModel(
      id: json['id'].toString(),
      ownerId: json['ownerId'] as String? ?? '',
      bookingId: json['bookingId'] as String? ?? '',
      reservationId: json['reservationId'] as String? ?? '',
      incidentDate: _date(json['incidentDate'] ?? json['createdAt']),
      title: (json['judul'] ?? json['title']) as String,
      description: (json['deskripsi'] ?? json['description']) as String,
      category: (json['kategori'] ?? json['category']) as String? ?? 'LAINNYA',
      status: switch (json['status']) {
        'MENUNGGU' => 'PENDING',
        'DIPROSES' => 'IN_PROGRESS',
        'SELESAI' => 'DONE',
        _ => json['status'] as String? ?? 'PENDING',
      },
      imageUrls: json['fotoUrl'] is String
          ? [json['fotoUrl'] as String]
          : List<String>.from(json['imageUrls'] as List? ?? []),
      renterId: json['renterId'].toString(),
      renterName: json['renterName'] as String? ?? '',
      kostId: (json['kamarId'] ?? json['kostId']).toString(),
      kostName: (json['namaKost'] ?? json['kostName']) as String? ?? '',
      ownerNote: json['ownerNote'] as String?,
      createdAt: _date(json['createdAt']),
      updatedAt: json['updatedAt'] != null ? _date(json['updatedAt']) : null,
    );
  }

  static DateTime _date(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.parse(value);
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Map<String, dynamic> toJson() {
    if (bookingId.isNotEmpty) {
      return {
        'id': id,
        'bookingId': bookingId,
        'ownerId': ownerId,
        'kamarId': kostId,
        'namaKost': kostName,
        'renterId': renterId,
        'renterName': renterName,
        'kategori': category,
        'judul': title,
        'deskripsi': description,
        'fotoUrl': imageUrls.firstOrNull,
        'ownerNote': ownerNote,
        'status': switch (status) {
          'PENDING' => 'MENUNGGU',
          'IN_PROGRESS' => 'DIPROSES',
          'DONE' => 'SELESAI',
          _ => status,
        },
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
      };
    }
    return {
      'id': id,
      'ownerId': ownerId,
      'reservationId': reservationId,
      'incidentDate': incidentDate.toIso8601String(),
      'title': title,
      'description': description,
      'category': category,
      'kostId': kostId,
      'kostName': kostName,
      'renterId': renterId,
      'renterName': renterName,
      'status': status,
      'imageUrls': imageUrls,
      'ownerNote': ownerNote,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  TicketModel copyWith({String? status, String? ownerNote}) {
    return TicketModel(
      id: id,
      ownerId: ownerId,
      bookingId: bookingId,
      reservationId: reservationId,
      incidentDate: incidentDate,
      title: title,
      description: description,
      category: category,
      status: status ?? this.status,
      imageUrls: imageUrls,
      renterId: renterId,
      renterName: renterName,
      kostId: kostId,
      kostName: kostName,
      ownerNote: ownerNote ?? this.ownerNote,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    title,
    description,
    category,
    status,
    kostId,
    renterId,
    ownerId,
    reservationId,
    bookingId,
    incidentDate,
    ownerNote,
    imageUrls,
    updatedAt,
  ];
}

// Enum helper untuk kategori tiket
enum TicketCategory {
  air('AIR', 'Air & Plumbing'),
  listrik('LISTRIK', 'Listrik'),
  mebel('MEBEL', 'Mebel & Perabot'),
  struktur('STRUKTUR', 'Struktur Bangunan'),
  lainnya('LAINNYA', 'Lainnya');

  final String value;
  final String label;
  const TicketCategory(this.value, this.label);
}
