import 'package:calendar/models/event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Event parsing', () {
    test('parses enum-style and plain priority values', () {
      expect(
        Event.parseImportanceLevel('ImportanceLevel.high'),
        ImportanceLevel.high,
      );
      expect(Event.parseImportanceLevel('medium'), ImportanceLevel.medium);
      expect(Event.parseImportanceLevel('low'), ImportanceLevel.low);
    });

    test('parses numeric reminder minutes', () {
      expect(Event.parseReminderMinutes(15), 15);
      expect(Event.parseReminderMinutes('30'), 30);
    });

    test('restores reminder offset from a legacy reminder timestamp', () {
      final eventDate = DateTime(2026, 5, 20, 14, 30);
      expect(
        Event.parseReminderMinutes('2026-05-20 14:15', eventDate: eventDate),
        15,
      );
      expect(
        Event.parseReminderMinutes('2026-5-20 14:15', eventDate: eventDate),
        15,
      );
    });

    test('builds events from Firestore data and skips malformed dates', () {
      final event = Event.fromFirestoreData(
        id: 'event-id',
        data: {
          'title': 'Team meeting',
          'description': 'Weekly sync',
          'date': '2026-05-20',
          'hour': '14:30',
          'priority': 'high',
          'isNotified': true,
          'reminderMinutes': 20,
          'timeBeforeNotify': '',
        },
        schedulerID: 'scheduler-id',
        calendarName: 'Team',
      );

      expect(event, isNotNull);
      expect(event!.date, DateTime(2026, 5, 20, 14, 30));
      expect(event.reminderMinutes, 20);
      expect(event.importanceLevel, ImportanceLevel.high);

      final malformed = Event.fromFirestoreData(
        id: 'bad-event',
        data: {'date': 'not-a-date', 'hour': '14:30'},
        schedulerID: 'scheduler-id',
        calendarName: 'Team',
      );
      expect(malformed, isNull);
    });
  });
}
