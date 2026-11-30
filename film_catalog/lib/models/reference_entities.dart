class Genre {
  const Genre({
    required this.id,
    required this.name,
    required this.description,
    this.deletedAt,
  });
  final int id;
  final String name;
  final String description;
  final DateTime? deletedAt;
  bool get isDeleted => deletedAt != null;
  Genre copyWith({
    String? name,
    String? description,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Genre(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory Genre.fromJson(Map<String, dynamic> json) => Genre(
    id: _int(json['id']),
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    deletedAt: _date(json['deletedAt']),
  );
}

class Studio {
  const Studio({
    required this.id,
    required this.name,
    required this.country,
    required this.website,
    this.deletedAt,
  });
  final int id;
  final String name;
  final String country;
  final String website;
  final DateTime? deletedAt;
  bool get isDeleted => deletedAt != null;
  Studio copyWith({
    String? name,
    String? country,
    String? website,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Studio(
    id: id,
    name: name ?? this.name,
    country: country ?? this.country,
    website: website ?? this.website,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'country': country,
    'website': website,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory Studio.fromJson(Map<String, dynamic> json) => Studio(
    id: _int(json['id']),
    name: json['name'] as String? ?? '',
    country: json['country'] as String? ?? '',
    website: json['website'] as String? ?? '',
    deletedAt: _date(json['deletedAt']),
  );
}

class ViewerCard {
  const ViewerCard({
    required this.number,
    required this.issuedAt,
    required this.expiresAt,
  });
  final String number;
  final DateTime issuedAt;
  final DateTime expiresAt;
  Map<String, dynamic> toJson() => {
    'number': number,
    'issuedAt': issuedAt.toIso8601String(),
    'expiresAt': expiresAt.toIso8601String(),
  };
  factory ViewerCard.fromJson(Map<String, dynamic> json) => ViewerCard(
    number: json['number'] as String? ?? '',
    issuedAt: _date(json['issuedAt']) ?? DateTime.now(),
    expiresAt: _date(json['expiresAt']) ?? DateTime.now(),
  );
}

class Viewer {
  const Viewer({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.card,
    this.deletedAt,
  });
  final int id;
  final String name;
  final String email;
  final String phone;
  final ViewerCard card;
  final DateTime? deletedAt;
  bool get isDeleted => deletedAt != null;
  Viewer copyWith({
    String? name,
    String? email,
    String? phone,
    ViewerCard? card,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => Viewer(
    id: id,
    name: name ?? this.name,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    card: card ?? this.card,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'card': card.toJson(),
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory Viewer.fromJson(Map<String, dynamic> json) => Viewer(
    id: _int(json['id']),
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    card: ViewerCard.fromJson(
      (json['card'] as Map?)?.cast<String, dynamic>() ?? {},
    ),
    deletedAt: _date(json['deletedAt']),
  );
}

int _int(Object? value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
DateTime? _date(Object? value) =>
    value == null ? null : DateTime.tryParse('$value');
