import 'dart:async';
import 'dart:math' as math;
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:calendar/widgets/workspace_event_editor.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum ScheduleView { day, week, month, year, agenda }

class WorkspaceCalendarView extends StatefulWidget {
  final WorkspaceStore store;
  final VoidCallback onCreateCalendar;
  final String? initialCalendarId;
  final DateTime? initialDate;
  const WorkspaceCalendarView({
    super.key,
    required this.store,
    required this.onCreateCalendar,
    this.initialCalendarId,
    this.initialDate,
  });
  @override
  State<WorkspaceCalendarView> createState() => _WorkspaceCalendarViewState();
}

class _WorkspaceCalendarViewState extends State<WorkspaceCalendarView> {
  DateTime _selected = DateUtils.dateOnly(DateTime.now());
  ScheduleView _view = ScheduleView.month;
  final Set<String> _excluded = {};
  String _query = '';
  bool _searching = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _selected = DateUtils.dateOnly(widget.initialDate ?? DateTime.now());
    final calendarId = widget.initialCalendarId;
    if (calendarId != null &&
        _visibleCalendars.any((calendar) => calendar.id == calendarId)) {
      _excluded.addAll(
        _visibleCalendars.where((c) => c.id != calendarId).map((c) => c.id),
      );
    }
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  List<WorkspaceCalendar> get _visibleCalendars {
    final hidden = widget.store.profile['hiddenCalendars'] as List? ?? [];
    return widget.store.calendars
        .where((c) => !hidden.contains(c.id) && c.data['archived'] != true)
        .toList();
  }

  List<Event> get _events {
    final ids =
        _visibleCalendars
            .where((c) => !_excluded.contains(c.id))
            .map((c) => c.id)
            .toSet();
    return widget.store.events
        .where(
          (e) =>
              ids.contains(e.schedulerID) &&
              ('${e.title} ${e.comment} ${e.location}').toLowerCase().contains(
                _query.toLowerCase(),
              ),
        )
        .toList();
  }

  List<Event> _onDay(DateTime day) =>
      _events
          .where(
            (e) =>
                e.date.isBefore(DateTime(day.year, day.month, day.day + 1)) &&
                e.displayEnd.isAfter(DateUtils.dateOnly(day)),
          )
          .toList();
  Color _color(Event event) =>
      widget.store.calendars
          .where((c) => c.id == event.schedulerID)
          .firstOrNull
          ?.color ??
      Theme.of(context).colorScheme.primary;

  void _move(int direction) => setState(() {
    switch (_view) {
      case ScheduleView.month:
        _selected = DateTime(_selected.year, _selected.month + direction, 1);
      case ScheduleView.year:
        _selected = DateTime(_selected.year + direction, _selected.month, 1);
      case ScheduleView.week:
        _selected = DateTime(
          _selected.year,
          _selected.month,
          _selected.day + 7 * direction,
        );
      case ScheduleView.day:
      case ScheduleView.agenda:
        _selected = DateTime(
          _selected.year,
          _selected.month,
          _selected.day + direction,
        );
    }
  });

