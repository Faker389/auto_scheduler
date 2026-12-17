import 'dart:async';
import 'package:calendar/models/calendar_access.dart';
import 'package:calendar/models/event.dart';
import 'package:calendar/theme/app_theme.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

class WorkspaceCalendar {
  final String id;
  final Map<String, dynamic> data;
  const WorkspaceCalendar(this.id, this.data);
  String get name => data['name']?.toString() ?? 'Untitled calendar';
  String get category => data['type']?.toString() ?? 'personal';
  Color get color => Color(
    int.tryParse('${data['themeColor']}') ?? AppTheme.violet.toARGB32(),
  );
  List<String> get members =>
      (data['members'] as List? ?? []).map((e) => '$e').toList();
  CalendarAccess access(String uid) => CalendarAccess.fromData(data, uid);
}

/// Owns one live subscription per accessible calendar. Events are cleared on
/// membership revocation and on listener errors, never retained as stale access.
class WorkspaceStore extends ChangeNotifier {
  final String uid;
  final FirebaseFirestore db;
  WorkspaceStore(this.uid, {FirebaseFirestore? firestore})
    : db = firestore ?? FirebaseFirestore.instance;

  Map<String, dynamic> profile = {};
  final Map<String, WorkspaceCalendar> _calendars = {};
  final Map<String, List<Event>> _events = {};
  final Map<String, StreamSubscription> _calendarSubscriptions = {};
  final Map<String, StreamSubscription> _eventSubscriptions = {};
  final Set<String> _waiting = {};
  StreamSubscription? _userSubscription;
  bool loading = true;
  bool fromCache = false;
  bool pendingWrites = false;
  String? error;
  bool _disposed = false;

  List<WorkspaceCalendar> get calendars {
    final result = _calendars.values.toList();
    final favorites = profile['favoriteCalendars'] as List? ?? [];
    final order = profile['calendarOrder'] as List? ?? [];
    result.sort((a, b) {
      final favorite =
          (favorites.contains(b.id) ? 1 : 0) -
          (favorites.contains(a.id) ? 1 : 0);
      if (favorite != 0) return favorite;
      final aIndex = order.indexOf(a.id);
      final bIndex = order.indexOf(b.id);
      final ordered =
          (aIndex < 0 ? order.length : aIndex) -
          (bIndex < 0 ? order.length : bIndex);
      return ordered != 0 ? ordered : a.name.compareTo(b.name);
    });
    return result;
  }

