import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:film_catalog/models/movie_query.dart';
import 'package:film_catalog/models/movie.dart';
import 'package:film_catalog/models/reference_entities.dart';
import 'package:film_catalog/repositories/reference_repository.dart';
import 'package:film_catalog/repositories/in_memory_movie_repository.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('copyWith can restore a soft-deleted movie', () {
    final movie = seedMovies.first.copyWith(deletedAt: DateTime(2020));
    expect(movie.isDeleted, isTrue);
    expect(movie.copyWith(clearDeletedAt: true).isDeleted, isFalse);
  });

  test('repository filters and paginates the movie catalog', () async {
    final repository = InMemoryMovieRepository(
      await SharedPreferences.getInstance(),
    );
    final result = await repository.find(
      const MovieQuery(search: 'Fight', size: 10),
    );
    expect(result.total, greaterThan(0));
    expect(result.items.length, lessThanOrEqualTo(10));
  });

  test(
    'models round-trip through JSON and reference data has a one-to-one card',
    () {
      final movie = seedMovies.first;
      expect(Movie.fromJson(movie.toJson()).title, movie.title);
      final viewer = seedViewers.first;
      final restored = Viewer.fromJson(viewer.toJson());
      expect(restored.card.number, viewer.card.number);
      expect(restored.email, viewer.email);
    },
  );
}
