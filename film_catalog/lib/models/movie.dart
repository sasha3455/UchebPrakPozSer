class Movie {
  const Movie({
    required this.id,
    required this.title,
    required this.year,
    required this.durationMinutes,
    required this.genre,
    required this.studio,
    required this.directorIds,
    required this.rating,
    required this.description,
    this.studioId,
    this.genreIds = const [],
    this.deletedAt,
  });

  final int id;
  final String title;
  final int year;
  final int durationMinutes;
  final String genre;
  final String studio;
  final List<int> directorIds;
  final double rating;
  final String description;
  final int? studioId;
  final List<int> genreIds;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Movie copyWith({
    String? title,
    int? year,
    int? durationMinutes,
    String? genre,
    String? studio,
    List<int>? directorIds,
    double? rating,
    String? description,
    int? studioId,
    List<int>? genreIds,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return Movie(
      id: id,
      title: title ?? this.title,
      year: year ?? this.year,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      genre: genre ?? this.genre,
      studio: studio ?? this.studio,
      directorIds: directorIds ?? this.directorIds,
      rating: rating ?? this.rating,
      description: description ?? this.description,
      studioId: studioId ?? this.studioId,
      genreIds: genreIds ?? this.genreIds,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'year': year,
    'durationMinutes': durationMinutes,
    'genre': genre,
    'studio': studio,
    'studioId': studioId,
    'genreIds': genreIds,
    'directorIds': directorIds,
    'rating': rating,
    'description': description,
    'deletedAt': deletedAt?.toIso8601String(),
  };

  factory Movie.fromJson(Map<String, dynamic> json) {
    int intValue(Object? value, [int fallback = 0]) =>
        value is num ? value.toInt() : int.tryParse('$value') ?? fallback;
    double doubleValue(Object? value, [double fallback = 0]) =>
        value is num ? value.toDouble() : double.tryParse('$value') ?? fallback;
    List<int> ids(Object? value) =>
        value is List ? value.map((item) => intValue(item)).toList() : <int>[];
    return Movie(
      id: intValue(json['id']),
      title: json['title'] as String? ?? '',
      year: intValue(json['year']),
      durationMinutes: intValue(json['durationMinutes']),
      genre: json['genre'] as String? ?? '',
      studio: json['studio'] as String? ?? '',
      studioId: json['studioId'] == null ? null : intValue(json['studioId']),
      genreIds: ids(json['genreIds']),
      directorIds: ids(json['directorIds']),
      rating: doubleValue(json['rating']),
      description: json['description'] as String? ?? '',
      deletedAt: json['deletedAt'] == null
          ? null
          : DateTime.tryParse('${json['deletedAt']}'),
    );
  }
}
