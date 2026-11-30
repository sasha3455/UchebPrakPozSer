class Director {
  const Director({
    required this.id,
    required this.name,
    required this.country,
    required this.birthYear,
    required this.bio,
    this.deletedAt,
  });

  final int id;
  final String name;
  final String country;
  final int birthYear;
  final String bio;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Director copyWith({
    String? name,
    String? country,
    int? birthYear,
    String? bio,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Director(
      id: id,
      name: name ?? this.name,
      country: country ?? this.country,
      birthYear: birthYear ?? this.birthYear,
      bio: bio ?? this.bio,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'country': country,
    'birthYear': birthYear,
    'bio': bio,
    'deletedAt': deletedAt?.toIso8601String(),
  };

  factory Director.fromJson(Map<String, dynamic> json) => Director(
    id: json['id'] is num
        ? (json['id'] as num).toInt()
        : int.tryParse('${json['id']}') ?? 0,
    name: json['name'] as String? ?? '',
    country: json['country'] as String? ?? '',
    birthYear: json['birthYear'] is num
        ? (json['birthYear'] as num).toInt()
        : int.tryParse('${json['birthYear']}') ?? 0,
    bio: json['bio'] as String? ?? '',
    deletedAt: json['deletedAt'] == null
        ? null
        : DateTime.tryParse('${json['deletedAt']}'),
  );
}
