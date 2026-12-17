import 'package:calendar/database/db_actions.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class WorkspacePeoplePage extends StatefulWidget {
  final WorkspaceStore store;
  const WorkspacePeoplePage({super.key, required this.store});
  @override
  State<WorkspacePeoplePage> createState() => _WorkspacePeoplePageState();
}

class _WorkspacePeoplePageState extends State<WorkspacePeoplePage> {
  final _search = TextEditingController();
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _results = [];
  bool _searching = false;
  bool _searched = false;
  String? _error;
  final Set<String> _busy = {};
  Future<void> _lookup() async {
    final email = _search.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a complete email address.');
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final result =
          await widget.store.db
              .collection('users')
              .where('email', isEqualTo: email)
              .limit(1)
              .get();
      if (mounted)
        setState(() {
          _results =
              result.docs
                  .where(
                    (doc) =>
                        doc.id != widget.store.uid &&
                        doc.data()['allowDiscovery'] != false,
                  )
                  .toList();
          _searched = true;
        });
    } catch (e) {
      if (mounted)
        setState(
          () =>
              _error =
                  'Search is unavailable. Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _share(String id, String name) async {
    final calendars =
        widget.store.calendars
            .where(
              (c) =>
                  c
                      .access(widget.store.uid)
                      .allows(CalendarAbility.inviteMembers) ||
                  (c.data['peoplePermission'] as List? ?? []).contains(
                    widget.store.uid,
                  ),
            )
            .toList();
    if (calendars.isEmpty) {
      showWorkspaceError(
        context,
        StateError('You need permission to invite people to a calendar.'),
      );
      return;
    }
    final selected = await showDialog<WorkspaceCalendar>(
      context: context,
      builder:
          (context) => SimpleDialog(
            title: Text('Share a calendar with $name'),
            children:
                calendars
                    .map(
                      (c) => SimpleDialogOption(
                        padding: const EdgeInsets.all(16),
                        onPressed: () => Navigator.pop(context, c),
                        child: Text(c.name),
                      ),
                    )
                    .toList(),
          ),
    );
    if (selected == null || !mounted) return;
    setState(() => _busy.add(id));
    try {
      if (selected.members.contains(id))
        throw StateError('This person is already a member.');
      await DbActions().sendCalendarInvitation(
        schedulerId: selected.id,
        friendId: id,
        calendarName: selected.name,
        inviterId: widget.store.uid,
        inviterName:
            widget.store.profile['name']?.toString() ?? 'A calendar member',
      );
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Calendar invitation sent')),
        );
    } catch (e) {
      if (mounted) showWorkspaceError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _connect(String id) async {
    setState(() => _busy.add(id));
    try {
      if (!await FriendsDB().addFriend(id))
        throw StateError('Unable to send this request.');
    } catch (e) {
      if (mounted) showWorkspaceError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends =
        (widget.store.profile['friends'] as List? ?? [])
            .map((id) => '$id')
            .toList();
    final pending =
        (widget.store.profile['pendingFriends'] as List? ?? [])
            .map((id) => '$id')
            .toList();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SectionHeading(
          title: 'Better, together.',
          subtitle:
              'Share a calendar directly. You don’t need to be contacts first.',
        ),
        TextField(
          controller: _search,
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) => _lookup(),
          decoration: InputDecoration(
            labelText: 'Find someone by their exact email',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Search',
              onPressed: _searching ? null : _lookup,
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        if (_searching) const LinearProgressIndicator(),
        if (_error != null) FeedbackBanner(message: _error!),
        if (_searched && _results.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'No available contact found. Check the address with the person you want to invite.',
            ),
          ),
        for (final doc in _results)
          _person(
            doc.id,
            doc.data(),
            friends.contains(doc.id),
            pending.contains(doc.id),
          ),
        const SizedBox(height: 32),
        Text('YOUR PEOPLE', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 16),
        if (friends.isEmpty && pending.isEmpty)
          const EmptyState(
            icon: Icons.people_outline,
            title: 'Plans are better shared',
            message:
                'Find someone by email to connect or invite them to a calendar.',
          ),
        for (final id in {...friends, ...pending})
          FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            future: widget.store.db.collection('users').doc(id).get(),
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return const ListTile(title: Text('Contact unavailable'));
              if (!snapshot.hasData)
                return const ListTile(title: Text('Loading contact…'));
              return _person(
                id,
                snapshot.data!.data() ?? {},
                friends.contains(id),
                pending.contains(id),
              );
            },
          ),
      ],
    );
  }

  Widget _person(
    String id,
    Map<String, dynamic> data,
    bool friend,
    bool pending,
  ) {
    final name = data['name']?.toString().trim();
    final displayName = name == null || name.isEmpty ? 'Calendar member' : name;
    final mutual =
        widget.store.calendars
            .where((c) => c.members.contains(id))
            .map((c) => c.name)
            .toList();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  child: Text(displayName.characters.first.toUpperCase()),
                ),
                title: Text(displayName),
                subtitle: Text(
                  pending
                      ? 'Contact request · Pending'
                      : friend
                      ? 'Contact · Accepted'
                      : 'Available to invite',
                ),
              ),
              if (mutual.isNotEmpty)
                Text('Shared calendars: ${mutual.join(', ')}'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed:
                        _busy.contains(id)
                            ? null
                            : () => _share(id, displayName),
                    icon: const Icon(Icons.calendar_month_outlined, size: 18),
                    label: const Text('Share calendar'),
                  ),
                  if (!friend && !pending)
                    TextButton(
                      onPressed: _busy.contains(id) ? null : () => _connect(id),
                      child: const Text('Connect'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }
}
