import 'package:calendar/database/db_actions.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class WorkspaceMembersPage extends StatefulWidget {
  final WorkspaceStore store;
  final String calendarId;
  const WorkspaceMembersPage({
    super.key,
    required this.store,
    required this.calendarId,
  });
  @override
  State<WorkspaceMembersPage> createState() => _WorkspaceMembersPageState();
}

class _WorkspaceMembersPageState extends State<WorkspaceMembersPage> {
  final Map<String, Future<DocumentSnapshot<Map<String, dynamic>>>> _profiles =
      {};
  bool _busy = false;
  WorkspaceCalendar? get _calendar =>
      widget.store.calendars
          .where((c) => c.id == widget.calendarId)
          .firstOrNull;

  Future<void> _permissions(String uid, String name) async {
    final calendar = _calendar;
    if (calendar == null) return;
    final access = calendar.access(uid);
    var role = access.role;
    final overrides = Map<String, dynamic>.from(access.overrides);
    final result = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: Text('Permissions for $name'),
                  content: SizedBox(
                    width: 440,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButtonFormField<CalendarRole>(
                            value: role,
                            decoration: const InputDecoration(
                              labelText: 'Calendar role',
                            ),
                            items:
                                CalendarRole.values
                                    .where(
                                      (r) =>
                                          r != CalendarRole.owner &&
                                          (calendar
                                                      .access(widget.store.uid)
                                                      .role ==
                                                  CalendarRole.owner ||
                                              r != CalendarRole.admin),
                                    )
                                    .map(
                                      (r) => DropdownMenuItem(
                                        value: r,
                                        child: Text(_roleName(r)),
                                      ),
                                    )
                                    .toList(),
                            onChanged:
                                (value) => setDialogState(() {
                                  role = value!;
                                  overrides.clear();
                                }),
                          ),
                          const SizedBox(height: 16),
                          Text(_description(role)),
                          const SizedBox(height: 16),
                          if (calendar.access(widget.store.uid).role ==
                              CalendarRole.owner)
                            ExpansionTile(
                              title: const Text('Permission overrides'),
                              subtitle: const Text(
                                'Apply exceptions to this role',
                              ),
                              children:
                                  CalendarAbility.values.map((ability) {
                                    final policy = CalendarAccess(
                                      role,
                                      overrides: overrides,
                                    );
                                    return SwitchListTile(
                                      title: Text(_abilityName(ability)),
                                      value: policy.allows(ability),
                                      onChanged:
                                          (value) => setDialogState(
                                            () =>
                                                overrides[ability.name] = value,
                                          ),
                                    );
                                  }).toList(),
                            ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Save permissions'),
                    ),
                  ],
                ),
          ),
    );
    if (result != true || !mounted) return;
    await _run(() async {
      final ref = widget.store.db.collection('schedulers').doc(calendar.id);
      await widget.store.db.runTransaction((tx) async {
        final doc = await tx.get(ref);
        final data = doc.data() ?? {};
        final mine = CalendarAccess.fromData(data, widget.store.uid);
        final target = CalendarAccess.fromData(data, uid);
        if (!mine.allows(CalendarAbility.managePermissions) ||
            !target.isMember ||
            target.role == CalendarRole.owner ||
            uid == widget.store.uid ||
            (mine.role != CalendarRole.owner &&
                (target.role == CalendarRole.admin ||
                    role == CalendarRole.admin ||
                    overrides.isNotEmpty))) {
          throw StateError('You cannot change these permissions.');
        }
        final roles = Map<String, dynamic>.from(data['roles'] as Map? ?? {});
        final permissions = Map<String, dynamic>.from(
          data['permissionOverrides'] as Map? ?? {},
        );
        roles[uid] = role.name;
        permissions[uid] = overrides;
        final tasks = List<String>.from(data['taskPermission'] as List? ?? []);
        final people = List<String>.from(
          data['peoplePermission'] as List? ?? [],
        );
        tasks.remove(uid);
        people.remove(uid);
        final policy = CalendarAccess(role, overrides: overrides);
        // Legacy editors understand only all-event permissions.
        if (policy.allows(CalendarAbility.editAll)) tasks.add(uid);
        if (policy.allows(CalendarAbility.inviteMembers)) people.add(uid);
        tx.update(ref, {
          'roles': roles,
          'permissionOverrides': permissions,
          'permissionTarget': uid,
          'taskPermission': tasks,
          'peoplePermission': people,
        });
      });
    });
  }

  Future<void> _remove(String uid, String name) async {
    final leave = uid == widget.store.uid;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(leave ? 'Leave this calendar?' : 'Remove $name?'),
            content: Text(
              leave
                  ? 'You will lose access to its events.'
                  : 'Their calendar access will be revoked.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(leave ? 'Leave' : 'Remove'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await DbActions().removeCalendarMember(widget.calendarId, uid);
      if (leave && mounted) Navigator.pop(context);
    });
  }

  Future<void> _transfer(String uid, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('Transfer ownership to $name?'),
            content: const Text(
              'They will gain complete control, including deletion. You will become an admin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Transfer ownership'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final ref = widget.store.db
          .collection('schedulers')
          .doc(widget.calendarId);
      await widget.store.db.runTransaction((tx) async {
        final doc = await tx.get(ref);
        final data = doc.data() ?? {};
        if (CalendarAccess.fromData(data, widget.store.uid).role !=
                CalendarRole.owner ||
            !(data['members'] as List? ?? []).contains(uid)) {
          throw StateError(
            'Ownership or membership has changed. Refresh and try again.',
          );
        }
        final roles = Map<String, dynamic>.from(data['roles'] as Map? ?? {});
        final overrides = Map<String, dynamic>.from(
          data['permissionOverrides'] as Map? ?? {},
        );
        roles[widget.store.uid] = 'admin';
        roles.remove(uid);
        overrides.remove(widget.store.uid);
        overrides.remove(uid);
        tx.update(ref, {
          'ownerId': uid,
          if (data.containsKey('ownerID')) 'ownerID': uid,
          'roles': roles,
          'permissionOverrides': overrides,
          'taskPermission': FieldValue.arrayUnion([widget.store.uid]),
          'peoplePermission': FieldValue.arrayUnion([widget.store.uid]),
        });
      });
    });
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (e) {
      if (mounted) showWorkspaceError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final calendar = _calendar;
      if (calendar == null)
        return Scaffold(
          appBar: AppBar(title: const Text('Calendar access')),
          body: const Center(
            child: Text('You no longer have access to this calendar.'),
          ),
        );
      final mine = calendar.access(widget.store.uid);
      return Scaffold(
        appBar: AppBar(title: const Text('Members & permissions')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            SectionHeading(
              title: calendar.name,
              subtitle:
                  '${calendar.members.length} members · Permissions apply only to this calendar.',
            ),
            if (_busy) const LinearProgressIndicator(),
            for (final uid in calendar.members)
              FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: _profiles.putIfAbsent(
                  uid,
                  () => widget.store.db.collection('users').doc(uid).get(),
                ),
                builder: (context, snapshot) {
                  final name =
                      snapshot.data?.data()?['name']?.toString() ??
                      'Calendar member';
                  final access = calendar.access(uid);
                  final canManage =
                      mine.allows(CalendarAbility.managePermissions) &&
                      access.role != CalendarRole.owner &&
                      uid != widget.store.uid &&
                      (mine.role == CalendarRole.owner ||
                          access.role != CalendarRole.admin);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: ListTile(
                        minTileHeight: 80,
                        leading: CircleAvatar(
                          child: Text(
                            name.isEmpty
                                ? '?'
                                : name.characters.first.toUpperCase(),
                          ),
                        ),
                        title: Text(
                          '$name${uid == widget.store.uid ? ' (you)' : ''}',
                        ),
                        subtitle: Text(_roleName(access.role)),
                        trailing:
                            (canManage ||
                                    (uid == widget.store.uid &&
                                        mine.role != CalendarRole.owner))
                                ? PopupMenuButton<String>(
                                  enabled: !_busy,
                                  tooltip: 'Member actions',
                                  onSelected: (value) {
                                    if (value == 'permissions')
                                      _permissions(uid, name);
                                    if (value == 'remove') _remove(uid, name);
                                    if (value == 'transfer')
                                      _transfer(uid, name);
                                  },
                                  itemBuilder:
                                      (_) => [
                                        if (canManage)
                                          const PopupMenuItem(
                                            value: 'permissions',
                                            child: Text('Edit permissions'),
                                          ),
                                        if (mine.role == CalendarRole.owner)
                                          const PopupMenuItem(
                                            value: 'transfer',
                                            child: Text('Transfer ownership'),
                                          ),
                                        PopupMenuItem(
                                          value: 'remove',
                                          child: Text(
                                            uid == widget.store.uid
                                                ? 'Leave calendar'
                                                : 'Remove member',
                                          ),
                                        ),
                                      ],
                                )
                                : null,
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 16),
            const Text(
              'To invite someone, open People, find their email and choose Share calendar.',
            ),
          ],
        ),
      );
    },
  );
  String _roleName(CalendarRole role) =>
      role == CalendarRole.freeBusy
          ? 'Free / busy'
          : toBeginningOfSentenceCase(role.name);
  String _description(CalendarRole role) => switch (role) {
    CalendarRole.owner => 'Full control over this calendar.',
    CalendarRole.admin => 'Manage members, permissions and all events.',
    CalendarRole.editor => 'Create, edit and delete events.',
    CalendarRole.contributor =>
      'Create events and manage only their own events.',
    CalendarRole.viewer => 'Read event details without changing them.',
    CalendarRole.freeBusy =>
      'Private event details are withheld. Availability needs the redacted server feed.',
  };
  String _abilityName(CalendarAbility ability) => switch (ability) {
    CalendarAbility.viewDetails => 'View event details',
    CalendarAbility.createEvents => 'Create events',
    CalendarAbility.editOwn => 'Edit own events',
    CalendarAbility.editAll => 'Edit all events',
    CalendarAbility.deleteOwn => 'Delete own events',
    CalendarAbility.deleteAll => 'Delete all events',
    CalendarAbility.inviteMembers => 'Invite members',
    CalendarAbility.managePermissions => 'Manage permissions',
  };
}
