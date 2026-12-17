enum ImportanceLevel { high, medium, low }

class Event {
  final String id;
  final String title;
  final DateTime date;
  final String comment;
  final ImportanceLevel importanceLevel;
  final int reminderMinutes;
  final String calendarName;
  final bool isNotified;
  final String schedulerID;
  final DateTime? endDate;
  final bool allDay;
  final String location;
  final String createdBy;
  final int revision;

  Event({
    required this.id,
    required this.title,
    required this.date,
    this.isNotified = false,
    this.comment = '',
    this.importanceLevel = ImportanceLevel.medium,
    this.reminderMinutes = 0,
    required this.calendarName,
    required this.schedulerID,
    this.endDate,
    this.allDay = false,
    this.location = '',
    this.createdBy = '',
    this.revision = 0,
  });

  static Event? fromFirestoreData({
    required String id,
    required Map<String, dynamic> data,
    required String schedulerID,
    required String calendarName,
  }) {
    final dateStr = data['date']?.toString() ?? '';
    final hourStr = data['hour']?.toString() ?? '';
    final dateParts = dateStr.split('-');
    final hourParts = hourStr.split(':');

    if (dateParts.length != 3 || hourParts.length != 2) return null;

    final year = int.tryParse(dateParts[0]);
    final month = int.tryParse(dateParts[1]);
    final day = int.tryParse(dateParts[2]);
    final hour = int.tryParse(hourParts[0]);
    final minute = int.tryParse(hourParts[1]);

    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31 ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }

    final eventDate = DateTime(year, month, day, hour, minute);
    if (eventDate.year != year ||
        eventDate.month != month ||
        eventDate.day != day)
      return null;
    final start =
        DateTime.tryParse(data['startUtc']?.toString() ?? '')?.toLocal() ??
        eventDate;
    final end = DateTime.tryParse(data['endUtc']?.toString() ?? '')?.toLocal();
    final isNotified = data['isNotified'] == true;
    var reminderMinutes = 0;
    if (isNotified) {
      reminderMinutes = parseReminderMinutes(
        data['reminderMinutes'],
        eventDate: eventDate,
      );
      if (reminderMinutes == 0) {
        reminderMinutes = parseReminderMinutes(
          data['timeBeforeNotify'],
          eventDate: eventDate,
        );
      }
    }

    return Event(
      id: id,
      title: data['title']?.toString() ?? 'Untitled event',
      date: start,
      comment: data['description']?.toString() ?? '',
      importanceLevel: parseImportanceLevel(data['priority']),
      schedulerID: schedulerID,
      isNotified: isNotified,
      reminderMinutes: reminderMinutes,
      calendarName: calendarName,
      endDate: end != null && end.isAfter(start) ? end : null,
      allDay: data['allDay'] == true,
      location: data['location']?.toString() ?? '',
      createdBy: data['createdBy']?.toString() ?? '',
      revision: data['revision'] is num ? (data['revision'] as num).toInt() : 0,
    );
  }

  /// Legacy events have no duration; a 30-minute display slot is not persisted.
  DateTime get displayEnd => endDate ?? date.add(const Duration(minutes: 30));

  bool overlaps(Event other) =>
      date.isBefore(other.displayEnd) && displayEnd.isAfter(other.date);

  static ImportanceLevel parseImportanceLevel(dynamic value) {
    final normalized = value?.toString().split('.').last.toLowerCase() ?? '';
    switch (normalized) {
      case 'high':
        return ImportanceLevel.high;
      case 'medium':
        return ImportanceLevel.medium;
      default:
        return ImportanceLevel.low;
    }
  }

  static int parseReminderMinutes(dynamic value, {DateTime? eventDate}) {
    if (value == null) return 0;
    if (value is num) return value > 0 ? value.toInt() : 0;

    final text = value.toString().trim();
    if (text.isEmpty) return 0;

    final numericValue = int.tryParse(text);
    if (numericValue != null) return numericValue > 0 ? numericValue : 0;

    // Legacy events store the computed reminder timestamp as
    // "yyyy-MM-dd HH:mm". Convert it back to a minute offset when possible.
    if (eventDate != null) {
      final normalizedDateTime = text.replaceFirst(' ', 'T');
      DateTime? reminderDateTime = DateTime.tryParse(normalizedDateTime);

      // Older events used non-zero-padded dates such as "2026-5-2 9:5".
      if (reminderDateTime == null) {
        final legacyMatch = RegExp(
          r'^(\d{4})-(\d{1,2})-(\d{1,2})[T ](\d{1,2}):(\d{1,2})',
        ).firstMatch(text);
        if (legacyMatch != null) {
          reminderDateTime = DateTime(
            int.parse(legacyMatch.group(1)!),
            int.parse(legacyMatch.group(2)!),
            int.parse(legacyMatch.group(3)!),
            int.parse(legacyMatch.group(4)!),
            int.parse(legacyMatch.group(5)!),
          );
        }
      }

      if (reminderDateTime != null) {
        final minutes = eventDate.difference(reminderDateTime).inMinutes;
        if (minutes >= 0) return minutes;
      }
    }

    final match = RegExp(r'(\d+)').firstMatch(text);
    return match == null ? 0 : int.tryParse(match.group(1) ?? '0') ?? 0;
  }
}
