import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/widgets/add_event_dialog.dart';
import 'package:calendar/widgets/edit_event_dialog.dart';
import 'package:calendar/database/db_actions.dart';
import 'dart:ui' as ui;

class DayView extends StatefulWidget {
  final String calendarName;
  final String schedulerId;
  final Color lowPriorityColor;
  final Color mediumPriorityColor;
  final Color themeColor;
  final Color highPriorityColor;
  final bool canEdit;
  const DayView({
    Key? key,
    required this.calendarName,
    required this.schedulerId,
    this.lowPriorityColor = Colors.green,
    this.mediumPriorityColor = Colors.orange,
    this.themeColor = const Color(0xFF6C63FF),

    this.highPriorityColor = Colors.red,
    this.canEdit = false,
  }) : super(key: key);

  @override
  State<DayView> createState() => _DayViewState();
}

class _DayViewState extends State<DayView> {
  late DateTime _selectedDate;
  final DbActions _dbActions = DbActions();

  Map<DateTime, List<Event>> _events = {};
  final Set<String> _expandedEvents = {};
  final List<int> _hours = List.generate(24, (index) => index);

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _loadEvents(widget.schedulerId);
  }

  @override
  void didUpdateWidget(DayView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.schedulerId != widget.schedulerId) {
      _loadEvents(widget.schedulerId);
    }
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

  void _previousDay() {
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
    });
  }

  void _nextDay() {
    setState(() {
      _selectedDate = _selectedDate.add(const Duration(days: 1));
    });
  }

  void _showAddEventDialog(DateTime time) {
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
            selectedDate: time,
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
        // Day navigation
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                onPressed: _previousDay,
              ),
              Text(
                DateFormat('MMMM d, yyyy').format(_selectedDate),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios),
                onPressed: _nextDay,
              ),
            ],
          ),
        ),

        // Day view with hours
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16.0),
            itemCount: _hours.length,
            itemBuilder: (context, index) {
              final hour = _hours[index];
              final time = DateTime(
                _selectedDate.year,
                _selectedDate.month,
                _selectedDate.day,
                hour,
              );

              // Get events for this hour
              final eventsForDay =
                  _events[DateTime(
                    _selectedDate.year,
                    _selectedDate.month,
                    _selectedDate.day,
                  )] ??
                  [];
              final eventsForHour =
                  eventsForDay
                      .where((event) => event.date.hour == hour)
                      .toList();

              return _buildHourRow(hour, time, eventsForHour);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHourRow(int hour, DateTime time, List<Event> events) {
    final hourFormat = DateFormat('h a');
    final formattedHour = hourFormat.format(time);
    final isCurrentHour =
        DateTime.now().hour == hour && _isToday(_selectedDate);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color:
                isCurrentHour
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).dividerColor,
            width: isCurrentHour ? 3 : 1,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hour indicator
          SizedBox(
            width: 60,
            child: Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Text(
                formattedHour,
                style: TextStyle(
                  fontWeight:
                      isCurrentHour ? FontWeight.bold : FontWeight.normal,
                  color:
                      isCurrentHour
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).textTheme.bodyMedium?.color,
                ),
              ),
            ),
          ),

          // Events for this hour
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Add event button
                GestureDetector(
                  onTap: () => _showAddEventDialog(time),
                  child: Container(
                    height: 24,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).dividerColor,
                        style: BorderStyle.solid,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.add,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),

                // Events
                ...events.map((event) => _buildEventCard(event)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEventCard(Event event) {
    final isExpanded = _expandedEvents.contains(event.id);

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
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
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                        if (event.comment.isNotEmpty)
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final availableWidth = constraints.maxWidth - 120;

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
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.primary,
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
                  icon: const Icon(Icons.edit, size: 18, color: Colors.blue),
                  label: const Text(
                    'Edit',
                    style: TextStyle(fontSize: 14, color: Colors.blue),
                  ),
                  onPressed: () => _showEditEventDialog(event),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.primary,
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
