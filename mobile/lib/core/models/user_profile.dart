class UserProfile {
  final String id;
  final String phoneNumber;
  final String fullName;
  final String role;
  final String origin;
  final String email;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final bool isProfileComplete;
  final String? avatarUrl;
  final DateTime? deletionScheduledAt;
  final DateTime? createdAt;

  const UserProfile({
    required this.id,
    required this.phoneNumber,
    required this.fullName,
    this.role = 'tourist',
    this.origin = '',
    this.email = '',
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    this.isProfileComplete = false,
    this.avatarUrl,
    this.deletionScheduledAt,
    this.createdAt,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id']?.toString() ?? '',
      phoneNumber: json['phone_number']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? 'Wisatawan Ranah Minang',
      role: json['role']?.toString() ?? 'tourist',
      origin: json['origin']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      emergencyContactName: json['emergency_contact_name']?.toString() ?? '',
      emergencyContactPhone: json['emergency_contact_phone']?.toString() ?? '',
      isProfileComplete: json['is_profile_complete'] == true,
      avatarUrl: json['avatar_url']?.toString(),
      deletionScheduledAt: json['deletion_scheduled_at'] != null
          ? DateTime.tryParse(json['deletion_scheduled_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  UserProfile copyWith({
    String? id,
    String? phoneNumber,
    String? fullName,
    String? role,
    String? origin,
    String? email,
    String? emergencyContactName,
    String? emergencyContactPhone,
    bool? isProfileComplete,
    String? avatarUrl,
    DateTime? deletionScheduledAt,
    DateTime? createdAt,
  }) {
    return UserProfile(
      id: id ?? this.id,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      origin: origin ?? this.origin,
      email: email ?? this.email,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      deletionScheduledAt: deletionScheduledAt ?? this.deletionScheduledAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'phone_number': phoneNumber,
    'full_name': fullName,
    'role': role,
    if (origin.isNotEmpty) 'origin': origin,
    if (email.isNotEmpty) 'email': email,
    if (emergencyContactName.isNotEmpty)
      'emergency_contact_name': emergencyContactName,
    if (emergencyContactPhone.isNotEmpty)
      'emergency_contact_phone': emergencyContactPhone,
    'is_profile_complete': isProfileComplete,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
    if (deletionScheduledAt != null)
      'deletion_scheduled_at': deletionScheduledAt!.toIso8601String(),
    if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
  };

  /// Inisial kapital 1-2 huruf untuk avatar pengguna Minang
  String get initials {
    final clean = fullName.trim();
    if (clean.isEmpty) return 'W';
    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
}
