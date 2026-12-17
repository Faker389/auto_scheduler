import 'package:calendar/models/event.dart';
import 'package:calendar/widgets/add_event_dialog.dart';
import 'package:calendar/widgets/edit_event_dialog.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/auth/user_Logged_data.dart';

class CalendarView extends StatefulWidget {
  final String calendarName;
  final String schedulerId;
  final Color lowPriorityColor;
  final Color mediumPriorityColor;
  final Color highPriorityColor;
  final Color themeColor;

  const CalendarView({
    Key? key,
    required this.calendarName,
    required this.schedulerId,
    this.lowPriorityColor = Colors.green,
    this.mediumPriorityColor = Colors.orange,
    this.themeColor = const Color(0xFF6C63FF),
    this.highPriorityColor = Colors.red,
  }) : super(key: key);

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  late DateTime _selectedDate;
  late DateTime _focusedDate;
  final DbActions _dbActions = DbActions();
  final HiveService _hiveService = HiveService();
  Map<DateTime, List<Event>> _events = {};
  // Track expanded state of events
  final Set<String> _expandedEvents = {};

  // Permission variables
  bool _isOwner = false;
  bool _hasTaskPermission = false;
  bool _permissionsLoaded = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _focusedDate = DateTime.now();
    _loadEvents(widget.schedulerId);
    _checkPermissions();
  }

  @override
  void didUpdateWidget(CalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.calendarName != widget.calendarName ||
        oldWidget.schedulerId != widget.schedulerId) {
      _loadEvents(widget.schedulerId);
      _checkPermissions();
    }
  }

  // Add this method to check user permissions
  Future<void> _checkPermissions() async {
    final currentUserId = _hiveService.getUserUuid();

    try {
      // Get calendar data to check permissions
      final calendarData = await _dbActions.getCalendarById(widget.schedulerId);

      if (calendarData != null) {
        final ownerId =
            (calendarData['ownerId'] ?? calendarData['ownerID']) as String?;
        final taskPermission =
            calendarData['taskPermission'] as List<dynamic>? ?? [];

        setState(() {
          _isOwner = ownerId == currentUserId;
          _hasTaskPermission = taskPermission.contains(currentUserId);
          _permissionsLoaded = true;
        });
      } else {
        setState(() {
          _isOwner = false;
          _hasTaskPermission = false;
          _permissionsLoaded = true;
        });
      }
    } catch (e) {
      print('Error checking permissions: $e');
      setState(() {
        _isOwner = false;
        _hasTaskPermission = false;
        _permissionsLoaded = true;
      });
    }
  }

  Future<void> _loadEvents(String schedulerID) async {
    // Clear previous events
    setState(() {
      _events = {};
    });

    final eventsSnapshot =
        await _dbActions.firestore
            .collection('schedulers')
            .doc(schedulerID)
            .collection('events')
            .get();
    Map<DateTime, List<Event>> newEvents = {};

    for (var doc in eventsSnapshot.docs) {
      final data = doc.data();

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
  }

  void _onDaySelected(DateTime selectedDay) {
    setState(() {
      _selectedDate = selectedDay;
    });
  }

  void _onDayDoubleTap(DateTime selectedDay) {
    // Only show event creation dialog if user has permission
    if (_isOwner || _hasTaskPermission) {
      _showAddEventDialog(selectedDay);
    } else {
      // Show permission denied message
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You don\'t have permission to add events to this calendar',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _previousMonth() {
    setState(() {
      _focusedDate = DateTime(_focusedDate.year, _focusedDate.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _focusedDate = DateTime(_focusedDate.year, _focusedDate.month + 1, 1);
    });
  }

  void _showAddEventDialog(DateTime day) {
    if (!_isOwner && !_hasTaskPermission) {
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
    // Only allow editing if user has permission
    if (!_isOwner && !_hasTaskPermission) {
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
                // Find the event in the events map and update it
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

                // If the date hasn't changed, just update the event in place
                if (_isSameDay(oldEventDate, newEventDate)) {
                  final eventList = _events[oldEventDate]!;
                  final index = eventList.indexWhere((e) => e.id == event.id);
                  if (index != -1) {
                    eventList[index] = updatedEvent;
                  }
                } else {
                  // If the date has changed, remove from old date and add to new date
                  _events[oldEventDate]?.removeWhere((e) => e.id == event.id);

                  // Clean up empty lists
                  if (_events[oldEventDate]?.isEmpty ?? false) {
                    _events.remove(oldEventDate);
                  }

                  // Add to new date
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
    // Only allow deletion if user has permission
    if (!_isOwner && !_hasTaskPermission) {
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
        // Permission indicator
        if (_permissionsLoaded)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 4.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        _isOwner
                            ? widget.themeColor.withOpacity(0.2)
                            : _hasTaskPermission
                            ? Colors.green.withOpacity(0.2)
                            : Colors.grey.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _isOwner
                        ? "Owner"
                        : _hasTaskPermission
                        ? "Can Edit"
                        : "View Only",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color:
                          _isOwner
                              ? widget.themeColor
                              : _hasTaskPermission
                              ? Colors.green
                              : Colors.grey,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Month navigation
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back_ios, color: widget.themeColor),
                onPressed: _previousMonth,
              ),
              Text(
                DateFormat('MMMM yyyy').format(_focusedDate),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: widget.themeColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                icon: Icon(Icons.arrow_forward_ios, color: widget.themeColor),
                onPressed: _nextMonth,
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

        // Calendar grid
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16.0),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemCount: _getDaysInMonth(),
            itemBuilder: (context, index) {
              final day = _getDayForIndex(index);
              final isToday = _isToday(day);
              final isSelected = _isSameDay(day, _selectedDate);
              final isCurrentMonth = day.month == _focusedDate.month;
              final hasEvents =
                  _events[DateTime(day.year, day.month, day.day)]?.isNotEmpty ??
                  false;

              return GestureDetector(
                onTap: () => _onDaySelected(day),
                onDoubleTap: () => _onDayDoubleTap(day),
                child: Container(
                  decoration: BoxDecoration(
                    color:
                        isSelected
                            ? widget.themeColor.withOpacity(0.3)
                            : isCurrentMonth
                            ? Theme.of(context).colorScheme.surface
                            : Theme.of(context).colorScheme.surface.withOpacity(
                              0.5,
                            ), // Grayed out for non-current month days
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
                        '${day.day}',
                        style: TextStyle(
                          fontWeight:
                              isToday ? FontWeight.bold : FontWeight.normal,
                          color:
                              isCurrentMonth
                                  ? (isToday
                                      ? widget.themeColor
                                      : Theme.of(
                                        context,
                                      ).textTheme.bodyLarge?.color)
                                  : Theme.of(
                                    context,
                                  ).textTheme.bodyLarge?.color?.withOpacity(
                                    0.5,
                                  ), // Grayed out text for non-current month days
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
            },
          ),
        ),

        // Events for selected day
        Container(
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Events for ${DateFormat('MMMM d, yyyy').format(_selectedDate)}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: widget.themeColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  // Only show add button if user has permission
                  if (_isOwner || _hasTaskPermission)
                    IconButton(
                      icon: Icon(Icons.add_circle, color: widget.themeColor),
                      onPressed: () => _showAddEventDialog(_selectedDate),
                      tooltip: 'Add Event',
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ..._buildEventsList(),
            ],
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
      // Check if this event is expanded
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
                                // Calculate available width for text (minus button space)
                                final availableWidth =
                                    constraints.maxWidth - 120;

                                // Create a text painter to measure the text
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
                                  textDirection:
                                      ui
                                          .TextDirection
                                          .ltr, // 👈 Use 'ui.TextDirection.ltr'
                                );

                                textPainter.layout(maxWidth: availableWidth);

                                // Check if text would overflow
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
            // Only show if user has permission
            if (_isOwner || _hasTaskPermission)
              Positioned(
                bottom: 0,
                right: 0,
                child: Row(
                  children: [
                    // Edit button
                    TextButton.icon(
                      icon: Icon(
                        Icons.edit,
                        size: 18,
                        color: widget.themeColor,
                      ),
                      label: Text(
                        'Edit',
                        style: TextStyle(
                          fontSize: 14,
                          color: widget.themeColor,
                        ),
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
                      icon: const Icon(
                        Icons.delete,
                        size: 18,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'Delete',
                        style: TextStyle(fontSize: 14),
                      ),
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

  int _getDaysInMonth() {
    final firstDayOfMonth = DateTime(_focusedDate.year, _focusedDate.month, 1);
    final lastDayOfMonth = DateTime(
      _focusedDate.year,
      _focusedDate.month + 1,
      0,
    );
    final firstWeekday = firstDayOfMonth.weekday % 7;

    // Calculate days from previous month
    final daysFromPreviousMonth = firstWeekday;

    // Calculate days from next month to fill the last row
    final totalDaysInMonth = lastDayOfMonth.day;
    final usedCells = daysFromPreviousMonth + totalDaysInMonth;
    final daysFromNextMonth = (7 - (usedCells % 7)) % 7;

    // Total cells = days from previous month + days in current month + days from next month
    return daysFromPreviousMonth + totalDaysInMonth + daysFromNextMonth;
  }

  DateTime _getDayForIndex(int index) {
    final firstDayOfMonth = DateTime(_focusedDate.year, _focusedDate.month, 1);
    final firstWeekday = firstDayOfMonth.weekday % 7;

    if (index < firstWeekday) {
      // Day from previous month
      final daysToSubtract = firstWeekday - index;
      return firstDayOfMonth.subtract(Duration(days: daysToSubtract));
    } else {
      final adjustedIndex = index - firstWeekday;
      final lastDayOfMonth =
          DateTime(_focusedDate.year, _focusedDate.month + 1, 0).day;

      if (adjustedIndex < lastDayOfMonth) {
        // Day from current month
        return DateTime(
          _focusedDate.year,
          _focusedDate.month,
          adjustedIndex + 1,
        );
      } else {
        // Day from next month
        final daysOverflow = adjustedIndex - lastDayOfMonth + 1;
        return DateTime(
          _focusedDate.year,
          _focusedDate.month + 1,
          daysOverflow,
        );
      }
    }
  }

  bool _isToday(DateTime day) {
    final now = DateTime.now();
    return day.year == now.year && day.month == now.month && day.day == now.day;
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
