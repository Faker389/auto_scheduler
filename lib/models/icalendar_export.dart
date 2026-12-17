import 'dart:convert';
import 'package:calendar/models/event.dart';
import 'package:intl/intl.dart';

/// RFC 5545 export. Legacy events without an end remain duration-less.
class ICalendarExport {
  static String encode(
    String name,
    Iterable<Event> events, {
    DateTime? generatedAt,
  }) {
    String escape(String value) => value
        .replaceAll('\\', '\\\\')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\n', r'\n')
        .replaceAll(';', r'\;')
        .replaceAll(',', r'\,');
    String instant(DateTime value) =>
        DateFormat("yyyyMMdd'T'HHmmss'Z'").format(value.toUtc());
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Auto Scheduler//Calendar//EN',
      'CALSCALE:GREGORIAN',
      'X-WR-CALNAME:${escape(name)}',
      for (final event in events) ...[
        'BEGIN:VEVENT',
        'UID:${escape('${event.schedulerID}-${event.id}@auto-scheduler')}',
        'DTSTAMP:${instant(generatedAt ?? DateTime.now())}',
        if (event.allDay) ...[
          'DTSTART;VALUE=DATE:${DateFormat('yyyyMMdd').format(event.date)}',
          if (event.endDate != null)
            'DTEND;VALUE=DATE:${DateFormat('yyyyMMdd').format(event.endDate!)}',
        ] else ...[
          'DTSTART:${instant(event.date)}',
          if (event.endDate != null) 'DTEND:${instant(event.endDate!)}',
        ],
        'SUMMARY:${escape(event.title)}',
        if (event.comment.isNotEmpty) 'DESCRIPTION:${escape(event.comment)}',
        if (event.location.isNotEmpty) 'LOCATION:${escape(event.location)}',
        'END:VEVENT',
      ],
      'END:VCALENDAR',
    ];
    return '${lines.map(_fold).join('\r\n')}\r\n';
  }

  // Fold at 75 UTF-8 octets, never inside a multibyte character.
  static String _fold(String line) {
    final result = StringBuffer();
    var count = 0;
    for (final rune in line.runes) {
      final character = String.fromCharCode(rune);
      final length = utf8.encode(character).length;
      if (count + length > 75) {
        result.write('\r\n ');
        count = 1;
      }
      result.write(character);
      count += length;
    }
    return result.toString();
  }
}
