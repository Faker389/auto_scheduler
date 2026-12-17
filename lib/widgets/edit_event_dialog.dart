import 'package:calendar/models/event.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class EditEventDialog extends StatefulWidget {
  final Event event;
  final Function(Event) onEventUpdated;
  final String schedulerId;
  const EditEventDialog({
    Key? key,
    required this.event,
    required this.schedulerId,
    required this.onEventUpdated,
  }) : super(key: key);

  @override
  State<EditEventDialog> createState() => _EditEventDialogState();
}

class _EditEventDialogState extends State<EditEventDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _commentController;
  late DateTime _eventDate;
  late TimeOfDay _eventTime;
  late ImportanceLevel _importanceLevel;
  late bool _enableReminder;
  late int _reminderMinutes;
  final DbActions _dbActions = DbActions();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    // Initialize controllers with existing event data
    _titleController = TextEditingController(text: widget.event.title);
    _commentController = TextEditingController(text: widget.event.comment);
    _eventDate = widget.event.date;
    _eventTime = TimeOfDay(
      hour: widget.event.date.hour,
      minute: widget.event.date.minute,
    );
    _importanceLevel = widget.event.importanceLevel;
    _enableReminder = widget.event.reminderMinutes > 0;
    _reminderMinutes =
        widget.event.reminderMinutes > 0
            ? widget.event.reminderMinutes
            : 15; // Default to 15 minutes if no reminder
  }

  @override
  void dispose() {
    _titleController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _eventDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );

    if (picked != null && picked != _eventDate) {
      setState(() {
        _eventDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _eventDate.hour,
          _eventDate.minute,
        );
      });
    }
  }

  Future<void> _selectTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _eventTime,
    );

    if (picked != null && picked != _eventTime) {
      setState(() {
        _eventTime = picked;
        _eventDate = DateTime(
          _eventDate.year,
          _eventDate.month,
          _eventDate.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _saveEvent() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an event title')),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final eventDateTime = DateTime(
      _eventDate.year,
      _eventDate.month,
      _eventDate.day,
      _eventTime.hour,
      _eventTime.minute,
    );

    final updatedEvent = Event(
      isNotified: _enableReminder,
      id: widget.event.id, // Keep the same ID
      title: _titleController.text.trim(),
      date: eventDateTime,
      comment: _commentController.text.trim(),
      schedulerID: widget.schedulerId,
      importanceLevel: _importanceLevel,
      reminderMinutes: _enableReminder ? _reminderMinutes : 0,
      calendarName: widget.event.calendarName, // Keep the same calendar
    );

    try {
      await _dbActions.updateEvent(widget.schedulerId, updatedEvent);
      if (!mounted) return;
      widget.onEventUpdated(updatedEvent);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to update the event. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Event'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Date field
            GestureDetector(
              onTap: _selectDate,
              child: AbsorbPointer(
                child: TextField(
                  controller: TextEditingController(
                    text: DateFormat('MMMM d, yyyy').format(_eventDate),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Date',
                    prefixIcon: Icon(Icons.calendar_today),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Time selection
            GestureDetector(
              onTap: _selectTime,
              child: AbsorbPointer(
                child: TextField(
                  controller: TextEditingController(
                    text: _eventTime.format(context),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Time',
                    prefixIcon: Icon(Icons.access_time),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Event title
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Event Title',
                prefixIcon: Icon(Icons.event),
              ),
            ),
            const SizedBox(height: 16),

            // Comment (optional)
            TextField(
              controller: _commentController,
              decoration: const InputDecoration(
                labelText: 'Comment (Optional)',
                prefixIcon: Icon(Icons.comment),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 16),

            // Importance level
            DropdownButtonFormField<ImportanceLevel>(
              value: _importanceLevel,
              decoration: const InputDecoration(
                labelText: 'Importance Level',
                prefixIcon: Icon(Icons.flag),
              ),
              items: [
                DropdownMenuItem(
                  value: ImportanceLevel.high,
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.red,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('High'),
                    ],
                  ),
                ),
                DropdownMenuItem(
                  value: ImportanceLevel.medium,
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.orange,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('Medium'),
                    ],
                  ),
                ),
                DropdownMenuItem(
                  value: ImportanceLevel.low,
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.green,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('Low'),
                    ],
                  ),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _importanceLevel = value;
                  });
                }
              },
            ),
            const SizedBox(height: 16),

            // Reminder checkbox
            Row(
              children: [
                Checkbox(
                  value: _enableReminder,
                  onChanged: (value) {
                    setState(() {
                      _enableReminder = value ?? false;
                    });
                  },
                ),
                const Text('Remind me before'),
              ],
            ),

            // Reminder minutes input (appears when checkbox is checked)
            if (_enableReminder)
              DropdownButtonFormField<int>(
                value: _reminderMinutes,
                decoration: const InputDecoration(
                  labelText: 'Reminder Time',
                  prefixIcon: Icon(Icons.timer),
                ),
                items: [
                  if (!{5, 15, 30, 60, 120, 1440}.contains(_reminderMinutes))
                    DropdownMenuItem(
                      value: _reminderMinutes,
                      child: Text('$_reminderMinutes minutes before'),
                    ),
                  const DropdownMenuItem(
                    value: 5,
                    child: Text('5 minutes before'),
                  ),
                  const DropdownMenuItem(
                    value: 15,
                    child: Text('15 minutes before'),
                  ),
                  const DropdownMenuItem(
                    value: 30,
                    child: Text('30 minutes before'),
                  ),
                  const DropdownMenuItem(
                    value: 60,
                    child: Text('1 hour before'),
                  ),
                  const DropdownMenuItem(
                    value: 120,
                    child: Text('2 hours before'),
                  ),
                  const DropdownMenuItem(
                    value: 1440,
                    child: Text('1 day before'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _reminderMinutes = value;
                    });
                  }
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _saveEvent,
          child: _isSaving
              ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
              : const Text('Save'),
        ),
      ],
    );
  }
}
