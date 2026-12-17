enum CalendarRole { owner, admin, editor, contributor, viewer, freeBusy }

enum CalendarAbility {
  viewDetails,
  createEvents,
  editOwn,
  editAll,
  deleteOwn,
  deleteAll,
  inviteMembers,
  managePermissions,
}

/// UI policy mirrors the proposed server policy. Firestore must independently
/// authorize every read/write; this class is never a security boundary.
class CalendarAccess {
  final CalendarRole role;
  final bool isMember;
  final Map<String, dynamic> overrides;

  const CalendarAccess(
    this.role, {
    this.isMember = true,
    this.overrides = const {},
  });

  factory CalendarAccess.fromData(Map<String, dynamic> data, String uid) {
    if (uid.isNotEmpty && (data['ownerId'] ?? data['ownerID']) == uid) {
      return const CalendarAccess(CalendarRole.owner);
    }
    final member =
        uid.isNotEmpty && (data['members'] as List? ?? []).contains(uid);
    final roles = data['roles'] as Map? ?? {};
    final explicit = roles[uid]?.toString();
    // Never honor "owner" in a mutable role map.
    final role =
        CalendarRole.values
            .where((r) => r != CalendarRole.owner)
            .where((r) => r.name == explicit)
            .firstOrNull;
    final permissions = data['permissionOverrides'] as Map? ?? {};
    return CalendarAccess(
      role ??
          (explicit != null
              ? CalendarRole.viewer
              : (data['taskPermission'] as List? ?? []).contains(uid)
              ? CalendarRole.editor
              : CalendarRole.viewer),
      isMember: member,
      overrides:
          permissions[uid] is Map
              ? Map<String, dynamic>.from(permissions[uid])
              : const {},
    );
  }

  bool allows(CalendarAbility ability) {
    if (!isMember) return false;
    if (role == CalendarRole.owner) return true;
    if (overrides[ability.name] is bool) return overrides[ability.name] as bool;
    switch (ability) {
      case CalendarAbility.viewDetails:
        return role != CalendarRole.freeBusy;
      case CalendarAbility.createEvents:
      case CalendarAbility.editOwn:
      case CalendarAbility.deleteOwn:
        return {
          CalendarRole.admin,
          CalendarRole.editor,
          CalendarRole.contributor,
        }.contains(role);
      case CalendarAbility.editAll:
      case CalendarAbility.deleteAll:
        return role == CalendarRole.admin || role == CalendarRole.editor;
      case CalendarAbility.inviteMembers:
      case CalendarAbility.managePermissions:
        return role == CalendarRole.admin;
    }
  }

  bool canEdit(String creator, String uid) =>
      allows(CalendarAbility.editAll) ||
      (creator == uid && allows(CalendarAbility.editOwn));
  bool canDelete(String creator, String uid) =>
      allows(CalendarAbility.deleteAll) ||
      (creator == uid && allows(CalendarAbility.deleteOwn));
}
