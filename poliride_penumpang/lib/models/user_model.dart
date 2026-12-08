class UserModel {
  final String id;
  final String npm;
  final String name;
  final String email;
  final String major;
  final String phone;
  final String gender;
  final String angkatan;
  final String semester;
  final String status;
  final String profilePicture;
  final String ktmPicture;
  final double balance;
  final int points;
  final String tier;
  final double rating;

  UserModel({
    this.id = '',
    this.npm = '',
    this.name = '',
    this.email = '',
    this.major = '',
    this.phone = '',
    this.gender = '',
    this.angkatan = '',
    this.semester = '',
    this.status = '',
    this.profilePicture = '',
    this.ktmPicture = '',
    this.balance = 0.0,
    this.points = 0,
    this.tier = '',
    this.rating = 0.0,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: (json['id'] ?? '').toString(),
      npm: (json['npm'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      major: (json['major'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      gender: (json['gender'] ?? '').toString(),
      angkatan: (json['angkatan'] ?? '').toString(),
      semester: (json['semester'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      profilePicture:
      (json['profilePicture'] ?? json['photoBase64'] ?? '').toString(),
      ktmPicture: (json['ktmPicture'] ?? '').toString(),
      balance: (json['balance'] as num?)?.toDouble() ?? 0.0,
      points: (json['points'] as num?)?.toInt() ?? 0,
      tier: (json['tier'] ?? '').toString(),
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'npm': npm,
      'name': name,
      'email': email,
      'major': major,
      'phone': phone,
      'gender': gender,
      'angkatan': angkatan,
      'semester': semester,
      'status': status,
      'profilePicture': profilePicture,
      'ktmPicture': ktmPicture,
      'balance': balance,
      'points': points,
      'tier': tier,
      'rating': rating,
    };
  }

  UserModel copyWith({
    String? id,
    String? npm,
    String? name,
    String? email,
    String? major,
    String? phone,
    String? gender,
    String? angkatan,
    String? semester,
    String? status,
    String? profilePicture,
    String? ktmPicture,
    double? balance,
    int? points,
    String? tier,
    double? rating,
  }) {
    return UserModel(
      id: id ?? this.id,
      npm: npm ?? this.npm,
      name: name ?? this.name,
      email: email ?? this.email,
      major: major ?? this.major,
      phone: phone ?? this.phone,
      gender: gender ?? this.gender,
      angkatan: angkatan ?? this.angkatan,
      semester: semester ?? this.semester,
      status: status ?? this.status,
      profilePicture: profilePicture ?? this.profilePicture,
      ktmPicture: ktmPicture ?? this.ktmPicture,
      balance: balance ?? this.balance,
      points: points ?? this.points,
      tier: tier ?? this.tier,
      rating: rating ?? this.rating,
    );
  }
}