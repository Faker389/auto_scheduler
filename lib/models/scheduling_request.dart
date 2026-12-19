class SchedulingProposal {
  final String title;
  final DateTime start;
  final DateTime end;
  final String? calendarId;
  const SchedulingProposal({
    required this.title,
    required this.start,
    required this.end,
    this.calendarId,
  });
}

/// An explicit, offline grammar, not an LLM. Ambiguous or unsupported commands
/// are rejected instead of quietly dropping instructions.
class QuickScheduleParser {
  static List<SchedulingProposal> parse(
    String input,
    DateTime now, {
    Map<String, String> calendars = const {},
    String? defaultCalendarId,
  }) {
    if (input.trim().isEmpty || input.length > 4000) {
      throw const FormatException('Enter a request of up to 4,000 characters.');
    }
    if (RegExp(
      r'\b(delete|remove|move|edit|cancel|every|repeat|weekly|daily|monthly)\b',
      caseSensitive: false,
    ).hasMatch(input)) {
      throw const FormatException(
        'Quick scheduling supports new, one-time events. Use the calendar to edit or delete an event. '
        'Recurring requests need a connected scheduling service.',
      );
    }
    final clauses =
        input
            .split(RegExp(r'\s*(?:;|\n|,|\band\b)\s*', caseSensitive: false))
            .where((value) => value.trim().isNotEmpty)
            .toList();
    if (clauses.length > 10)
      throw const FormatException('Please schedule up to 10 events at a time.');
    final proposals = <SchedulingProposal>[];
    final pattern = RegExp(
      r'^(?:add |create |schedule )?(.+?)\s+(today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday|\d{4}-\d{2}-\d{2})\s+at\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?(?:\s+for\s+(\d+)\s*(minutes?|mins?|hours?|hrs?))?(?:\s+(?:in|on|to)\s+(.+?))?[.!]?$',
      caseSensitive: false,
    );
    const weekdays = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ];
    for (final clause in clauses) {
      final match = pattern.firstMatch(clause.trim());
      if (match == null) {
        throw FormatException(
          'Please clarify “$clause”. Try “Gym tomorrow at 7am for 1 hour”. '
          'Include a date and time for each event.',
        );
      }
      final title = match[1]!.trim();
      var calendarId = defaultCalendarId;
      final requested = match[8]?.trim();
      if (requested != null) {
        // Try the exact name first: a real calendar may itself end in "calendar".
        final names = [
          requested,
          requested.replaceFirst(
            RegExp(r'\s+calendar$', caseSensitive: false),
            '',
          ),
          requested
              .replaceFirst(RegExp(r'^the\s+', caseSensitive: false), '')
              .replaceFirst(RegExp(r'\s+calendar$', caseSensitive: false), ''),
        ];
        List<String> matches = [];
        for (final name in names) {
          matches =
              calendars.entries
                  .where(
                    (entry) =>
                        entry.value.trim().toLowerCase() == name.toLowerCase(),
                  )
                  .map((entry) => entry.key)
                  .toList();
          if (matches.isNotEmpty) break;
        }
        if (matches.length != 1) {
          throw FormatException(
            matches.isEmpty
                ? 'No writable calendar named “$requested”. Choose a calendar below or use its exact name.'
                : 'More than one calendar is named “$requested”. Choose one below and leave the calendar name out of the request.',
          );
        }
        calendarId = matches.single;
      }
      if (calendarId != null && !calendars.containsKey(calendarId)) {
        throw const FormatException('Choose a calendar you can add events to.');
      }
      final dateText = match[2]!.toLowerCase();
      DateTime day;
      if (dateText == 'today' || dateText == 'tomorrow') {
        day = DateTime(
          now.year,
          now.month,
          now.day + (dateText == 'tomorrow' ? 1 : 0),
        );
      } else if (weekdays.contains(dateText)) {
        var offset = (weekdays.indexOf(dateText) + 1 - now.weekday + 7) % 7;
        if (offset == 0) offset = 7;
        day = DateTime(now.year, now.month, now.day + offset);
      } else {
        day = DateTime.parse(dateText);
        if (day.toIso8601String().substring(0, 10) != dateText) {
          throw const FormatException('That calendar date does not exist.');
        }
      }
      var hour = int.parse(match[3]!);
      final minute = int.parse(match[4] ?? '0');
      final meridiem = match[5]?.toLowerCase();
      if (minute > 59 ||
          hour > 23 ||
          (meridiem != null && (hour < 1 || hour > 12))) {
        throw const FormatException('Use a valid time such as 7am or 19:00.');
      }
      if (meridiem == null && match[4] == null && hour >= 1 && hour <= 12) {
        throw FormatException(
          'Do you mean $hour AM or PM? Add “am”, “pm”, or use a 24-hour time.',
        );
      }
      if (meridiem != null) hour = hour % 12 + (meridiem == 'pm' ? 12 : 0);
      final start = DateTime(day.year, day.month, day.day, hour, minute);
      if (start.hour != hour || start.minute != minute) {
        throw const FormatException(
          'That local time is unavailable due to a clock change. Choose another time.',
        );
      }
      final duration =
          int.parse(match[6] ?? '1') *
          ((match[7] ?? 'hour').toLowerCase().startsWith('h') ? 60 : 1);
      if (duration <= 0 || duration > 10080 || title.length > 200) {
        throw const FormatException(
          'Use a title under 200 characters and a duration between 1 minute and 7 days.',
        );
      }
      proposals.add(
        SchedulingProposal(
          title: title,
          start: start,
          end: start.add(Duration(minutes: duration)),
          calendarId: calendarId,
        ),
      );
    }
    return proposals;
  }
}
