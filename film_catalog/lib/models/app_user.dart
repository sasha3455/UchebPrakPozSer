enum Role { reader, librarian, admin }

extension RoleRights on Role {
  bool get canManageCatalog => this == Role.librarian || this == Role.admin;
  bool get canManageLoans => this == Role.librarian;
  bool get canManageUsers => this == Role.admin;
  bool get canPurge => this == Role.admin;
  String get label => switch (this) {
    Role.reader => 'Зритель',
    Role.librarian => 'Библиотекарь',
    Role.admin => 'Администратор',
  };
}

bool canOpenPath(Role role, String path) {
  if (path == '/my-loans') return role == Role.reader;
  if (path == '/loans') return role == Role.librarian;
  if (path == '/users' ||
      path == '/stats' ||
      path.endsWith('/restore') ||
      path.endsWith('/purge')) {
    return role.canManageUsers;
  }
  if (path == '/genres' ||
      path == '/studios' ||
      path == '/viewers' ||
      path.startsWith('/viewers/') ||
      path == '/movies/0' ||
      path == '/directors/0') {
    return role.canManageCatalog;
  }
  return true;
}

class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
  });
  final int id;
  final String username;
  final String name;
  final Role role;

  factory AppUser.fromJson(Map<String, dynamic> data) => AppUser(
    id: (data['id'] as num).toInt(),
    username: data['username'] as String,
    name: data['name'] as String,
    role: Role.values.byName(data['role'] as String),
  );
}
