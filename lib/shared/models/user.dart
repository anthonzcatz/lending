class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.branchId,
    this.permissions = const [],
    this.disabled = false,
    this.mustChangePassword = false,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        role: json['role'] as String? ?? 'staff',
        branchId: (json['branch_id'] as num?)?.toInt(),
        permissions: (json['permissions'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        disabled: json['disabled'] as bool? ?? false,
        mustChangePassword: json['must_change_password'] as bool? ?? false,
      );

  final int id;
  final String name;
  final String email;
  final String role;
  final int? branchId;
  final List<String> permissions;
  final bool disabled;
  final bool mustChangePassword;

  bool get isAdmin => role == 'admin';
  bool get isManager => role == 'manager' || isAdmin;
  bool get isCollector => role == 'collector';

  bool can(String permission) =>
      isAdmin || permissions.contains(permission) || permissions.contains('*');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'branch_id': branchId,
        'permissions': permissions,
        'must_change_password': mustChangePassword,
      };
}
