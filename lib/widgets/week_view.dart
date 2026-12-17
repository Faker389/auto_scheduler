import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/widgets/add_event_dialog.dart';
import 'package:calendar/widgets/edit_event_dialog.dart';
import 'package:calendar/database/db_actions.dart';
import 'dart:ui' as ui;

class WeekView extends StatefulWidget {
  final String calendarName;
  final String schedulerId;
  final Color lowPriorityColor;
  final Color mediumPriorityColor;
  final Color highPriorityColor;
  final bool canEdit;
  final Color themeColor;

  const WeekView({
    Key? key,
    required this.calendarName,
    required this.schedulerId,
    this.lowPriorityColor = Colors.green,
    this.themeColor = const Color(0xFF6C63FF),
    this.mediumPriorityColor = Colors.orange,
    this.highPriorityColor = Colors.red,
    this.canEdit = false,
  }) : super(key: key);

  @override
  State<WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends State<WeekView> {
  late DateTime _selectedDate;
  late DateTime _focusedDate;
  late List<DateTime> _weekDays;

  final DbActions _dbActions = DbActions();
  Map<DateTime, List<Event>> _events = {};
  final Set<String> _expandedEvents = {};

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _focusedDate = DateTime.now();
    _calculateWeekDays();
    _loadEvents(widget.schedulerId);
  }

