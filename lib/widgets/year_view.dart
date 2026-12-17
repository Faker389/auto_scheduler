import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/database/db_actions.dart';

class YearView extends StatefulWidget {
  final String calendarName;
  final String schedulerId;
  final Color lowPriorityColor;
  final Color mediumPriorityColor;
  final Color themeColor;
  final Color highPriorityColor;
  const YearView({
    Key? key,
    required this.calendarName,
    required this.schedulerId,
    this.lowPriorityColor = Colors.green,
    this.themeColor = const Color(0xFF6C63FF),
    this.mediumPriorityColor = Colors.orange,
    this.highPriorityColor = Colors.red,
  }) : super(key: key);

  @override
  State<YearView> createState() => _YearViewState();
}

class _YearViewState extends State<YearView> {
  late DateTime _focusedYear;
  final DbActions _dbActions = DbActions();
  Map<DateTime, List<Event>> _events = {};

  @override
  void initState() {
    super.initState();
    _focusedYear = DateTime.now();
    _loadEvents(widget.schedulerId);
  }

  @override
  void didUpdateWidget(YearView oldWidget) {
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

  void _previousYear() {
    setState(() {
      _focusedYear = DateTime(_focusedYear.year - 1);
    });
  }

  void _nextYear() {
    setState(() {
      _focusedYear = DateTime(_focusedYear.year + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Year navigation
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                onPressed: _previousYear,
              ),
              Text(
                '${_focusedYear.year}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios),
                onPressed: _nextYear,
              ),
            ],
          ),
        ),

        // Year grid (12 months)
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16.0),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 1,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
            ),
            itemCount: 12,
            itemBuilder: (context, index) {
              final month = index + 1;
              return _buildMonthCell(month);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMonthCell(int month) {
    final monthDate = DateTime(_focusedYear.year, month, 1);
    final daysInMonth = DateTime(_focusedYear.year, month + 1, 0).day;
    final monthName = DateFormat('MMMM').format(monthDate);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          // Month name
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            width: double.infinity,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Text(
              monthName,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),

          // Mini calendar for the month
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(4),
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1,
                crossAxisSpacing: 2,
                mainAxisSpacing: 2,
              ),
              itemCount: daysInMonth,
              itemBuilder: (context, index) {
                final day = index + 1;
                final date = DateTime(_focusedYear.year, month, day);
                final hasEvents = _events[date]?.isNotEmpty ?? false;
                final isToday = _isToday(date);

                return Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border:
                        isToday
                            ? Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1,
                            )
                            : null,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight:
                              isToday ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      if (hasEvents)
                        Positioned(
                          bottom: 0,
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _getEventColor(
                                _events[date]![0].importanceLevel,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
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
