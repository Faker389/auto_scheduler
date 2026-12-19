import 'package:calendar/auth/auth_service.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/database/widget_bridge.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/models/icalendar_export.dart';
import 'package:calendar/screens/workspace_members.dart';
import 'package:calendar/theme/app_theme.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

Future<void> createWorkspaceCalendar(
  BuildContext context,
  WorkspaceStore store, {
  WorkspaceCalendar? calendar,
  String category = 'personal',
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder:
      (_) =>
          _CalendarForm(store: store, calendar: calendar, category: category),
);

class _CalendarForm extends StatefulWidget {
  final WorkspaceStore store;
  final WorkspaceCalendar? calendar;
  final String category;
  const _CalendarForm({
    required this.store,
    this.calendar,
    this.category = 'personal',
  });
  @override
  State<_CalendarForm> createState() => _CalendarFormState();
}

class _CalendarFormState extends State<_CalendarForm> {
  late final TextEditingController _name;
  late String _category;
  late Color _color;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.calendar?.name);
    _category = widget.calendar?.category ?? widget.category;
    _color = widget.calendar?.color ?? AppTheme.violet;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _name.text.trim().length > 80) {
      setState(() => _error = 'Use a name between 1 and 80 characters.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final data = <String, dynamic>{
        'name': _name.text.trim(),
        'type': _category,
        'themeColor': _color.toARGB32().toString(),
      };
      if (widget.calendar == null) {
        final id = 'scheduler_${const Uuid().v4()}';
        await DbActions().addScheduler(id, {
          ...data,
          'scheduler_id': id,
          'ownerId': widget.store.uid,
          'members': [widget.store.uid],
          'pendingRequest': <String>[],
          'taskPermission': <String>[],
          'peoplePermission': <String>[],
          'created_at': DateTime.now().toIso8601String(),
        });
      } else {
        await DbActions().updateCalendar(widget.calendar!.id, data);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(() {
          _saving = false;
          _error =
              'Could not save this calendar. Check your access and connection.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.calendar == null
            ? 'A calendar for your world'
            : 'Customize calendar',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) FeedbackBanner(message: _error!),
              TextField(
                controller: _name,
                autofocus: true,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Calendar name',
                  hintText: 'e.g. Family plans',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _category,
                decoration: const InputDecoration(labelText: 'Made for'),
                items:
                    ['personal', 'family', 'team']
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(toBeginningOfSentenceCase(c)),
                          ),
                        )
                        .toList(),
                onChanged:
                    _saving
                        ? null
                        : (value) => setState(() => _category = value!),
              ),
              const SizedBox(height: 24),
              const Text('Calendar color'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children:
                    AppTheme.calendarColors
                        .map(
                          (color) => IconButton(
                            tooltip:
                                'Color ${AppTheme.calendarColors.indexOf(color) + 1}',
                            onPressed:
                                _saving
                                    ? null
                                    : () => setState(() => _color = color),
                            style: IconButton.styleFrom(
                              backgroundColor: color.withValues(alpha: .2),
                            ),
                            icon: Icon(
                              _color == color
                                  ? Icons.check_circle
                                  : Icons.circle,
                              color: color,
                            ),
                          ),
                        )
                        .toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save calendar'),
        ),
      ],
    ),
  );
}

class WorkspaceCalendarsPage extends StatelessWidget {
  final WorkspaceStore store;
  const WorkspaceCalendarsPage({super.key, required this.store});

