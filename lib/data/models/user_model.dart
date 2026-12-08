import 'package:equatable/equatable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel extends Equatable {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String role; // RENTER | OWNER | ADMIN
  final String? avatarUrl;
  final String? bio;
  final int schemaVersion;
  final bool isActive;
  final String verificationStatus;
  final String? reviewNoticeId;
  final String pekerjaan;
  final String kotaAsal;
  final String? rejectionReason;
  final Map<String, String?> dokumen;
  final bool isVerified;
  final DateTime? createdAt;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.avatarUrl,
    this.bio,
    this.schemaVersion = 1,
    this.isActive = true,
    this.reviewNoticeId,
    this.verificationStatus = 'BELUM_UPLOAD',
    this.pekerjaan = '',
    this.kotaAsal = '',
    this.rejectionReason,
    this.dokumen = const {},
    this.isVerified = false,
    this.createdAt,
  });

  bool get hasVerifiedIdentity =>
      isActive && verificationStatus == 'TERVERIFIKASI';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'].toString(),
      name: (json['name'] ?? json['nama']) as String,
      email: json['email'] as String,
      phone: (json['phone'] ?? json['noHp']) as String? ?? '',
      role: json['role'] as String,
      schemaVersion: json['schemaVersion'] as int? ?? 1,
      isActive: json.containsKey('isActive') ? json['isActive'] == true : true,
      reviewNoticeId: json['reviewNoticeId'] as String?,
      verificationStatus:
          json['verificationStatus'] as String? ?? 'BELUM_UPLOAD',
      pekerjaan: json['pekerjaan'] as String? ?? '',
      kotaAsal: json['kotaAsal'] as String? ?? '',
      rejectionReason: json['rejectionReason'] as String?,
      dokumen: Map<String, String?>.unmodifiable(json['dokumen'] as Map? ?? {}),
      avatarUrl: json['avatarUrl'] as String?,
      bio: json['bio'] as String?,
      isVerified: json['isVerified'] as bool? ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
    );
  }

  factory UserModel.fromFirestore(String id, Map<String, dynamic> data) {
    final createdAt = data['createdAt'];
    return UserModel.fromJson({
      ...data,
      'id': id,
      'createdAt': switch (createdAt) {
        Timestamp value => value.toDate().toIso8601String(),
        DateTime value => value.toIso8601String(),
        String value => value,
        _ => null,
      },
    });
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
    'avatarUrl': avatarUrl,
    'bio': bio,
    'schemaVersion': schemaVersion,
    'isActive': isActive,
    if (reviewNoticeId != null) 'reviewNoticeId': reviewNoticeId,
    'verificationStatus': verificationStatus,
    'pekerjaan': pekerjaan,
    'kotaAsal': kotaAsal,
    'rejectionReason': rejectionReason,
    'dokumen': dokumen,
    'isVerified': isVerified,
    'createdAt': createdAt?.toIso8601String(),
  };

  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? role,
    String? avatarUrl,
    String? bio,
    bool? isVerified,
    DateTime? createdAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      schemaVersion: schemaVersion,
      isActive: isActive,
      reviewNoticeId: reviewNoticeId,
      verificationStatus: verificationStatus,
      pekerjaan: pekerjaan,
      kotaAsal: kotaAsal,
      rejectionReason: rejectionReason,
      dokumen: dokumen,
      isVerified: isVerified ?? this.isVerified,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    email,
    phone,
    role,
    avatarUrl,
    bio,
    schemaVersion,
    isActive,
    reviewNoticeId,
    verificationStatus,
    pekerjaan,
    kotaAsal,
    rejectionReason,
    dokumen,
    isVerified,
    createdAt,
  ];
}
