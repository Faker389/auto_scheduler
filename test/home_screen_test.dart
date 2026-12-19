import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/database/widget_bridge.dart';
import 'package:calendar/widgets/workspace_calendar.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/screens/home_screen.dart';
import 'package:calendar/theme/app_theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Firestore extends Fake implements FirebaseFirestore {}

class _Store extends WorkspaceStore {
  _Store() : super('owner', firestore: _Firestore());

  @override
  Map<String, dynamic> get profile => {
    'name': 'Owner',
    'schedulers': ['calendar'],
    'friends': [],
    'pendingFriends': [],
    'incomingInvites': [],
    'calendarInvitations': [],
  };

  @override
  bool get loading => false;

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
  List<Event> get events => const [];
}

void main() {
  testWidgets('mobile navigation does not cover the workspace body', (
    tester,
  ) async {
    final store = _Store();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844)),
          child: HomeScreen(initialPage: 1, debugStore: store),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Auto Scheduler'), findsOneWidget);
    expect(find.text('A shared space for every part of life.'), findsOneWidget);
    expect(tester.getSize(find.byType(IndexedStack)).height, greaterThan(600));

    WidgetBridge.action.value = WidgetLaunchAction(
      'calendar',
      calendarId: 'calendar',
      date: DateTime(2027, 2, 14),
    );
    await tester.pump();
    await tester.pump();
    final calendar = tester.widget<WorkspaceCalendarView>(
      find.byType(WorkspaceCalendarView),
    );
    expect(calendar.initialCalendarId, 'calendar');
    expect(calendar.initialDate, DateTime(2027, 2, 14));
    expect(find.text('February 2027'), findsOneWidget);
    expect(WidgetBridge.action.value, isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });
}