  Future<void> _toggle(BuildContext context, String key, String id) async {
    final values = List<String>.from(store.profile[key] as List? ?? []);
    values.contains(id) ? values.remove(id) : values.add(id);
    try {
      await store.preference(key, values);
    } catch (e) {
      if (context.mounted) showWorkspaceError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      SectionHeading(
        title: 'Calendars',
        subtitle: 'A shared space for every part of life.',
        action: IconButton.filled(
          tooltip: 'Create calendar',
          onPressed: () => createWorkspaceCalendar(context, store),
          icon: const Icon(Icons.add),
        ),
      ),
      for (final category in ['personal', 'family', 'team']) ...[
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          child: Row(
            children: [
              Icon(
                category == 'personal'
                    ? Icons.person_outline
                    : category == 'family'
                    ? Icons.home_outlined
                    : Icons.work_outline,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                toBeginningOfSentenceCase(category),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(width: 8),
              Text(
                '${store.calendars.where((c) => c.category == category).length}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (!store.calendars.any((c) => c.category == category))
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Text(
              'No $category calendars yet.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final calendar in store.calendars.where(
          (c) => c.category == category,
        ))
          _card(context, calendar),
      ],
    ],
  );

  Widget _card(BuildContext context, WorkspaceCalendar calendar) {
    final access = calendar.access(store.uid);
    final favorite = (store.profile['favoriteCalendars'] as List? ?? [])
        .contains(calendar.id);
    final hidden = (store.profile['hiddenCalendars'] as List? ?? []).contains(
      calendar.id,
    );
    final upcoming =
        store.events
            .where(
              (e) =>
                  e.schedulerID == calendar.id &&
                  e.date.isAfter(DateTime.now()),
            )
            .firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: calendar.color.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.calendar_today_outlined,
                      color: calendar.color,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          calendar.name,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${calendar.members.length} member${calendar.members.length == 1 ? '' : 's'}'
                          ' · ${toBeginningOfSentenceCase(access.role.name)}${hidden ? ' · Hidden' : ''}',
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: favorite ? 'Remove favorite' : 'Favorite',
                    onPressed:
                        () =>
                            _toggle(context, 'favoriteCalendars', calendar.id),
                    icon: Icon(
                      favorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color:
                          favorite
                              ? Theme.of(context).colorScheme.primary
                              : null,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Calendar actions',
                    onSelected: (value) async {
                      if (value == 'hide') {
                        await _toggle(context, 'hiddenCalendars', calendar.id);
                      } else if (value == 'default') {
                        try {
                          await store.preference(
                            'defaultCalendar',
                            calendar.id,
                          );
                        } catch (e) {
                          if (context.mounted) showWorkspaceError(context, e);
                        }
                      } else if (value == 'edit') {
                        createWorkspaceCalendar(
                          context,
                          store,
                          calendar: calendar,
                        );
                      } else if (value == 'export') {
                        await Clipboard.setData(
                          ClipboardData(
                            text: ICalendarExport.encode(
                              calendar.name,
                              store.events.where(
                                (event) => event.schedulerID == calendar.id,
                              ),
                            ),
                          ),
                        );
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Calendar copied as ICS. Save it as a .ics file to import elsewhere.',
                              ),
                            ),
                          );
                      } else if (value == 'delete') {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder:
                              (context) => AlertDialog(
                                title: Text('Delete ${calendar.name}?'),
                                content: const Text(
                                  'This permanently deletes the calendar and its events for every member. '
                                  'Export it first if you need a copy. You can archive it instead.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed:
                                        () => Navigator.pop(context, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed:
                                        () => Navigator.pop(context, true),
                                    child: const Text('Delete calendar'),
                                  ),
                                ],
                              ),
                        );
                        if (confirmed == true) {
                          try {
                            await DbActions().deleteCalendar(calendar.id);
                          } catch (e) {
                            if (context.mounted) showWorkspaceError(context, e);
                          }
                        }
                      } else if (value == 'duplicate' ||
                          value == 'archive' ||
                          value == 'first') {
                        try {
                          if (value == 'duplicate') {
                            await store.duplicateCalendar(calendar);
                          } else if (value == 'archive') {
                            await DbActions().updateCalendar(calendar.id, {
                              'archived': calendar.data['archived'] != true,
                            });
                          } else {
                            await store.preference('calendarOrder', [
                              calendar.id,
                              ...store.calendars
                                  .where((c) => c.id != calendar.id)
                                  .map((c) => c.id),
                            ]);
                          }
                        } catch (e) {
                          if (context.mounted) showWorkspaceError(context, e);
                        }
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (_) => WorkspaceMembersPage(
                                  store: store,
                                  calendarId: calendar.id,
                                ),
                          ),
                        );
                      }
                    },
                    itemBuilder:
                        (_) => [
                          PopupMenuItem(
                            value: 'hide',
                            child: Text(
                              hidden
                                  ? 'Show in calendar'
                                  : 'Hide from calendar',
                            ),
                          ),
                          if (access.allows(CalendarAbility.createEvents))
                            const PopupMenuItem(
                              value: 'default',
                              child: Text('Use as default'),
                            ),
                          if (access.role == CalendarRole.owner)
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Name and color'),
                            ),
                          const PopupMenuItem(
                            value: 'settings',
                            child: Text('Members and sharing'),
                          ),
                          if (access.allows(CalendarAbility.viewDetails))
                            const PopupMenuItem(
                              value: 'export',
                              child: Text('Copy ICS export'),
                            ),
                          if (access.allows(CalendarAbility.viewDetails))
                            const PopupMenuItem(
                              value: 'duplicate',
                              child: Text('Duplicate calendar'),
                            ),
                          const PopupMenuItem(
                            value: 'first',
                            child: Text('Move to top'),
                          ),
                          if (access.role == CalendarRole.owner)
                            PopupMenuItem(
                              value: 'archive',
                              child: Text(
                                calendar.data['archived'] == true
                                    ? 'Restore calendar'
                                    : 'Archive calendar',
                              ),
                            ),
                          if (access.role == CalendarRole.owner)
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete calendar'),
                            ),
                        ],
                  ),
                ],
              ),
              if (calendar.data['archived'] == true) ...[
                const SizedBox(height: 12),
                const Text('Archived · hidden from the main calendar'),
              ],
              if (upcoming != null) ...[
                const SizedBox(height: 16),
                Text(
                  'NEXT  ${DateFormat('MMM d · HH:mm').format(upcoming.date)}  ${upcoming.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (store.profile['defaultCalendar'] == calendar.id) ...[
                const SizedBox(height: 8),
                Text(
                  'Default calendar',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class WorkspaceInboxPage extends StatefulWidget {
  final WorkspaceStore store;
  const WorkspaceInboxPage({super.key, required this.store});
  @override
  State<WorkspaceInboxPage> createState() => _WorkspaceInboxPageState();
}

class _WorkspaceInboxPageState extends State<WorkspaceInboxPage> {
  final Set<String> _busy = {};
  String _filter = 'All';
  Future<void> _respond(String id, bool accept, bool calendar) async {
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      bool success = true;
      if (calendar) {
        if (accept) {
          success = await DbActions().acceptCalendarInvitation(
            id,
            widget.store.uid,
          );
        } else {
          await DbActions().cancelCalendarInvitation(id, widget.store.uid);
        }
      } else {
        success =
            accept
                ? await FriendsDB().acceptFriend(id)
                : await FriendsDB().removeFriend(id);
      }
      if (!success)
        throw StateError(
          'This invitation could not be updated. It may have expired.',
        );
    } catch (e) {
      if (mounted) showWorkspaceError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const SectionHeading(
        title: 'Inbox',
        subtitle: 'Your invitations, all in one place.',
      ),
      Wrap(
        spacing: 8,
        children:
            ['All', 'Calendars', 'People']
                .map(
                  (filter) => ChoiceChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                )
                .toList(),
      ),
      const SizedBox(height: 24),
      if (widget.store.unreadCount == 0)
        const EmptyState(
          icon: Icons.mark_email_read_outlined,
          title: 'You’re all caught up',
          message:
              'Calendar invitations and contact requests will appear here.',
        ),
      if (_filter != 'People')
        for (final invite in widget.store.invitations)
          _invitation(
            id: '${invite['schedulerId']}',
            calendar: true,
            title: invite['calendarName']?.toString() ?? 'Calendar invitation',
            subtitle:
                '${invite['inviterName'] ?? 'A calendar member'} invited you to join',
          ),
      if (_filter != 'Calendars')
        for (final id in widget.store.contactRequests)
          FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            future: widget.store.db.collection('users').doc(id).get(),
            builder:
                (context, snapshot) => _invitation(
                  id: id,
                  calendar: false,
                  title:
                      snapshot.data?.data()?['name']?.toString() ??
                      'Contact request',
                  subtitle: 'Would like to connect with you',
                ),
          ),
    ],
  );
  Widget _invitation({
    required String id,
    required bool calendar,
    required String title,
    required String subtitle,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                calendar
                    ? Icons.calendar_month_outlined
                    : Icons.person_add_outlined,
              ),
              title: Text(title),
              subtitle: Text('$subtitle · Pending'),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed:
                      _busy.contains(id)
                          ? null
                          : () => _respond(id, true, calendar),
                  child: Text(_busy.contains(id) ? 'Updating…' : 'Accept'),
                ),
                TextButton(
                  onPressed:
                      _busy.contains(id)
                          ? null
                          : () => _respond(id, false, calendar),
                  child: const Text('Decline'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class WorkspaceProfilePage extends StatefulWidget {
  final WorkspaceStore store;
  final VoidCallback onPeople;
  const WorkspaceProfilePage({
    super.key,
    required this.store,
    required this.onPeople,
  });
  @override
  State<WorkspaceProfilePage> createState() => _WorkspaceProfilePageState();
}

class _WorkspaceProfilePageState extends State<WorkspaceProfilePage> {
  Future<void> _pinWidget(String kind) async {
    await WidgetBridge.update(widget.store);
    final requested = await WidgetBridge.pin(kind);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          requested
              ? 'Confirm placement on your home screen.'
              : 'Long-press your home screen, choose Widgets, then Auto Scheduler.',
        ),
      ),
    );
  }

  Future<void> _editName() async {
    final form = GlobalKey<FormState>();
    final controller = TextEditingController(
      text: widget.store.profile['name']?.toString(),
    );
    final value = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('What should we call you?'),
            content: Form(
              key: form,
              child: TextFormField(
                controller: controller,
                autofocus: true,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Display name'),
                validator:
                    (value) =>
                        value == null || value.trim().isEmpty
                            ? 'Enter a display name.'
                            : value.trim().length > 60
                            ? 'Use up to 60 characters.'
                            : null,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(context, controller.text.trim());
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
    );
    // Dialog fields remain mounted during the route's closing animation.
    Future<void>.delayed(const Duration(seconds: 1), controller.dispose);
    if (value == null) return;
    try {
      await widget.store.preference('name', value);
      final doc =
          await widget.store.db.collection('users').doc(widget.store.uid).get();
      await HiveService().storeUserData(doc, widget.store.uid);
    } catch (e) {
      if (mounted) showWorkspaceError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.store.profile;
    final rawName = profile['name']?.toString() ?? '';
    final name =
        rawName.isEmpty ||
                RegExp(
                  r'^(?:user)?[0-9a-f-]{32,}$',
                  caseSensitive: false,
                ).hasMatch(rawName)
            ? 'Your profile'
            : rawName;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SectionHeading(
          title: 'Profile & preferences',
          subtitle: 'Make Auto Scheduler feel like you.',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  child: Text(
                    name.characters.first.toUpperCase(),
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 4),
                      const Text('Public display name'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit display name',
                  onPressed: _editName,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('YOUR WORKSPACE', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: const Text('People'),
                subtitle: const Text('Contacts and calendar sharing'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.onPeople,
              ),
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: const Text('Appearance'),
                subtitle: const Text('Light, dark or follow your device'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: ValueListenableBuilder<ThemeMode>(
                  valueListenable: AppTheme.mode,
                  builder:
                      (context, mode, _) => Wrap(
                        spacing: 8,
                        children:
                            ThemeMode.values
                                .map(
                                  (value) => ChoiceChip(
                                    label: Text(
                                      toBeginningOfSentenceCase(value.name),
                                    ),
                                    selected: mode == value,
                                    onSelected: (_) => AppTheme.setMode(value),
                                  ),
                                )
                                .toList(),
                      ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.public),
                title: const Text('Timezone'),
                subtitle: Text(
                  '${DateTime.now().timeZoneName} · follows this device',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: const Text('Scheduling assistant'),
                subtitle: const Text(
                  'Every proposal is reviewed before saving',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, '/billing'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (WidgetBridge.supported) ...[
          Card(
            child: SwitchListTile.adaptive(
              title: const Text('Show calendar details in Android widgets'),
              subtitle: const Text(
                'Calendar names and event titles will be visible on your home screen. '
                'The preview refreshes when the app syncs.',
              ),
              value: profile['widgetEventDetails'] == true,
              onChanged: (value) async {
                try {
                  await widget.store.preference('widgetEventDetails', value);
                } catch (e) {
                  if (context.mounted) showWorkspaceError(context, e);
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _pinWidget('calendar'),
                icon: const Icon(Icons.calendar_month),
                label: const Text('Add calendar widget'),
              ),
              OutlinedButton.icon(
                onPressed: () => _pinWidget('capture'),
                icon: const Icon(Icons.mic_none),
                label: const Text('Add quick schedule widget'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Calendar: tap its name to switch calendars, use arrows to change months, '
            'or tap a day to open it. Resize taller for an agenda.\n'
            'Quick schedule: a 3 × 1 widget, resizable to 2 × 1 on supported launchers. '
            'Tap to type or use the microphone, then review and save in the app.',
          ),
          const SizedBox(height: 24),
        ],
        Text('PRIVATE ACCOUNT', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.mail_outline),
                title: const Text('Email'),
                subtitle: Text(profile['email']?.toString() ?? 'No email'),
              ),
              if ('${profile['phoneNumber'] ?? ''}'.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: const Text('Phone'),
                  subtitle: Text('${profile['phoneNumber']}'),
                ),
              ListTile(
                leading: const Icon(Icons.help_outline),
                title: const Text('Help'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, '/help'),
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Sign out'),
                onTap: () async {
                  try {
                    await AuthService().logout();
                    if (context.mounted)
                      Navigator.of(
                        context,
                      ).pushNamedAndRemoveUntil('/login', (_) => false);
                  } catch (e) {
                    if (context.mounted) showWorkspaceError(context, e);
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
