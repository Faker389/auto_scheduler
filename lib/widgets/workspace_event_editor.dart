import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

Future<bool?> openEventEditor(
  BuildContext context,
  WorkspaceStore store, {
  Event? event,
  DateTime? date,
  DateTime? end,
  String? calendarId,
  String? title,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder:
      (_) => WorkspaceEventEditor(
        store: store,
        event: event,
        date: date,
        end: end,
        calendarId: calendarId,
        title: title,
      ),
);

class WorkspaceEventEditor extends StatefulWidget {
  final WorkspaceStore store;
  final Event? event;
  final DateTime? date;
  final DateTime? end;
  final String? calendarId;
  final String? title;
  const WorkspaceEventEditor({
    super.key,
    required this.store,
    this.event,
    this.date,
    this.end,
    this.calendarId,
    this.title,
  });
  @override
  State<WorkspaceEventEditor> createState() => _WorkspaceEventEditorState();
}

class _WorkspaceEventEditorState extends State<WorkspaceEventEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _location;
  late final String _id;
  late String _calendarId;
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late int _reminder;
  late ImportanceLevel _priority;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_refreshAccess);
    final event = widget.event;
    _id = event?.id ?? const Uuid().v4();
    _title = TextEditingController(text: event?.title ?? widget.title);
    _notes = TextEditingController(text: event?.comment);
    _location = TextEditingController(text: event?.location);
    _calendarId =
        event?.schedulerID ??
        widget.calendarId ??
        widget.store.calendars
            .where(
              (c) => c
                  .access(widget.store.uid)
                  .allows(CalendarAbility.createEvents),
            )
            .firstOrNull
            ?.id ??
        '';
    final date = widget.date ?? DateTime.now();
    _start =
        event?.date ??
        DateTime(date.year, date.month, date.day, date.hour, date.minute);
    _end = event?.endDate ?? widget.end ?? _start.add(const Duration(hours: 1));
    _allDay = event?.allDay ?? false;
    _reminder = event?.reminderMinutes ?? 0;
    _priority = event?.importanceLevel ?? ImportanceLevel.medium;
  }

  void _refreshAccess() {
    if (mounted) setState(() {});
  }

  bool get _canEdit {
    final access = widget.store.calendars
        .where((c) => c.id == _calendarId)
        .firstOrNull
        ?.access(widget.store.uid);
    return widget.event == null
        ? access?.allows(CalendarAbility.createEvents) == true
        : access?.canEdit(widget.event!.createdBy, widget.store.uid) == true;
  }

  Future<void> _pickDate(bool end) async {
    final value = end ? _end : _start;
    final date = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date == null || !mounted) return;
    TimeOfDay? time;
    if (!_allDay) {
      time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(value),
      );
      if (time == null || !mounted) return;
    }
    setState(() {
      final next = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? 0,
        time?.minute ?? 0,
      );
      if (end) {
        _end = next;
      } else {
        final duration = _end.difference(_start);
        _start = next;
        _end = next.add(duration);
      }
    });
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (!_end.isAfter(_start)) {
      setState(() => _error = 'End must be after start.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.saveEvent(
        calendarId: _calendarId,
        id: _id,
        title: _title.text,
        start: _start,
        end: _end,
        notes: _notes.text,
        location: _location.text,
        allDay: _allDay,
        reminder: _reminder,
        priority: _priority,
        original: widget.event,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final store = widget.store;
      final created = Event(
        id: _id,
        title: _title.text.trim(),
        date: _start,
        endDate: _end,
        schedulerID: _calendarId,
        calendarName: '',
        createdBy: store.uid,
        revision: 1,
      );
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Event saved'),
          action:
              widget.event == null
                  ? SnackBarAction(
                    label: 'Undo',
                    onPressed: () async {
                      try {
                        await store.deleteEvent(created);
                        if (messenger.mounted)
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Event creation undone'),
                            ),
                          );
                      } catch (_) {
                        if (messenger.mounted)
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not undo. The event or your permissions may have changed.',
                              ),
                            ),
                          );
                      }
                    },
                  )
                  : null,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            error is StateError
                ? error.message
                : 'Could not save. Reconnect and check your calendar access, then retry.';
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete this event?'),
            content: Text(
              '“${widget.event!.title}” will be removed for everyone in this calendar.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep event'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.store.deleteEvent(widget.event!);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showWorkspaceError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final calendars =
        widget.store.calendars
            .where(
              (c) =>
                  c.id == _calendarId ||
                  c
                      .access(widget.store.uid)
                      .allows(CalendarAbility.createEvents),
            )
            .toList();
    final conflicts =
        widget.store.events
            .where(
              (e) =>
                  !(e.id == _id && e.schedulerID == _calendarId) &&
                  e.date.isBefore(_end) &&
                  e.displayEnd.isAfter(_start),
            )
            .toList();
    final format = DateFormat(_allDay ? 'EEE, MMM d' : 'EEE, MMM d · HH:mm');
    final access = calendars
        .where((c) => c.id == _calendarId)
        .firstOrNull
        ?.access(widget.store.uid);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Row(
          children: [
            Expanded(
              child: Text(
                widget.event == null
                    ? 'New event'
                    : _canEdit
                    ? 'Edit event'
                    : 'Event details',
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: _saving ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    FeedbackBanner(message: _error!),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _title,
                    readOnly: !_canEdit || _saving,
                    autofocus: widget.event == null,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Event title',
                      hintText: 'What’s on your calendar?',
                    ),
                    validator:
                        (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Enter an event title'
                                : null,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value:
                        calendars.any((c) => c.id == _calendarId)
                            ? _calendarId
                            : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Calendar'),
                    items:
                        calendars
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(c.name),
                              ),
                            )
                            .toList(),
                    onChanged:
                        widget.event != null || _saving
                            ? null
                            : (value) => setState(() => _calendarId = value!),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('All day'),
                    value: _allDay,
                    onChanged:
                        !_canEdit || _saving
                            ? null
                            : (value) => setState(() {
                              _allDay = value;
                              if (value) {
                                _start = DateTime(
                                  _start.year,
                                  _start.month,
                                  _start.day,
                                );
                                _end = DateTime(
                                  _start.year,
                                  _start.month,
                                  _start.day + 1,
                                );
                              }
                            }),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: const Text('Starts'),
                    subtitle: Text(format.format(_start)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: !_canEdit || _saving ? null : () => _pickDate(false),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timelapse),
                    title: Text(_allDay ? 'Ends (exclusive)' : 'Ends'),
                    subtitle: Text(format.format(_end)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: !_canEdit || _saving ? null : () => _pickDate(true),
                  ),
                  Text(
                    'Times shown in ${_start.timeZoneName} (device timezone)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (widget.event?.endDate == null && widget.event != null)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'This older event has no duration. Review the end time before saving.',
                      ),
                    ),
                  if (conflicts.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    FeedbackBanner(
                      message:
                          '${conflicts.length} overlapping event${conflicts.length == 1 ? '' : 's'}: '
                          '${conflicts.take(3).map((e) => e.title).join(', ')}',
                    ),
                  ],
                  const SizedBox(height: 16),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('More options'),
                    subtitle: const Text(
                      'Location, notes, priority and reminder',
                    ),
                    children: [
                      TextFormField(
                        controller: _location,
                        readOnly: !_canEdit || _saving,
                        decoration: const InputDecoration(
                          labelText: 'Location',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _notes,
                        readOnly: !_canEdit || _saving,
                        minLines: 2,
                        maxLines: 6,
                        decoration: const InputDecoration(labelText: 'Notes'),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<ImportanceLevel>(
                        value: _priority,
                        decoration: const InputDecoration(
                          labelText: 'Priority',
                        ),
                        items:
                            ImportanceLevel.values
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(p.name),
                                  ),
                                )
                                .toList(),
                        onChanged:
                            !_canEdit || _saving
                                ? null
                                : (p) => setState(() => _priority = p!),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        value: _reminder,
                        decoration: const InputDecoration(
                          labelText: 'Reminder preference',
                        ),
                        items:
                            {0, 5, 15, 30, 60, 1440, _reminder}
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m,
                                    child: Text(
                                      m == 0 ? 'None' : '$m minutes before',
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged:
                            !_canEdit || _saving
                                ? null
                                : (v) => setState(() => _reminder = v!),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Stored with your event. Background notification delivery is not configured in this build.',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          if (widget.event != null &&
              access?.canDelete(widget.event!.createdBy, widget.store.uid) ==
                  true)
            TextButton(
              onPressed: _saving ? null : _delete,
              child: Text(
                'Delete',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          if (_canEdit)
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon:
                  _saving
                      ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.check, size: 18),
              label: Text(_saving ? 'Saving…' : 'Save event'),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    widget.store.removeListener(_refreshAccess);
    _title.dispose();
    _notes.dispose();
    _location.dispose();
    super.dispose();
  }
}
