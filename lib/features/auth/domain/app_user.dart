import '../../../core/auth/roles.dart';
import '../../../core/util/fmt.dart';

class BranchInfo {
  const BranchInfo({
    required this.id,
    required this.name,
    required this.code,
    this.isActive = true,
  });

  final int id;
  final String name;
  final String code;
  final bool isActive;

  factory BranchInfo.fromJson(Map<String, dynamic> m) => BranchInfo(
        id: intOf(m['id']),
        name: (m['name'] as String?) ?? 'فرع #${m['id']}',
        code: (m['code'] as String?) ?? '',
        isActive: m['is_active'] != false && m['is_active'] != 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'is_active': isActive,
      };
}

/// Active branch selection (`isAll = true` sends `X-Branch-Id: all`, otherwise `X-Branch-Id: <branch.id>`).
class BranchSelection {
  const BranchSelection({this.branch, this.isAll = false});

  final BranchInfo? branch;
  final bool isAll;

  String get headerValue => isAll ? 'all' : (branch != null ? '${branch!.id}' : '');
  String get displayName => isAll ? 'كل الفروع' : (branch?.name ?? 'الفرع الرئيسي');
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.branchId,
    required this.canSwitchBranch,
    required this.roles,
    required this.permissions,
    required this.branches,
    required this.enabledFeatures,
  });

  final int id;
  final String name;
  final String email;
  final int? branchId;
  final bool canSwitchBranch;
  final Set<String> roles;
  final Set<String> permissions;
  final List<BranchInfo> branches;
  final Set<String> enabledFeatures;

  StationRole get primaryRole => StationRole.fromBackendRoles(roles);

  bool can(String module) => primaryRole.can(module, permissions: permissions, rawRoles: roles);
  bool canCreate(String module) => primaryRole.canCreate(module, permissions: permissions, rawRoles: roles);

  factory AppUser.fromJson(Map<String, dynamic> m) {
    final rawRoles = (m['roles'] as List?) ?? const [];
    final rawPerms = (m['permissions'] as List?) ?? const [];
    final rawBranches = (m['branches'] as List?) ?? const [];
    final rawFeatures = (m['enabled_features'] as List?) ?? const [];

    return AppUser(
      id: intOf(m['id']),
      name: (m['name'] as String?) ?? '',
      email: (m['email'] as String?) ?? '',
      branchId: m['branch_id'] == null ? null : intOf(m['branch_id']),
      canSwitchBranch: m['can_switch_branch'] == true || m['can_switch_branch'] == 1,
      roles: rawRoles.map((e) => '$e').toSet(),
      permissions: rawPerms.map((e) => '$e').toSet(),
      branches: rawBranches
          .whereType<Map>()
          .map((e) => BranchInfo.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      enabledFeatures: rawFeatures.map((e) => '$e').toSet(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'branch_id': branchId,
        'can_switch_branch': canSwitchBranch,
        'roles': roles.toList(),
        'permissions': permissions.toList(),
        'branches': [for (final b in branches) b.toJson()],
        'enabled_features': enabledFeatures.toList(),
      };
}