  @override
  void didUpdateWidget(WeekView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.schedulerId != widget.schedulerId) {
      _loadEvents(widget.schedulerId);
    }
  }

  void _calculateWeekDays() {
    // Find the first day of the week (Sunday)
    final firstDayOfWeek = _focusedDate.subtract(
      Duration(days: _focusedDate.weekday % 7),
    );
    _weekDays = List.generate(
      7,
      (index) => firstDayOfWeek.add(Duration(days: index)),
    );
  }

  Future<void> _loadEvents(String schedulerID) async {
    setState(() {
      _events = {};
    });

    try {
      final eventsSnapshot =
          await _dbActions.firestore
              .collection('schedulers')
              .doc(schedulerID)
              .collection('events')
              .get();

      Map<DateTime, List<Event>> newEvents = {};

      for (var doc in eventsSnapshot.docs) {
        final data = doc.data();

        // Parse date and time from strings
        final event = Event.fromFirestoreData(
          id: doc.id,
          data: data,
          schedulerID: schedulerID,
          calendarName: widget.calendarName,
        );

        if (event != null) {
          final eventDate = event.date;
          final dateKey = DateTime(
            eventDate.year,
            eventDate.month,
            eventDate.day,
          );
          if (newEvents[dateKey] == null) {
            newEvents[dateKey] = [];
          }
          newEvents[dateKey]!.add(event);
        }
      }

      setState(() {
        _events = newEvents;
      });
    } catch (e) {
      print('Error loading events: $e');
    }
  }

  void _onDaySelected(DateTime selectedDay) {
    setState(() {
      _selectedDate = selectedDay;
    });
  }

  void _onDayDoubleTap(DateTime selectedDay) {
    _showAddEventDialog(selectedDay);
  }

  void _previousWeek() {
    setState(() {
      _focusedDate = _focusedDate.subtract(const Duration(days: 7));
      _calculateWeekDays();
    });
  }

  void _nextWeek() {
    setState(() {
      _focusedDate = _focusedDate.add(const Duration(days: 7));
      _calculateWeekDays();
    });
  }

  void _showAddEventDialog(DateTime day) {
    if (!widget.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You don\'t have permission to add events to this calendar',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder:
          (context) => AddEventDialog(
            schedulerId: widget.schedulerId,
            selectedDate: day,
            calendarName: widget.calendarName,
            onEventAdded: (event) {
              setState(() {
                final eventDate = DateTime(
                  event.date.year,
                  event.date.month,
                  event.date.day,
                );

                if (_events[eventDate] == null) {
                  _events[eventDate] = [];
                }

                _events[eventDate]!.add(event);
              });
            },
          ),
    );
  }

  void _showEditEventDialog(Event event) {
    if (!widget.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You don\'t have permission to edit events in this calendar',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder:
          (context) => EditEventDialog(
            schedulerId: widget.schedulerId,
            event: event,
            onEventUpdated: (updatedEvent) {
              setState(() {
                final oldEventDate = DateTime(
                  event.date.year,
                  event.date.month,
                  event.date.day,
                );

                final newEventDate = DateTime(
                  updatedEvent.date.year,
                  updatedEvent.date.month,
                  updatedEvent.date.day,
                );

                if (_isSameDay(oldEventDate, newEventDate)) {
                  final eventList = _events[oldEventDate]!;
                  final index = eventList.indexWhere((e) => e.id == event.id);
                  if (index != -1) {
                    eventList[index] = updatedEvent;
                  }
                } else {
                  _events[oldEventDate]?.removeWhere((e) => e.id == event.id);

                  if (_events[oldEventDate]?.isEmpty ?? false) {
                    _events.remove(oldEventDate);
                  }

                  if (_events[newEventDate] == null) {
                    _events[newEventDate] = [];
                  }
                  _events[newEventDate]!.add(updatedEvent);
                }
              });
            },
          ),
    );
  }

  void _deleteEvent(Event event) {
    if (!widget.canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You don\'t have permission to delete events in this calendar',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Delete Event'),
            content: Text('Are you sure you want to delete "${event.title}"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(dialogContext);

                  try {
                    await _dbActions.deleteEvent(widget.schedulerId, event.id);
                    if (!mounted) return;

                    setState(() {
                      final eventDate = DateTime(
                        event.date.year,
                        event.date.month,
                        event.date.day,
                      );

                      _events[eventDate]?.removeWhere((e) => e.id == event.id);

                      if (_events[eventDate]?.isEmpty ?? false) {
                        _events.remove(eventDate);
                      }
                    });

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Event "${event.title}" deleted')),
                    );
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Failed to delete the event. Please try again.',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Week navigation
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back_ios, color: widget.themeColor),
                onPressed: _previousWeek,
              ),
              Text(
                'Week of ${DateFormat('MMM d').format(_weekDays.first)} - ${DateFormat('MMM d').format(_weekDays.last)}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: widget.themeColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                icon: Icon(Icons.arrow_forward_ios, color: widget.themeColor),
                onPressed: _nextWeek,
              ),
            ],
          ),
        ),

        // Days of week header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: const [
              Text('Sun'),
              Text('Mon'),
              Text('Tue'),
              Text('Wed'),
              Text('Thu'),
              Text('Fri'),
              Text('Sat'),
            ],
          ),
        ),

        // Week days
        Container(
          height: 80,
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children:
                _weekDays.map((day) {
                  final isToday = _isToday(day);
                  final isSelected = _isSameDay(day, _selectedDate);
                  final hasEvents =
                      _events[DateTime(day.year, day.month, day.day)]
                          ?.isNotEmpty ??
                      false;

                  return GestureDetector(
                    onTap: () => _onDaySelected(day),
                    onDoubleTap: () => _onDayDoubleTap(day),
                    child: Container(
                      width: 40,
                      decoration: BoxDecoration(
                        color:
                            isSelected
                                ? widget.themeColor.withOpacity(0.3)
                                : Colors.transparent,
                        border: Border.all(
                          color:
                              isToday
                                  ? widget.themeColor
                                  : Theme.of(context).dividerColor,
                          width: isToday ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            DateFormat('E').format(day).substring(0, 1),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  isToday ? FontWeight.bold : FontWeight.normal,
                              color: isToday ? widget.themeColor : null,
                            ),
                          ),
                          Text(
                            '${day.day}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight:
                                  isToday ? FontWeight.bold : FontWeight.normal,
                              color: isToday ? widget.themeColor : null,
                            ),
                          ),
                          if (hasEvents)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _getEventColor(
                                  _events[DateTime(
                                        day.year,
                                        day.month,
                                        day.day,
                                      )]![0]
                                      .importanceLevel,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
          ),
        ),

        // Events for selected day
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              border: Border(
                top: BorderSide(
                  color: widget.themeColor.withOpacity(0.3),
                  width: 2,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Events for ${DateFormat('MMMM d, yyyy').format(_selectedDate)}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: widget.themeColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(children: _buildEventsList()),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildEventsList() {
    final eventsForDay =
        _events[DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
        )] ??
        [];

    final filteredEvents = eventsForDay;

    if (filteredEvents.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Center(
            child: Text(
              'No events for this day',
              style: TextStyle(color: widget.themeColor.withOpacity(0.7)),
            ),
          ),
        ),
      ];
    }

    return filteredEvents.map((event) {
      final isExpanded = _expandedEvents.contains(event.id);

      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(
            color: _getEventColor(event.importanceLevel).withOpacity(0.5),
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: _getEventColor(event.importanceLevel).withOpacity(0.1),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Main event content
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Color indicator and event details
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _getEventColor(event.importanceLevel),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Event title and time
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            DateFormat('h:mm a').format(event.date),
                            style: TextStyle(
                              color:
                                  Theme.of(context).textTheme.bodySmall?.color,
                            ),
                          ),
                          if (event.comment.isNotEmpty)
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final availableWidth =
                                    constraints.maxWidth - 120;

                                final textPainter = TextPainter(
                                  text: TextSpan(
                                    text: event.comment,
                                    style: TextStyle(
                                      color:
                                          Theme.of(
                                            context,
                                          ).textTheme.bodySmall?.color,
                                    ),
                                  ),
                                  maxLines: isExpanded ? null : 1,
                                  textDirection: ui.TextDirection.ltr,
                                );

                                textPainter.layout(maxWidth: availableWidth);

                                final willOverflow =
                                    textPainter.didExceedMaxLines;

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      event.comment,
                                      style: TextStyle(
                                        color:
                                            Theme.of(
                                              context,
                                            ).textTheme.bodySmall?.color,
                                      ),
                                      maxLines: isExpanded ? null : 1,
                                      overflow:
                                          isExpanded
                                              ? TextOverflow.visible
                                              : TextOverflow.ellipsis,
                                    ),
                                    if (willOverflow)
                                      GestureDetector(
                                        onTap: () {
                                          setState(() {
                                            if (isExpanded) {
                                              _expandedEvents.remove(event.id);
                                            } else {
                                              _expandedEvents.add(event.id);
                                            }
                                          });
                                        },
                                        child: Text(
                                          isExpanded ? 'Hide' : 'Expand',
                                          style: TextStyle(
                                            color: widget.themeColor,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Notification bell in top right
            Positioned(
              top: 0,
              right: 0,
              child:
                  event.reminderMinutes > 0
                      ? const Icon(
                        Icons.notifications,
                        size: 18,
                        color: Colors.amber,
                      )
                      : const SizedBox.shrink(),
            ),

            // Edit and Delete buttons at the bottom right, side by side
            Positioned(
              bottom: 0,
              right: 0,
              child: Row(
                children: [
                  // Edit button
                  TextButton.icon(
                    icon: Icon(Icons.edit, size: 18, color: widget.themeColor),
                    label: Text(
                      'Edit',
                      style: TextStyle(fontSize: 14, color: widget.themeColor),
                    ),
                    onPressed: () => _showEditEventDialog(event),
                    style: TextButton.styleFrom(
                      foregroundColor: widget.themeColor,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 0,
                      ),
                      minimumSize: const Size(0, 24),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),

                  // Delete button
                  TextButton.icon(
                    icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                    label: const Text('Delete', style: TextStyle(fontSize: 14)),
                    onPressed: () => _deleteEvent(event),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 0,
                      ),
                      minimumSize: const Size(0, 24),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Color _getEventColor(ImportanceLevel level) {
    switch (level) {
      case ImportanceLevel.high:
        return widget.highPriorityColor;
      case ImportanceLevel.medium:
        return widget.mediumPriorityColor;
      case ImportanceLevel.low:
        return widget.lowPriorityColor;
    }
  }
}
