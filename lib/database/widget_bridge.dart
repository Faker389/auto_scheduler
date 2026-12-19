import 'dart:convert';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/calendar_access.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class WidgetLaunchAction {
  final String action;
  final String? calendarId;
  final DateTime? date;
  const WidgetLaunchAction(this.action, {this.calendarId, this.date});

  static WidgetLaunchAction? fromNative(dynamic value) {
    // Older installed binaries returned just the action string.
    if (value is String) return WidgetLaunchAction(value);
    if (value is! Map || value['action'] is! String) return null;
    final id = value['calendarId'];
    return WidgetLaunchAction(
      value['action'] as String,
      calendarId: id is String && id.isNotEmpty ? id : null,
      date: DateTime.tryParse('${value['date']}'),
    );
  }
}

class WidgetBridge {
  static const _channel = MethodChannel('auto_scheduler/widgets');
  static final action = ValueNotifier<WidgetLaunchAction?>(null);
  static String? _lastSnapshot;
  static Future<void> _writes = Future.value();
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    if (!supported) return;
    _lastSnapshot = null;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetAction') {
        await _takeAction();
      }
    });
    await _takeAction();
  }

  static Future<void> _takeAction() async {
    try {
      final pending = WidgetLaunchAction.fromNative(
        await _channel.invokeMethod<dynamic>('takeLaunchAction'),
      );
      if (pending != null) action.value = pending;
    } on PlatformException {
      // A widget handoff must not prevent the workspace from opening.
    } on MissingPluginException {
      /* Older native binary: no widget channel. */
    }
  }

  @visibleForTesting
  static Map<String, dynamic> snapshot(WorkspaceStore store) {
    final shareDetails =
        store.profile['widgetEventDetails'] == true && store.error == null;
    final hidden = store.profile['hiddenCalendars'] as List? ?? [];
    final visible =
        store.calendars
            .where(
              (c) =>
                  shareDetails &&
                  !hidden.contains(c.id) &&
                  c.data['archived'] != true &&
                  c.access(store.uid).allows(CalendarAbility.viewDetails),
            )
            .toList();
    final ids = visible.map((c) => c.id).toSet();
    final events =
        store.events.where((event) => ids.contains(event.schedulerID)).toList();
    // Bound the persisted preview, favoring events nearest today.
    final now = DateTime.now();
    events.sort(
      (a, b) =>
          a.date.difference(now).abs().compareTo(b.date.difference(now).abs()),
    );
    return {
      'signedIn': store.uid.isNotEmpty,
      'shareDetails': shareDetails,
      'fromCache': store.fromCache,
      'syncError': store.error != null,
      'limited': events.length > 500,
      'calendars': [
        for (final calendar in visible)
          {'id': calendar.id, 'name': calendar.name},
      ],
      'events': [
        for (final event in events.take(500))
          {
            'calendarId': event.schedulerID,
            'title': event.title,
            'start': event.date.millisecondsSinceEpoch,
            'end': event.displayEnd.millisecondsSinceEpoch,
            'allDay': event.allDay,
          },
      ],
    };
  }

  static Future<void> update(WorkspaceStore store) {
    if (!supported) return Future.value();
    return _write(store.uid, jsonEncode(snapshot(store)));
  }

  static Future<void> _write(String uid, String snapshot) {
    // Serialize updates so sign-out/privacy changes cannot be overtaken by an
    // older in-flight snapshot.
    _writes = _writes.then((_) async {
      final signature = '$uid:$snapshot';
      if (_lastSnapshot == signature) return;
      try {
        await _channel.invokeMethod<void>('update', {
          'uid': uid,
          'snapshot': snapshot,
        });
        _lastSnapshot = signature;
      } on PlatformException {
        /* Widget failure must not interrupt calendar sync. */
      } on MissingPluginException {
        /* Older native binary. */
      }
    });
    return _writes;
  }

  static Future<bool> pin(String kind) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('pin', {'kind': kind}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> clear() async {
    if (!supported) return;
    _lastSnapshot = null;
    await _write('', '{}');
  }
}
