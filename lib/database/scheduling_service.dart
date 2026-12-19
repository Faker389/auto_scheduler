import 'dart:convert';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/models/scheduling_request.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class SchedulingService {
  static const endpoint = String.fromEnvironment('SCHEDULING_API_URL');
  static bool get connected => endpoint.isNotEmpty;

  Future<List<SchedulingProposal>> interpret(
    String input,
    WorkspaceStore store, {
    String? defaultCalendarId,
  }) async {
    final allowed =
        store.calendars
            .where(
              (c) =>
                  c.data['archived'] != true &&
                  c.access(store.uid).allows(CalendarAbility.createEvents),
            )
            .toList();
    if (allowed.isEmpty) {
      throw const FormatException(
        'Create or join a calendar you can edit before scheduling an event.',
      );
    }
    if (!connected) {
      return QuickScheduleParser.parse(
        input,
        DateTime.now(),
        calendars: {for (final calendar in allowed) calendar.id: calendar.name},
        defaultCalendarId: defaultCalendarId,
      );
    }
    final uri = Uri.parse(endpoint);
    if (uri.scheme != 'https')
      throw const FormatException('The scheduling service requires HTTPS.');
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null)
      throw const FormatException(
        'Sign in again to use the scheduling service.',
      );
    final response = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'input': input,
            'now': DateTime.now().toIso8601String(),
            'utcOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
            'defaultCalendarId': defaultCalendarId,
            'calendars':
                allowed.map((c) => {'id': c.id, 'name': c.name}).toList(),
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw const FormatException(
        'The scheduling service could not interpret this request. Please retry.',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['clarification'] is String)
      throw FormatException(data['clarification'] as String);
    final raw = data['proposals'];
    if (raw is! List || raw.isEmpty || raw.length > 10) {
      throw const FormatException(
        'The service returned an invalid proposal list.',
      );
    }
    return raw.map((value) {
      if (value is! Map ||
          value.keys.any(
            (key) =>
                !{
                  'action',
                  'title',
                  'calendarId',
                  'startUtc',
                  'endUtc',
                }.contains(key),
          ) ||
          value['action'] != 'create' ||
          value['title'] is! String ||
          (value['title'] as String).trim().isEmpty ||
          (value['title'] as String).length > 200 ||
          !allowed.any((c) => c.id == value['calendarId'])) {
        throw const FormatException(
          'The service returned an unsupported or unauthorized proposal.',
        );
      }
      final start = DateTime.tryParse('${value['startUtc']}');
      final end = DateTime.tryParse('${value['endUtc']}');
      if (start == null ||
          end == null ||
          !start.isUtc ||
          !end.isUtc ||
          !end.isAfter(start) ||
          end.difference(start).inDays > 7) {
        throw const FormatException(
          'The service returned invalid dates. Please clarify your request.',
        );
      }
      return SchedulingProposal(
        title: (value['title'] as String).trim(),
        start: start.toLocal(),
        end: end.toLocal(),
        calendarId: value['calendarId'] as String,
      );
    }).toList();
  }
}
