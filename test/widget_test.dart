import 'package:calendar/models/event.dart';
import 'dart:convert';
import 'package:calendar/models/icalendar_export.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/models/scheduling_request.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/database/widget_bridge.dart';
import 'package:calendar/widgets/ai_chat_screen.dart';
import 'package:calendar/theme/app_theme.dart';
import 'package:calendar/widgets/workspace_calendar.dart';
import 'package:calendar/widgets/workspace_event_editor.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ICS export escapes content, uses UTC and folds by UTF-8 bytes', () {
    final output = ICalendarExport.encode('Team, calendar', [
      Event(
        id: 'a',
        title: '${'ą' * 50}; Planning',
        date: DateTime.utc(2026, 12, 18, 10),
        endDate: DateTime.utc(2026, 12, 18, 11),
        comment: 'Line one\nLine two',
        calendarName: 'Team',
        schedulerID: 'team',
      ),
    ], generatedAt: DateTime.utc(2026, 12, 17));
    expect(output, contains('DTSTART:20261218T100000Z'));
    expect(output, contains('DTEND:20261218T110000Z'));
    expect(output, contains(r'X-WR-CALNAME:Team\, calendar'));
    expect(output, contains(r'DESCRIPTION:Line one\nLine two'));
    expect(output, contains(r'\; Planning'));
    expect(
      output.split('\r\n').every((line) => utf8.encode(line).length <= 75),
      isTrue,
    );
  });
  test('ICS export does not invent an end for a legacy event', () {
    final output = ICalendarExport.encode('Personal', [
      Event(
        id: 'legacy',
        title: 'Legacy',
        date: DateTime(2026, 12, 18, 10),
        calendarName: 'Personal',
        schedulerID: 'personal',
      ),
    ]);
    expect(output, isNot(contains('DTEND')));
  });
  group('Scheduling proposals', () {
    final now = DateTime(2026, 12, 17, 12);
    test(
      'resolves named calendars and keeps the selected calendar as fallback',
      () {
        final proposals = QuickScheduleParser.parse(
          'Meeting tomorrow at 10am for 30 minutes in Work calendar; '
          'Dinner Friday at 6pm',
          now,
          calendars: {'work': 'Work', 'personal': 'Personal'},
          defaultCalendarId: 'personal',
        );
        expect(proposals[0].calendarId, 'work');
        expect(proposals[0].title, 'Meeting');
        expect(proposals[0].end.difference(proposals[0].start).inMinutes, 30);
        expect(proposals[1].calendarId, 'personal');
        expect(
          QuickScheduleParser.parse(
            'Meeting tomorrow at 10am in the work calendar.',
            now,
            calendars: {'work': 'Work'},
          ).single.calendarId,
          'work',
        );
      },
    );
    test('unknown or duplicate calendar names require clarification', () {
      for (final calendars in [
        {'personal': 'Personal'},
        {'work1': 'Work', 'work2': 'Work'},
      ]) {
        expect(
          () => QuickScheduleParser.parse(
            'Meeting tomorrow at 10am in Work calendar',
            now,
            calendars: calendars,
          ),
          throwsFormatException,
        );
      }
    });
    test('extracts multiple explicit events across year boundaries', () {
      final proposals = QuickScheduleParser.parse(
        'Gym tomorrow at 7am for 1 hour; Dentist Friday at 10am for 30 minutes; Dinner 2027-01-01 at 18:00',
        now,
      );
      expect(proposals.length, 3);
      expect(proposals[0].start, DateTime(2026, 12, 18, 7));
      expect(proposals[1].end, DateTime(2026, 12, 18, 10, 30));
      expect(proposals[2].start, DateTime(2027, 1, 1, 18));
    });
    test(
      'does not guess ambiguous times, missing dates or unsupported recurrence',
      () {
        for (final input in [
          'Gym tomorrow at 7',
          'Dentist at 10am',
          'Dinner every Sunday at 6pm',
          'Delete my meeting tomorrow at 10am',
          'Gym tomorrow at 24:00',
          'Gym 2026-02-30 at 10am',
          'Gym tomorrow at 10am for 0 minutes',
          'Gym tomorrow at 10am and something else',
        ]) {
          expect(
            () => QuickScheduleParser.parse(input, now),
            throwsFormatException,
            reason: input,
          );
        }
      },
    );
    test(
      'midnight and noon are distinct, weekdays refer to the next occurrence',
      () {
        final proposals = QuickScheduleParser.parse(
          'Midnight tomorrow at 12am; Lunch Thursday at 12pm',
          now,
        );
        expect(proposals[0].start.hour, 0);
        expect(proposals[1].start, DateTime(2026, 12, 24, 12));
      },
    );
  });

  test('widget preview honors opt-in, hidden calendars and access loss', () {
    final store = _FixtureStore();
    addTearDown(store.dispose);
    expect(WidgetBridge.snapshot(store)['events'], isEmpty);
    store.profile['widgetEventDetails'] = true;
    final preview = WidgetBridge.snapshot(store);
    expect(preview['events'], hasLength(4));
    expect((preview['calendars'] as List).single['id'], 'calendar');
    store.profile['hiddenCalendars'] = ['calendar'];
    expect(WidgetBridge.snapshot(store)['events'], isEmpty);
    store.profile['hiddenCalendars'] = [];
    store.error = 'Access changed';
    expect(WidgetBridge.snapshot(store)['calendars'], isEmpty);
    expect(WidgetBridge.snapshot(store)['events'], isEmpty);
  });

  testWidgets(
    'native widget handoff is consumed and sign-out clears the preview',
    (tester) async {
      const channel = MethodChannel('auto_scheduler/widgets');
      final writes = <Map<dynamic, dynamic>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'takeLaunchAction') {
          return {
            'action': 'calendar',
            'calendarId': 'calendar',
            'date': '2027-02-14',
          };
        }
        if (call.method == 'update') writes.add(call.arguments as Map);
        return null;
      });
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
        WidgetBridge.action.value = null;
      });
      await WidgetBridge.initialize();
      expect(WidgetBridge.action.value!.calendarId, 'calendar');
      expect(WidgetBridge.action.value!.date, DateTime(2027, 2, 14));
      final store = _FixtureStore()..profile['widgetEventDetails'] = true;
      addTearDown(store.dispose);
      final update = WidgetBridge.update(store);
      final clear = WidgetBridge.clear();
      await Future.wait([update, clear]);
      expect(
        (jsonDecode(writes.first['snapshot'] as String) as Map)['events'],
        hasLength(4),
      );
      expect(writes.last['uid'], '');
      expect(jsonDecode(writes.last['snapshot'] as String), isEmpty);
    },
    variant: TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'typed widget request opens review with the named calendar and time',
    (tester) async {
      final store = _FixtureStore()..loading = false;
      addTearDown(store.dispose);
      await tester.binding.setSurfaceSize(const Size(600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AIChatScreen(
            store: store,
            initialText:
                'Meeting tomorrow at 10am for 30 minutes in Personal calendar',
          ),
        ),
      );
      await tester.tap(find.text('Preview events'));
      await tester.pumpAndSettle();
      expect(find.text('Calendar: Personal'), findsOneWidget);
      await tester.ensureVisible(find.text('Review & save'));
      await tester.tap(find.text('Review & save'));
      await tester.pumpAndSettle();
      final editor = tester.widget<WorkspaceEventEditor>(
        find.byType(WorkspaceEventEditor),
      );
      expect(editor.calendarId, 'calendar');
      expect(editor.title, 'Meeting');
      expect(editor.date!.hour, 10);
      expect(editor.end!.difference(editor.date!).inMinutes, 30);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  group('Calendar access policy', () {
    final data = <String, dynamic>{
      'ownerId': 'owner',
      'members': ['owner', 'writer', 'viewer'],
      'roles': {'writer': 'contributor', 'viewer': 'viewer'},
      'taskPermission': ['revoked'],
    };
    test('revoked membership overrides stale role and legacy permissions', () {
      final access = CalendarAccess.fromData(data, 'revoked');
      for (final ability in CalendarAbility.values) {
        expect(access.allows(ability), isFalse);
      }
    });
    test('contributors can edit only events they created', () {
      final access = CalendarAccess.fromData(data, 'writer');
      expect(access.allows(CalendarAbility.createEvents), isTrue);
      expect(access.canEdit('writer', 'writer'), isTrue);
      expect(access.canEdit('owner', 'writer'), isFalse);
      expect(access.allows(CalendarAbility.managePermissions), isFalse);
    });
    test(
      'owner cannot be forged through roles, explicit denials override roles',
      () {
        final spoof = {
          ...data,
          'roles': {'viewer': 'owner', 'writer': 'editor'},
          'permissionOverrides': {
            'writer': {'editAll': false, 'editOwn': false},
          },
        };
        expect(
          CalendarAccess.fromData(spoof, 'viewer').role,
          CalendarRole.viewer,
        );
        expect(
          CalendarAccess.fromData(spoof, 'writer').canEdit('writer', 'writer'),
          isFalse,
        );
        expect(
          CalendarAccess.fromData(
            spoof,
            'owner',
          ).allows(CalendarAbility.managePermissions),
          isTrue,
        );
      },
    );
  });

  testWidgets('calendar views fit mobile at large text scale and desktop', (
    tester,
  ) async {
    final store = _FixtureStore();
    addTearDown(store.dispose);
    for (final size in [const Size(390, 844), const Size(1440, 1000)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: WorkspaceCalendarView(
                store: store,
                onCreateCalendar: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      for (final label in ['Day', 'Week', 'Month', 'Year', 'Agenda']) {
        await tester.ensureVisible(find.text(label).first);
        await tester.tap(find.text(label).first);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$label at $size');
      }
      await tester.pumpWidget(const SizedBox());
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('AI midnight proposal stays at midnight in the event editor', (
    tester,
  ) async {
    final store = _FixtureStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: WorkspaceEventEditor(
            store: store,
            title: 'Midnight plan',
            calendarId: 'calendar',
            date: DateTime(2026, 12, 18),
            end: DateTime(2026, 12, 18, 1),
          ),
        ),
      ),
    );
    expect(find.textContaining('00:00'), findsOneWidget);
    expect(find.textContaining('01:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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

    test(
      'rejects calendar overflow and restores explicit instants and duration',
      () {
        expect(
          Event.fromFirestoreData(
            id: 'bad',
            schedulerID: 's',
            calendarName: 'Calendar',
            data: {'date': '2026-02-30', 'hour': '12:00'},
          ),
          isNull,
        );
        final event = Event.fromFirestoreData(
          id: 'new',
          schedulerID: 's',
          calendarName: 'Calendar',
          data: {
            'date': '2026-12-18',
            'hour': '12:00',
            'startUtc': '2026-12-18T11:00:00Z',
            'endUtc': '2026-12-18T12:30:00Z',
            'revision': 3,
            'createdBy': 'organizer',
          },
        );
        expect(event!.date.toUtc(), DateTime.utc(2026, 12, 18, 11));
        expect(event.displayEnd.difference(event.date).inMinutes, 90);
        expect(event.revision, 3);
      },
    );
  });
}

class _UnusedFirestore extends Fake implements FirebaseFirestore {}

class _FixtureStore extends WorkspaceStore {
  _FixtureStore() : super('owner', firestore: _UnusedFirestore());
  @override
  List<WorkspaceCalendar> get calendars => [
    const WorkspaceCalendar('calendar', {
      'name': 'Personal',
      'ownerId': 'owner',
      'members': ['owner'],
      'type': 'personal',
    }),
  ];
  @override
  List<Event> get events => [
    for (var i = 0; i < 4; i++)
      Event(
        id: 'event$i',
        title: 'Scheduled event $i',
        date: DateUtils.dateOnly(
          DateTime.now(),
        ).add(Duration(hours: 9, minutes: i * 15)),
        endDate: DateUtils.dateOnly(
          DateTime.now(),
        ).add(const Duration(hours: 11)),
        calendarName: 'Personal',
        schedulerID: 'calendar',
        createdBy: 'owner',
      ),
  ];
}
