import 'package:calendar/models/event.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/auth/user_Logged_data.dart';

class AddEventDialog extends StatefulWidget {
  final DateTime selectedDate;
  final String calendarName;
  final Function(Event) onEventAdded;
  final String schedulerId;
  const AddEventDialog({
    Key? key,
    required this.selectedDate,
    required this.calendarName,
    required this.onEventAdded,
    required this.schedulerId,
  }) : super(key: key);

  @override
  State<AddEventDialog> createState() => _AddEventDialogState();
}

class _AddEventDialogState extends State<AddEventDialog> {
  final _titleController = TextEditingController();
  final _commentController = TextEditingController();
  final _daysController = TextEditingController(text: '0');
  final _hoursController = TextEditingController(text: '0');
  final _minutesController = TextEditingController(text: '15');
  final HiveService _hiveService = HiveService();
  final DbActions _dbActions = DbActions();
  late String userId = "";
  late DateTime _eventDate;
  TimeOfDay _eventTime = TimeOfDay.now();
  ImportanceLevel _importanceLevel = ImportanceLevel.medium;
  bool _enableReminder = false;
  String _reminderTimeString = '';
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    userId = _hiveService.getUserUuid();
    _eventDate = widget.selectedDate;
    if (widget.selectedDate.hour != 0 || widget.selectedDate.minute != 0) {
      _eventTime = TimeOfDay(
        hour: widget.selectedDate.hour,
        minute: widget.selectedDate.minute,
      );
    }

    // Set initial reminder time string
    _updateReminderTimeString();

    // Add listeners to update reminder time when input changes
    _daysController.addListener(_updateReminderTimeString);
    _hoursController.addListener(_updateReminderTimeString);
    _minutesController.addListener(_updateReminderTimeString);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _commentController.dispose();

    // Remove listeners before disposing controllers
    _daysController.removeListener(_updateReminderTimeString);
    _hoursController.removeListener(_updateReminderTimeString);
    _minutesController.removeListener(_updateReminderTimeString);

    _daysController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  void _updateReminderTimeString() {
    setState(() {
      _reminderTimeString = _calculateReminderTime();
    });
  }

  Future<void> _selectTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _eventTime,
    );

    if (picked != null && picked != _eventTime) {
      _eventTime = picked;
      _updateReminderTimeString(); // Update reminder time when event time changes
    }
  }

  int _calculateTotalMinutes() {
    int days = int.tryParse(_daysController.text) ?? 0;
    int hours = int.tryParse(_hoursController.text) ?? 0;
    int minutes = int.tryParse(_minutesController.text) ?? 0;
    if (days < 0) days = 0;
    if (hours < 0) hours = 0;
    if (minutes < 0) minutes = 0;

    return (days * 24 * 60) + (hours * 60) + minutes;
  }

  String _calculateReminderTime() {
    final eventDateTime = DateTime(
      _eventDate.year,
      _eventDate.month,
      _eventDate.day,
      _eventTime.hour,
      _eventTime.minute,
    );

    int totalMinutes = _calculateTotalMinutes();
    final reminderDateTime = eventDateTime.subtract(
      Duration(minutes: totalMinutes),
    );

    return DateFormat('yyyy-MM-dd HH:mm').format(reminderDateTime);
  }

  Future<void> _saveEvent() async {
    // Clear any previous error
    setState(() {
      _errorMessage = null;
    });

    // Validate input
    if (_titleController.text.trim().isEmpty) {
      _showErrorMessage('Please enter an event title');
      return;
    }

    if (_enableReminder && _calculateTotalMinutes() <= 0) {
      _showErrorMessage('Please enter a reminder time greater than zero');
      return;
    }

    // Set saving state
    setState(() {
      _isSaving = true;
    });

    try {
      // Prepare event data
      final eventDateTime = DateTime(
        _eventDate.year,
        _eventDate.month,
        _eventDate.day,
        _eventTime.hour,
        _eventTime.minute,
      );

      final reminderMinutes = _enableReminder ? _calculateTotalMinutes() : 0;
      final timeBeforeNotify = _enableReminder ? _reminderTimeString : '';
      final date =
          '${eventDateTime.year}-${eventDateTime.month.toString().padLeft(2, '0')}-${eventDateTime.day.toString().padLeft(2, '0')}';
      final hour =
          '${eventDateTime.hour.toString().padLeft(2, '0')}:${eventDateTime.minute.toString().padLeft(2, '0')}';

      // Save to database and use the generated document ID locally.
      final eventId = await _dbActions.addEvent(
        widget.schedulerId,
        _titleController.text.trim(),
        _commentController.text.trim(),
        date,
        hour,
        _enableReminder,
        timeBeforeNotify,
        userId,
        _importanceLevel,
        reminderMinutes: reminderMinutes,
      );

      final event = Event(
        id: eventId,
        title: _titleController.text.trim(),
        date: eventDateTime,
        isNotified: _enableReminder,
        comment: _commentController.text.trim(),
        importanceLevel: _importanceLevel,
        reminderMinutes: reminderMinutes,
        calendarName: widget.calendarName,
        schedulerID: widget.schedulerId,
      );

      if (!mounted) return;

      // Notify parent and close dialog
      widget.onEventAdded(event);
      Navigator.pop(context);
    } catch (e) {
      // Handle error
      _showErrorMessage('Something went wrong, please try again later');
      setState(() {
        _isSaving = false;
      });
    }
  }

  void _showErrorMessage(String message) {
    setState(() {
      _errorMessage = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add Event to ${widget.calendarName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Error message (if any)
            if (_errorMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            // Date field (pre-filled)
            TextField(
              readOnly: true,
              controller: TextEditingController(
                text: DateFormat('MMMM d, yyyy').format(_eventDate),
              ),
              decoration: const InputDecoration(
                labelText: 'Date',
                prefixIcon: Icon(Icons.calendar_today),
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
                      _updateReminderTimeString(); // Update reminder time when checkbox changes
                    });
                  },
                ),
                const Text('Remind me before'),
              ],
            ),

            // Custom reminder inputs (appears when checkbox is checked)
            if (_enableReminder)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Reminder time before event:'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // Days input
                        Expanded(
                          child: TextField(
                            controller: _daysController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Days',
                              border: OutlineInputBorder(),
                            ),
                            onChanged:
                                (_) =>
                                    _updateReminderTimeString(), // Extra safety for immediate updates
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Hours input
                        Expanded(
                          child: TextField(
                            controller: _hoursController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Hours',
                              border: OutlineInputBorder(),
                            ),
                            onChanged:
                                (_) =>
                                    _updateReminderTimeString(), // Extra safety for immediate updates
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Minutes input
                        Expanded(
                          child: TextField(
                            controller: _minutesController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Minutes',
                              border: OutlineInputBorder(),
                            ),
                            onChanged:
                                (_) =>
                                    _updateReminderTimeString(), // Extra safety for immediate updates
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Reminder will be sent at: $_reminderTimeString',
                      style: const TextStyle(fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _saveEvent,
          child:
              _isSaving
                  ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                  : const Text('Save'),
        ),
      ],
    );
  }
}