  List<Event> get events =>
      _events.values.expand((v) => v).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  List<Map<String, dynamic>> get invitations =>
      (profile['calendarInvitations'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<String> get contactRequests =>
      (profile['incomingInvites'] as List? ?? []).map((e) => '$e').toList();
  int get unreadCount => invitations.length + contactRequests.length;

  void start() {
    _userSubscription = db
        .collection('users')
        .doc(uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            profile = snapshot.data() ?? {};
            fromCache = snapshot.metadata.isFromCache;
            pendingWrites = snapshot.metadata.hasPendingWrites;
            error = null;
            final ids =
                (profile['schedulers'] as List? ?? []).map((e) => '$e').toSet();
            for (final id in _calendarSubscriptions.keys.toList()) {
              if (!ids.contains(id)) _remove(id);
            }
            for (final id in ids) {
              if (_calendarSubscriptions.containsKey(id)) continue;
              _waiting.add(id);
              _calendarSubscriptions[id] = db
                  .collection('schedulers')
                  .doc(id)
                  .snapshots()
                  .listen(
                    (doc) {
                      _waiting.remove(id);
                      final calendar = WorkspaceCalendar(id, doc.data() ?? {});
                      if (!doc.exists || !calendar.access(uid).isMember) {
                        _calendars.remove(id);
                        _events.remove(id);
                        _eventSubscriptions.remove(id)?.cancel();
                      } else {
                        _calendars[id] = calendar;
                        // Busy-only access needs a separate redacted server collection.
                        // Never fetch private event documents for this role.
                        if (!calendar
                            .access(uid)
                            .allows(CalendarAbility.viewDetails)) {
                          _events.remove(id);
                          _eventSubscriptions.remove(id)?.cancel();
                        } else {
                          _watchEvents(calendar);
                        }
                      }
                      loading = _waiting.isNotEmpty;
                      _notify();
                    },
                    onError: (Object e) {
                      _waiting.remove(id);
                      _calendars.remove(id);
                      _events.remove(id);
                      _eventSubscriptions.remove(id)?.cancel();
                      loading = _waiting.isNotEmpty;
                      error =
                          'A calendar could not be loaded. Access may have changed.';
                      _notify();
                    },
                  );
            }
            loading = _waiting.isNotEmpty;
            _notify();
          },
          onError: (Object e) {
            loading = false;
            error =
                'Unable to sync your workspace. Check your connection and retry.';
            for (final id in _calendarSubscriptions.keys.toList()) {
              _remove(id);
            }
            _notify();
          },
        );
  }

  void _watchEvents(WorkspaceCalendar calendar) {
    if (_eventSubscriptions.containsKey(calendar.id)) return;
    _eventSubscriptions[calendar.id] = db
        .collection('schedulers')
        .doc(calendar.id)
        .collection('events')
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            _events[calendar.id] =
                snapshot.docs
                    .map(
                      (doc) => Event.fromFirestoreData(
                        id: doc.id,
                        data: doc.data(),
                        schedulerID: calendar.id,
                        calendarName:
                            _calendars[calendar.id]?.name ?? calendar.name,
                      ),
                    )
                    .whereType<Event>()
                    .toList();
            pendingWrites = snapshot.metadata.hasPendingWrites;
            _notify();
          },
          onError: (Object e) {
            _events.remove(calendar.id);
            error = 'Events could not be synced. Retry to refresh your access.';
            _notify();
          },
        );
  }

  void _remove(String id) {
    _calendarSubscriptions.remove(id)?.cancel();
    _eventSubscriptions.remove(id)?.cancel();
    _calendars.remove(id);
    _events.remove(id);
    _waiting.remove(id);
  }

  Future<void> retry() async {
    await _userSubscription?.cancel();
    for (final id in _calendarSubscriptions.keys.toList()) {
      _remove(id);
    }
    loading = true;
    error = null;
    _notify();
    start();
  }

  Future<void> preference(String key, dynamic value) =>
      db.collection('users').doc(uid).update({key: value});

  Future<void> duplicateCalendar(WorkspaceCalendar calendar) async {
    final source =
        await db
            .collection('schedulers')
            .doc(calendar.id)
            .collection('events')
            .limit(401)
            .get();
    if (source.docs.length > 400) {
      throw StateError(
        'This calendar is too large to duplicate in one operation. Export it as ICS instead.',
      );
    }
    final id = 'scheduler_${const Uuid().v4()}';
    final destination = db.collection('schedulers').doc(id);
    final batch = db.batch();
    batch.set(destination, {
      'name': '${calendar.name} (copy)',
      'type': calendar.category,
      'themeColor': calendar.color.toARGB32().toString(),
      'ownerId': uid,
      'members': [uid],
      'taskPermission': [],
      'peoplePermission': [],
      'pendingRequest': [],
      'created_at': DateTime.now().toIso8601String(),
      'scheduler_id': id,
    });
    for (final doc in source.docs) {
      batch.set(destination.collection('events').doc(doc.id), {
        ...doc.data(),
        'createdBy': uid,
        'updatedBy': uid,
        'revision': 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.update(db.collection('users').doc(uid), {
      'schedulers': FieldValue.arrayUnion([id]),
    });
    await batch.commit();
  }

  Future<void> saveEvent({
    required String calendarId,
    required String id,
    required String title,
    required DateTime start,
    required DateTime end,
    String notes = '',
    String location = '',
    bool allDay = false,
    int reminder = 0,
    ImportanceLevel priority = ImportanceLevel.medium,
    Event? original,
  }) async {
    if (title.trim().isEmpty ||
        title.trim().length > 200 ||
        !end.isAfter(start)) {
      throw StateError('Enter a title and an end time after the start.');
    }
    final calendarRef = db.collection('schedulers').doc(calendarId);
    final eventRef = calendarRef.collection('events').doc(id);
    await db.runTransaction((transaction) async {
      final calendar = await transaction.get(calendarRef);
      final current = await transaction.get(eventRef);
      final access = CalendarAccess.fromData(calendar.data() ?? {}, uid);
      if (original == null) {
        if (!access.allows(CalendarAbility.createEvents)) {
          throw StateError('You no longer have permission to create events.');
        }
        // A stable request ID makes a retried creation idempotent.
        if (current.exists) {
          if (current.data()?['createdBy'] == uid &&
              current.data()?['title'] == title.trim() &&
              current.data()?['startUtc'] == start.toUtc().toIso8601String() &&
              current.data()?['endUtc'] == end.toUtc().toIso8601String())
            return;
          throw StateError('This event ID is already in use.');
        }
      } else {
        if (!current.exists) throw StateError('This event was deleted.');
        if (!access.canEdit('${current.data()?['createdBy']}', uid)) {
          throw StateError('You no longer have permission to edit this event.');
        }
        if ((current.data()?['revision'] ?? 0) != original.revision) {
          throw StateError(
            'Someone changed this event. Reopen it to see their changes.',
          );
        }
      }
      final data = <String, dynamic>{
        'title': title.trim(),
        'description': notes.trim(),
        'date': DateFormat('yyyy-MM-dd').format(start),
        'hour': DateFormat('HH:mm').format(start),
        'startUtc': start.toUtc().toIso8601String(),
        'endUtc': end.toUtc().toIso8601String(),
        'timezone': start.timeZoneName,
        'utcOffsetMinutes': start.timeZoneOffset.inMinutes,
        'allDay': allDay,
        'location': location.trim(),
        'priority': priority.name,
        'isNotified': reminder > 0,
        'reminderMinutes': reminder,
        'timeBeforeNotify':
            reminder > 0
                ? DateFormat(
                  'yyyy-MM-dd HH:mm',
                ).format(start.subtract(Duration(minutes: reminder)))
                : '',
        'createdBy': current.data()?['createdBy'] ?? uid,
        'updatedBy': uid,
        'updatedAt': FieldValue.serverTimestamp(),
        'revision': original == null ? 1 : original.revision + 1,
      };
      transaction.set(eventRef, data, SetOptions(merge: true));
    });
  }

  Future<void> deleteEvent(Event event) async {
    final calendarRef = db.collection('schedulers').doc(event.schedulerID);
    final ref = calendarRef.collection('events').doc(event.id);
    await db.runTransaction((transaction) async {
      final calendar = await transaction.get(calendarRef);
      final current = await transaction.get(ref);
      if (!current.exists) return;
      final access = CalendarAccess.fromData(calendar.data() ?? {}, uid);
      if (!access.canDelete('${current.data()?['createdBy']}', uid)) {
        throw StateError('You no longer have permission to delete this event.');
      }
      if ((current.data()?['revision'] ?? 0) != event.revision) {
        throw StateError('This event changed. Reopen it before deleting.');
      }
      transaction.delete(ref);
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _userSubscription?.cancel();
    for (final subscription in [
      ..._calendarSubscriptions.values,
      ..._eventSubscriptions.values,
    ]) {
      subscription.cancel();
    }
    super.dispose();
  }
}
