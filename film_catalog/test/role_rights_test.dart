import 'package:flutter_test/flutter_test.dart';
import 'package:film_catalog/models/app_user.dart';

void main() {
  test('viewer can read catalog but cannot manage it', () {
    expect(Role.reader.canManageCatalog, isFalse);
    expect(Role.reader.canManageUsers, isFalse);
  });
  test('librarian can manage catalog', () {
    expect(Role.librarian.canManageCatalog, isTrue);
  });
  test('librarian can issue and close loans', () {
    expect(Role.librarian.canManageLoans, isTrue);
  });
  test('librarian cannot manage users or purge records', () {
    expect(Role.librarian.canManageUsers, isFalse);
    expect(Role.librarian.canPurge, isFalse);
  });
  test('admin can manage users', () {
    expect(Role.admin.canManageUsers, isTrue);
  });
  test('admin can purge and restore records', () {
    expect(Role.admin.canPurge, isTrue);
  });
  test('reader alone can open own loans screen', () {
    expect(canOpenPath(Role.reader, '/my-loans'), isTrue);
    expect(canOpenPath(Role.librarian, '/my-loans'), isFalse);
  });
  test('librarian alone can open loan management', () {
    expect(canOpenPath(Role.librarian, '/loans'), isTrue);
    expect(canOpenPath(Role.admin, '/loans'), isFalse);
  });
  test('only admin can open user management', () {
    expect(canOpenPath(Role.reader, '/users'), isFalse);
    expect(canOpenPath(Role.admin, '/users'), isTrue);
  });
  test('reader cannot open movie creation by URL', () {
    expect(canOpenPath(Role.reader, '/movies/0'), isFalse);
    expect(canOpenPath(Role.librarian, '/movies/0'), isTrue);
  });
}