  void _add([DateTime? date]) {
    final writable =
        _visibleCalendars
            .where(
              (c) =>
                  !_excluded.contains(c.id) &&
                  c
                      .access(widget.store.uid)
                      .allows(CalendarAbility.createEvents),
            )
            .toList();
    if (writable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Select a calendar you can edit, or create your own calendar.',
          ),
        ),
      );
      return;
    }
    final preferred = widget.store.profile['defaultCalendar'];
    final calendar =
        writable.where((c) => c.id == preferred).firstOrNull ?? writable.first;
    openEventEditor(
      context,
      widget.store,
      date: date ?? DateTime(_selected.year, _selected.month, _selected.day, 9),
      calendarId: calendar.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.store.calendars.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.calendar_month_outlined,
            title: 'Make room for what matters',
            message:
                'Create your first calendar for yourself, your family or your team.',
            action: FilledButton.icon(
              onPressed: widget.onCreateCalendar,
              icon: const Icon(Icons.add),
              label: const Text('Create a calendar'),
            ),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1050;
        return SingleChildScrollView(
          padding: EdgeInsets.all(constraints.maxWidth < 600 ? 16 : 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(
                title: 'Your time, together.',
                subtitle: DateFormat(
                  'EEEE, MMMM d, yyyy',
                ).format(DateTime.now()),
                action: FilledButton.icon(
                  onPressed: () => _add(),
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(constraints.maxWidth < 500 ? 'New' : 'New event'),
                ),
              ),
              _calendarFilters(),
              const SizedBox(height: 24),
              _toolbar(constraints.maxWidth),
              if (_searching) ...[
                const SizedBox(height: 16),
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search event titles, locations and notes',
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: GestureDetector(
                      onHorizontalDragEnd: (details) {
                        if (details.primaryVelocity!.abs() > 200) {
                          _move(details.primaryVelocity! < 0 ? 1 : -1);
                        }
                      },
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.all(
                            constraints.maxWidth < 600 ? 8 : 16,
                          ),
                          child:
                              _query.isNotEmpty
                                  ? _searchResults()
                                  : switch (_view) {
                                    ScheduleView.month => _monthGrid(),
                                    ScheduleView.year => _yearGrid(),
                                    ScheduleView.day => _timeGrid(false),
                                    ScheduleView.week => _timeGrid(true),
                                    ScheduleView.agenda => _agenda(),
                                  },
                        ),
                      ),
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 24),
                    SizedBox(width: 280, child: _dayAgenda()),
                  ],
                ],
              ),
              if (!wide && _view != ScheduleView.agenda && _query.isEmpty) ...[
                const SizedBox(height: 24),
                _dayAgenda(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _calendarFilters() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      FilterChip(
        label: const Text('All calendars'),
        selected: _excluded.isEmpty,
        onSelected: (_) => setState(() => _excluded.clear()),
      ),
      for (final calendar in _visibleCalendars)
        FilterChip(
          avatar: Icon(Icons.circle, size: 10, color: calendar.color),
          label: Text(calendar.name),
          selected: !_excluded.contains(calendar.id),
          onSelected:
              (selected) => setState(() {
                if (selected) {
                  _excluded.remove(calendar.id);
                } else {
                  _excluded.add(calendar.id);
                }
              }),
        ),
      if (_visibleCalendars.isEmpty)
        const Text('All calendars are hidden. Show one from Calendars.'),
    ],
  );

  Widget _toolbar(double width) {
    final navigation = Row(
      children: [
        Expanded(
          child: Text(
            _view == ScheduleView.year
                ? '${_selected.year}'
                : DateFormat('MMMM yyyy').format(_selected),
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Previous ${_view.name}',
          onPressed: () => _move(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Next ${_view.name}',
          onPressed: () => _move(1),
          icon: const Icon(Icons.chevron_right),
        ),
        OutlinedButton(
          onPressed:
              () => setState(
                () => _selected = DateUtils.dateOnly(DateTime.now()),
              ),
          child: const Text('Today'),
        ),
        IconButton(
          tooltip: _searching ? 'Close search' : 'Search events',
          onPressed:
              () => setState(() {
                _searching = !_searching;
                _query = '';
              }),
          icon: Icon(_searching ? Icons.close : Icons.search),
        ),
      ],
    );
    final views = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SegmentedButton<ScheduleView>(
        showSelectedIcon: false,
        segments:
            ScheduleView.values
                .map(
                  (view) => ButtonSegment(
                    value: view,
                    label: Text(toBeginningOfSentenceCase(view.name)),
                  ),
                )
                .toList(),
        selected: {_view},
        onSelectionChanged: (value) => setState(() => _view = value.first),
        style: const ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(48, 48)),
          visualDensity: VisualDensity.standard,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [navigation, const SizedBox(height: 16), views],
    );
  }

  Widget _monthGrid() {
    final first = DateTime(_selected.year, _selected.month, 1);
    final beginning = first.subtract(Duration(days: first.weekday - 1));
    final weeks =
        ((first.weekday -
                    1 +
                    DateUtils.getDaysInMonth(first.year, first.month)) /
                7)
            .ceil();
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 540;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final cellHeight = (compact ? 84.0 : 120.0) * math.min(scale, 1.7);
        return Column(
          children: [
            Row(
              children: [
                for (final label in [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun',
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        compact ? label.substring(0, 1) : label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            for (var week = 0; week < weeks; week++)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var weekday = 0; weekday < 7; weekday++)
                    Expanded(
                      child: _monthCell(
                        DateTime(
                          beginning.year,
                          beginning.month,
                          beginning.day + week * 7 + weekday,
                        ),
                        compact,
                        cellHeight,
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _monthCell(DateTime day, bool compact, double height) {
    final selected = DateUtils.isSameDay(day, _selected);
    final today = DateUtils.isSameDay(day, DateTime.now());
    final outside = day.month != _selected.month;
    final events = _onDay(day);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '${DateFormat.yMMMMEEEEd().format(day)}, ${events.length} events',
      selected: selected,
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _selected = day),
          onLongPress: () => _add(DateTime(day.year, day.month, day.day, 9)),
          child: Container(
            height: height,
            padding: EdgeInsets.all(compact ? 3 : 6),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: .6),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  alignment: Alignment.center,
                  width: 32,
                  decoration: BoxDecoration(
                    color: today ? scheme.primary : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${day.day}',
                    style: TextStyle(
                      color:
                          today
                              ? scheme.onPrimary
                              : outside
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                      fontWeight:
                          today || selected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                if (compact && events.isNotEmpty)
                  Wrap(
                    spacing: 3,
                    runSpacing: 3,
                    children:
                        events
                            .take(3)
                            .map(
                              (e) => Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: _color(e),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            )
                            .toList(),
                  ),
                if (!compact)
                  for (final event in events.take(2))
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 3),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _color(event).withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        event.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: scheme.onSurface),
                      ),
                    ),
                if (events.length > (compact ? 0 : 2))
                  Text(
                    compact ? '${events.length}' : '+${events.length - 2} more',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayAgenda() {
    final events = _onDay(_selected);
    final conflicts =
        events
            .where(
              (e) => events.any((other) => other != e && e.overlaps(other)),
            )
            .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat('EEEE, MMM d').format(_selected),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              '${events.length} events',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (events.isEmpty)
          Card(
            child: EmptyState(
              icon: Icons.wb_sunny_outlined,
              title: 'A little breathing room',
              message: 'There are no events in your selected calendars.',
              action: TextButton.icon(
                onPressed: () => _add(),
                icon: const Icon(Icons.add),
                label: const Text('Plan something'),
              ),
            ),
          ),
        for (final event in events) _eventTile(event),
        if (conflicts > 0)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: FeedbackBanner(
              message:
                  '$conflicts events overlap. Open an event to adjust its time.',
            ),
          ),
        if (events.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'FREE TIME · 09:00–18:00',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 8),
          Text(
            _freeTime(events),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  String _freeTime(List<Event> events) {
    if (events.any((event) => event.endDate == null)) {
      return 'Some older events have no end time. Add durations to calculate free time.';
    }
    var cursor = DateTime(_selected.year, _selected.month, _selected.day, 9);
    final limit = DateTime(_selected.year, _selected.month, _selected.day, 18);
    final gaps = <String>[];
    final format = DateFormat.Hm();
    for (final event in events) {
      if (event.date.isAfter(cursor)) {
        final end = event.date.isBefore(limit) ? event.date : limit;
        if (end.difference(cursor).inMinutes >= 30) {
          gaps.add('${format.format(cursor)}–${format.format(end)}');
        }
      }
      if (event.displayEnd.isAfter(cursor)) cursor = event.displayEnd;
      if (!cursor.isBefore(limit)) break;
    }
    if (limit.difference(cursor).inMinutes >= 30) {
      gaps.add('${format.format(cursor)}–${format.format(limit)}');
    }
    return gaps.isEmpty ? 'No gaps of 30 minutes or more.' : gaps.join('  ·  ');
  }

  Widget _eventTile(Event event) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openEventEditor(context, widget.store, event: event),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 48,
                decoration: BoxDecoration(
                  color: _color(event),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${event.allDay ? 'All day' : DateFormat.Hm().format(event.date)}'
                      '${event.endDate != null && !event.allDay ? ' – ${DateFormat.Hm().format(event.endDate!)}' : ''}'
                      ' · ${widget.store.calendars.where((c) => c.id == event.schedulerID).firstOrNull?.name ?? event.calendarName}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (event.location.isNotEmpty)
                      Text(
                        event.location,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _agenda() {
    final upcoming =
        _events
            .where((e) => !e.displayEnd.isBefore(_selected))
            .take(100)
            .toList();
    if (upcoming.isEmpty)
      return const EmptyState(
        icon: Icons.event_available,
        title: 'Nothing coming up',
        message: 'Your next events will appear here.',
      );
    DateTime? last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final event in upcoming) ...[
          if (!DateUtils.isSameDay(last, event.date))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                DateFormat('EEEE, MMMM d').format(last = event.date),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          _eventTile(event),
        ],
      ],
    );
  }

  Widget _searchResults() =>
      _events.isEmpty
          ? const EmptyState(
            icon: Icons.search_off,
            title: 'No matching events',
            message: 'Try another title, location or calendar filter.',
          )
          : Column(children: _events.take(100).map(_eventTile).toList());

  Widget _yearGrid() => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth < 550 ? 2 : 3;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (var month = 1; month <= 12; month++)
            SizedBox(
              width: (constraints.maxWidth - 16 * (columns - 1)) / columns,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap:
                    () => setState(() {
                      _selected = DateTime(_selected.year, month, 1);
                      _view = ScheduleView.month;
                    }),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: [
                      Text(
                        DateFormat.MMMM().format(
                          DateTime(_selected.year, month),
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      for (var row = 0; row < 6; row++)
                        Row(
                          children: [
                            for (var col = 0; col < 7; col++)
                              Expanded(
                                child: _miniDay(
                                  month,
                                  row * 7 +
                                      col -
                                      DateTime(
                                        _selected.year,
                                        month,
                                        1,
                                      ).weekday +
                                      2,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _miniDay(int month, int day) {
    if (day < 1 || day > DateUtils.getDaysInMonth(_selected.year, month)) {
      return const SizedBox(height: 24);
    }
    final date = DateTime(_selected.year, month, day);
    final today = DateUtils.isSameDay(date, DateTime.now());
    return Container(
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: today ? Theme.of(context).colorScheme.primaryContainer : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$day',
        style: TextStyle(
          fontSize: 10,
          fontWeight:
              _onDay(date).isNotEmpty ? FontWeight.w800 : FontWeight.w400,
        ),
      ),
    );
  }

  Widget _timeGrid(bool week) {
    final first =
        week
            ? _selected.subtract(Duration(days: _selected.weekday - 1))
            : _selected;
    final days = week ? 7 : 1;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width:
            week
                ? math.max(700, MediaQuery.sizeOf(context).width - 400)
                : math.max(
                  260,
                  math.min(MediaQuery.sizeOf(context).width - 96, 800),
                ),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 48),
                for (var i = 0; i < days; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        DateFormat('EEE d').format(
                          DateTime(first.year, first.month, first.day + i),
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: 560,
              child: SingleChildScrollView(
                child: SizedBox(
                  height: 24 * 64,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 48,
                        child: Column(
                          children: [
                            for (var hour = 0; hour < 24; hour++)
                              SizedBox(
                                height: 64,
                                child: Align(
                                  alignment: Alignment.topLeft,
                                  child: Text(
                                    '${hour.toString().padLeft(2, '0')}:00',
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      for (var i = 0; i < days; i++)
                        Expanded(
                          child: _timeColumn(
                            DateTime(first.year, first.month, first.day + i),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _timeColumn(DateTime day) {
    final events = _onDay(day);
    final now = DateTime.now();
    return LayoutBuilder(
      builder: (context, constraints) {
        // Allocate lanes within each connected overlap group.
        final positions = <Event, (int, int)>{};
        var group = <Event>[];
        DateTime? groupEnd;
        void place() {
          final ends = <DateTime>[];
          final lanes = <Event, int>{};
          for (final event in group) {
            var lane = ends.indexWhere((end) => !end.isAfter(event.date));
            if (lane < 0) {
              lane = ends.length;
              ends.add(event.displayEnd);
            } else {
              ends[lane] = event.displayEnd;
            }
            lanes[event] = lane;
          }
          for (final event in group) {
            positions[event] = (lanes[event]!, ends.length);
          }
        }

        for (final event in events) {
          if (groupEnd != null && !event.date.isBefore(groupEnd)) {
            place();
            group = [];
            groupEnd = null;
          }
          group.add(event);
          if (groupEnd == null || event.displayEnd.isAfter(groupEnd))
            groupEnd = event.displayEnd;
        }
        place();
        return Stack(
          children: [
            for (var hour = 0; hour < 24; hour++)
              Positioned(
                top: hour * 64,
                left: 0,
                right: 0,
                height: 64,
                child: InkWell(
                  onTap:
                      () => _add(DateTime(day.year, day.month, day.day, hour)),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        left: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            for (final event in events)
              Positioned(
                top: math.max(
                  0,
                  event.date.difference(day).inMinutes / 60 * 64,
                ),
                height: math.max(
                  48,
                  (math.min(1440, event.displayEnd.difference(day).inMinutes) -
                          math.max(0, event.date.difference(day).inMinutes)) /
                      60 *
                      64,
                ),
                left:
                    positions[event]!.$1 *
                        constraints.maxWidth /
                        positions[event]!.$2 +
                    2,
                width: constraints.maxWidth / positions[event]!.$2 - 4,
                child: Tooltip(
                  message:
                      '${event.title} · ${DateFormat.Hm().format(event.date)}',
                  child: Material(
                    color: Color.alphaBlend(
                      _color(event).withValues(alpha: .24),
                      Theme.of(context).colorScheme.surface,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap:
                          () => openEventEditor(
                            context,
                            widget.store,
                            event: event,
                          ),
                      child: ClipRect(
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            '${DateFormat.Hm().format(event.date)}\n${event.title}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (DateUtils.isSameDay(day, now))
              Positioned(
                top: (now.hour + now.minute / 60) * 64,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Container(
                    height: 2,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
