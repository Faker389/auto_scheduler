import 'package:calendar/database/workspace_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class WidgetBridge {
  static const _channel = MethodChannel('auto_scheduler/widgets');
  static final action = ValueNotifier<String?>(null);
  static String? _lastSnapshot;
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetAction') {
        action.value = await _channel.invokeMethod<String>('takeLaunchAction');
      }
    });
    try {
      final pending = await _channel.invokeMethod<String>('takeLaunchAction');
      if (pending != null) action.value = pending;
    } on MissingPluginException {
      /* Older native binary: no widget channel. */
    }
  }

  static Future<void> update(WorkspaceStore store) async {
    if (!supported) return;
    final shareDetails =
        store.profile['widgetEventDetails'] == true && store.error == null;
    final hidden = store.profile['hiddenCalendars'] as List? ?? [];
    final visible =
        store.calendars
            .where((c) => c.data['archived'] != true)
            .map((c) => c.id)
            .toSet();
    final upcoming =
        store.events
            .where(
              (event) =>
                  !hidden.contains(event.schedulerID) &&
                  visible.contains(event.schedulerID) &&
                  event.displayEnd.isAfter(DateTime.now()),
            )
            .take(3)
            .toList();
    final title =
        shareDetails
            ? upcoming.isEmpty
                ? 'No upcoming events'
                : '${DateFormat('EEE HH:mm').format(upcoming.first.date)} · ${upcoming.first.title}'
            : 'Speak it. Schedule it. Share it.';
    final agenda =
        shareDetails
            ? '${upcoming.skip(1).map((e) => '${DateFormat('EEE HH:mm').format(e.date)} · ${e.title}').join('\n')}\nOpen to refresh your schedule'
            : 'Enable event details in Profile to show your agenda here.';
    final snapshot = '$title\n$agenda';
    if (_lastSnapshot == snapshot) return;
    try {
      await _channel.invokeMethod<void>('update', {
        'title': title,
        'agenda': agenda,
      });
      _lastSnapshot = snapshot;
    } on PlatformException {
      /* Widget failure must not interrupt calendar sync. */
    } on MissingPluginException {
      /* Older native binary. */
    }
  }

  static Future<void> clear() async {
    if (!supported) return;
    _lastSnapshot = null;
    try {
      await _channel.invokeMethod<void>('update', {
        'title': 'Sign in to see your schedule',
        'agenda': '',
      });
    } on PlatformException {
      /* Native storage is unavailable. */
    } on MissingPluginException {
      /* Older native binary. */
    }
  }
}
