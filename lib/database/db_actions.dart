import 'package:calendar/models/event.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/models/calendar_access.dart';

final HiveService _hiveService = HiveService();

class DbActions {
  FirebaseFirestore get firestore => FirebaseFirestore.instance;
  String get userId => _hiveService.getUserUuid();
  Future<void> addUser(
    String id,
    String email,
    String name,
    String phoneNumber,
  ) async {
    await firestore.collection('users').doc(id).set({
      'email': email,
      'friends': [],
      'incomingInvites': [],
      'pendingFriends': [],
      'plan': 'default',
      'schedulers': [],
      'phoneNumber': phoneNumber,
      'name': name,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<Map<String, dynamic>>> getUserCalendars() async {
    final userId = _hiveService.getUserUuid();
    try {
      final userDoc = await firestore.collection('users').doc(userId).get();
      if (!userDoc.exists) {
        return [];
      }

      final userData = userDoc.data() as Map<String, dynamic>;
      final schedulers = userData['schedulers'] as List<dynamic>? ?? [];

      List<Map<String, dynamic>> calendars = [];

      for (var schedulerId in schedulers) {
        final schedulerDoc =
            await firestore
                .collection('schedulers')
                .doc(schedulerId.toString())
                .get();

        if (schedulerDoc.exists) {
          final schedulerData = schedulerDoc.data() as Map<String, dynamic>;
          calendars.add({
            'scheduler_id': schedulerId.toString(),
            'name': schedulerData['name'] ?? 'Unnamed Calendar',
            'type': schedulerData['type'] ?? 'personal',
            'created_at': schedulerData['created_at'] ?? 'Unknown date',
          });
        }
      }

      return calendars;
    } catch (e) {
      return [];
    }
  }

  Future<DocumentSnapshot> getUser(String userID) async {
    final DocumentSnapshot userDoc =
        await firestore.collection('users').doc(userID).get();
    return userDoc;
  }

  Future<void> addScheduler(
    String schedulerId,
    Map<String, dynamic> data,
  ) async {
    try {
      final schedulerRef = firestore.collection('schedulers').doc(schedulerId);
      final userRef = firestore.collection('users').doc(userId);
      final batch = firestore.batch();

      batch.set(schedulerRef, data);
      batch.update(userRef, {
        'schedulers': FieldValue.arrayUnion([schedulerId]),
      });
      await batch.commit();
    } catch (e) {
      print('Error adding scheduler: $e');
      throw e;
    }
  }

  Future<void> cancelCalendarInvitation(
    String schedulerId,
    String userId,
  ) async {
    final calendarRef = firestore.collection('schedulers').doc(schedulerId);
    final userRef = firestore.collection('users').doc(userId);
    await firestore.runTransaction((tx) async {
      final calendar = await tx.get(calendarRef);
      final user = await tx.get(userRef);
      if (calendar.exists) {
        tx.update(calendarRef, {
          'pendingRequest': FieldValue.arrayRemove([userId]),
          'pendingInvitations': FieldValue.arrayRemove([userId]),
        });
      }
      if (user.exists) {
        final invitations = List<dynamic>.from(
          user.data()?['calendarInvitations'] as List? ?? [],
        );
        invitations.removeWhere(
          (item) => item is Map && item['schedulerId'] == schedulerId,
        );
        tx.update(userRef, {'calendarInvitations': invitations});
      }
    });
  }

  Future<void> updateCalendarPermissions(
    String schedulerId,
    String permissionType,
    List<String> userIds,
  ) async {
    try {
      // Validate permission type
      if (permissionType != 'taskPermission' &&
          permissionType != 'peoplePermission') {
        throw Exception('Invalid permission type');
      }

      // Update the scheduler document
      await firestore.collection('schedulers').doc(schedulerId).update({
        permissionType: userIds,
      });
    } catch (e) {
      print('Error updating calendar permissions: $e');
      throw e;
    }
  }

  Future<void> deleteCalendar(String schedulerId) async {
    final ref = firestore.collection('schedulers').doc(schedulerId);
    final calendar = await ref.get();
    if (!calendar.exists) return;
    final data = calendar.data()!;
    if ((data['ownerId'] ?? data['ownerID']) != userId) {
      throw StateError('Only the owner can delete a calendar.');
    }
    final events = await ref.collection('events').limit(401).get();
    final userIds = <String>{
      userId,
      ...(data['members'] as List? ?? []).map((e) => '$e'),
      ...(data['pendingRequest'] as List? ?? []).map((e) => '$e'),
      ...(data['pendingInvitations'] as List? ?? []).map((e) => '$e'),
    };
    if (events.docs.length > 400 ||
        events.docs.length + userIds.length + 1 > 450) {
      throw StateError(
        'This calendar needs server-side deletion because of its size. Archive it to hide it safely.',
      );
    }
    final batch = firestore.batch();
    for (final id in userIds) {
      final user = await firestore.collection('users').doc(id).get();
      if (!user.exists) continue;
      final invites =
          (user.data()?['calendarInvitations'] as List? ?? [])
              .where(
                (item) => item is Map && item['schedulerId'] == schedulerId,
              )
              .toList();
      batch.update(user.reference, {
        'schedulers': FieldValue.arrayRemove([schedulerId]),
        if (invites.isNotEmpty)
          'calendarInvitations': FieldValue.arrayRemove(invites),
      });
    }
    for (final event in events.docs) {
      batch.delete(event.reference);
    }
    batch.delete(ref);
    await batch.commit();
  }

  Future<String> addEvent(
    String schedulerId,
    String title,
    String description,
    String date,
    String hour,
    bool isNotified,
    String timeBeforeNotify,
    String createdBy,
    ImportanceLevel priority, {
    int reminderMinutes = 0,
  }) async {
    final documentReference = await firestore
        .collection('schedulers')
        .doc(schedulerId)
        .collection('events')
        .add({
          'title': title,
          'description': description,
          'date': date,
          'hour': hour,
          'priority': priority.name,
          'isNotified': isNotified,
          'timeBeforeNotify': timeBeforeNotify,
          'reminderMinutes': reminderMinutes,
          'createdBy': createdBy,
        });

    return documentReference.id;
  }

  Future<void> updateEvent(String schedulerId, Event event) async {
    final eventDate = event.date;
    final date =
        '${eventDate.year}-${eventDate.month.toString().padLeft(2, '0')}-${eventDate.day.toString().padLeft(2, '0')}';
    final hour =
        '${eventDate.hour.toString().padLeft(2, '0')}:${eventDate.minute.toString().padLeft(2, '0')}';
    final isNotified = event.isNotified || event.reminderMinutes > 0;
    final reminderDateTime = eventDate.subtract(
      Duration(minutes: event.reminderMinutes),
    );
    final timeBeforeNotify =
        isNotified
            ? '${reminderDateTime.year}-${reminderDateTime.month.toString().padLeft(2, '0')}-${reminderDateTime.day.toString().padLeft(2, '0')} ${reminderDateTime.hour.toString().padLeft(2, '0')}:${reminderDateTime.minute.toString().padLeft(2, '0')}'
            : '';

    await firestore
        .collection('schedulers')
        .doc(schedulerId)
        .collection('events')
        .doc(event.id)
        .update({
          'title': event.title,
          'description': event.comment,
          'date': date,
          'hour': hour,
          'priority': event.importanceLevel.name,
          'isNotified': isNotified,
          'timeBeforeNotify': timeBeforeNotify,
          'reminderMinutes': isNotified ? event.reminderMinutes : 0,
        });
  }

  Future<void> deleteEvent(String schedulerId, String eventId) async {
    await firestore
        .collection('schedulers')
        .doc(schedulerId)
        .collection('events')
        .doc(eventId)
        .delete();
  }

  Future<Map<String, dynamic>?> getCalendarById(String schedulerId) async {
    try {
      final doc =
          await firestore.collection('schedulers').doc(schedulerId).get();
      if (doc.exists) {
        return doc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Error getting calendar: $e');
      return null;
    }
  }

  Future<void> updateCalendar(
    String schedulerId,
    Map<String, dynamic> data,
  ) async {
    try {
      await firestore.collection('schedulers').doc(schedulerId).update(data);
    } catch (e) {
      print('Error updating calendar: $e');
      throw e;
    }
  }

  Future<void> sendCalendarInvitation({
    required String schedulerId,
    required String friendId,
    required String calendarName,
    required String inviterId,
    required String inviterName,
  }) async {
    final friendRef = firestore.collection('users').doc(friendId);
    final schedulerRef = firestore.collection('schedulers').doc(schedulerId);

    await firestore.runTransaction((tx) async {
      final friend = await tx.get(friendRef);
      final calendar = await tx.get(schedulerRef);
      final data = calendar.data() ?? {};
      final access = CalendarAccess.fromData(data, userId);
      if (inviterId != userId ||
          !access.isMember ||
          (!access.allows(CalendarAbility.inviteMembers) &&
              !(data['peoplePermission'] as List? ?? []).contains(userId))) {
        throw StateError('You no longer have permission to invite members.');
      }
      if (!friend.exists || friend.data()?['allowInvitations'] == false) {
        throw StateError('This person is not available for invitations.');
      }
      if ((data['members'] as List? ?? []).contains(friendId)) {
        throw StateError('This person already belongs to the calendar.');
      }
      final invitations = List<dynamic>.from(
        friend.data()?['calendarInvitations'] as List? ?? [],
      );
      if (!invitations.any(
        (item) => item is Map && item['schedulerId'] == schedulerId,
      )) {
        invitations.add({
          'schedulerId': schedulerId,
          'calendarName': data['name'] ?? calendarName,
          'invitedBy': inviterId,
          'inviterName': inviterName,
          'timestamp': DateTime.now().toIso8601String(),
        });
      }
      tx.update(friendRef, {'calendarInvitations': invitations});
      tx.update(schedulerRef, {
        'pendingRequest': FieldValue.arrayUnion([friendId]),
      });
    });
  }

  Future<bool> acceptCalendarInvitation(
    String schedulerId,
    String userId,
  ) async {
    try {
      final calendarRef = firestore.collection('schedulers').doc(schedulerId);
      final userRef = firestore.collection('users').doc(userId);
      return await firestore.runTransaction((tx) async {
        final calendar = await tx.get(calendarRef);
        final user = await tx.get(userRef);
        if (!calendar.exists || !user.exists) return false;
        final data = calendar.data()!;
        final pending = [
          ...data['pendingRequest'] as List? ?? [],
          ...data['pendingInvitations'] as List? ?? [],
        ];
        if (!pending.contains(userId)) return false;
        final invitations = List<dynamic>.from(
          user.data()?['calendarInvitations'] as List? ?? [],
        );
        invitations.removeWhere(
          (item) => item is Map && item['schedulerId'] == schedulerId,
        );
        tx.update(calendarRef, {
          'members': FieldValue.arrayUnion([userId]),
          'pendingRequest': FieldValue.arrayRemove([userId]),
          'pendingInvitations': FieldValue.arrayRemove([userId]),
        });
        tx.update(userRef, {
          'schedulers': FieldValue.arrayUnion([schedulerId]),
          'calendarInvitations': invitations,
        });
        return true;
      });
    } catch (e) {
      print('Error accepting calendar invitation: $e');
      return false;
    }
  }

  Future<void> _addSchedulerToUser(String userId, String schedulerId) async {
    try {
      final userDoc = await firestore.collection('users').doc(userId).get();

      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        List<dynamic> schedulers =
            userData['schedulers'] as List<dynamic>? ?? [];

        // Check if the scheduler ID is already in the list to avoid duplicates
        if (!schedulers.contains(schedulerId)) {
          // Add the new scheduler ID to the list
          schedulers.add(schedulerId);

          // Update the document with the modified list
          await firestore.collection('users').doc(userId).update({
            'schedulers': schedulers,
          });
          print('Added scheduler $schedulerId to user $userId');
        } else {
          print('Scheduler $schedulerId already exists for user $userId');
        }
      } else {
        print('User document does not exist for ID: $userId');
      }
    } catch (e) {
      print('Error adding scheduler to user: $e');
    }
  }

  Future<void> addCalendarMember(
    String schedulerId,
    String userId, {
    bool accepted = false,
  }) async {
    try {
      // Get the scheduler document
      final schedulerDoc =
          await firestore.collection('schedulers').doc(schedulerId).get();
      if (!schedulerDoc.exists) {
        throw Exception('Calendar not found');
      }

      final schedulerData = schedulerDoc.data() as Map<String, dynamic>;

      // If this is a pending invitation being accepted
      if (accepted) {
        // Remove from pending invitations
        List<dynamic> pendingRequests = schedulerData['pendingRequest'] ?? [];
        List<dynamic> pendingInvitations =
            schedulerData['pendingInvitations'] ?? [];
        pendingRequests.remove(userId);
        pendingInvitations.remove(userId);

        // Add to members
        List<dynamic> members = schedulerData['members'] ?? [];
        if (!members.contains(userId)) {
          members.add(userId);
        }

        // Update the scheduler document
        await firestore.collection('schedulers').doc(schedulerId).update({
          'members': members,
          'pendingRequest': pendingRequests,
          'pendingInvitations': pendingInvitations,
        });

        // Add scheduler to user's schedulers array
        await _addSchedulerToUser(userId, schedulerId);
      } else {
        // This is a direct add (for testing or admin purposes)
        List<dynamic> members = schedulerData['members'] ?? [];
        if (!members.contains(userId)) {
          members.add(userId);

          // Update the scheduler document
          await firestore.collection('schedulers').doc(schedulerId).update({
            'members': members,
          });

          // Add scheduler to user's schedulers array
          await _addSchedulerToUser(userId, schedulerId);
        }
      }

      // Invalidate caches
    } catch (e) {
      print('Error adding calendar member: $e');
      throw e;
    }
  }

  Future<void> removeCalendarMember(String schedulerId, String userId) async {
    final ref = firestore.collection('schedulers').doc(schedulerId);
    final userRef = firestore.collection('users').doc(userId);
    await firestore.runTransaction((tx) async {
      final calendar = await tx.get(ref);
      final user = await tx.get(userRef);
      final data = calendar.data() ?? {};
      final actor = CalendarAccess.fromData(data, this.userId);
      final target = CalendarAccess.fromData(data, userId);
      if (target.role == CalendarRole.owner ||
          (userId != this.userId &&
              (!actor.allows(CalendarAbility.managePermissions) ||
                  (target.role == CalendarRole.admin &&
                      actor.role != CalendarRole.owner)))) {
        throw StateError('You cannot remove this calendar member.');
      }
      final roles = Map<String, dynamic>.from(data['roles'] as Map? ?? {})
        ..remove(userId);
      final overrides = Map<String, dynamic>.from(
        data['permissionOverrides'] as Map? ?? {},
      )..remove(userId);
      tx.update(ref, {
        'members': FieldValue.arrayRemove([userId]),
        'taskPermission': FieldValue.arrayRemove([userId]),
        'peoplePermission': FieldValue.arrayRemove([userId]),
        'roles': roles,
        'permissionOverrides': overrides,
        'memberChangeTarget': userId,
      });
      if (user.exists)
        tx.update(userRef, {
          'schedulers': FieldValue.arrayRemove([schedulerId]),
        });
    });
  }
}
