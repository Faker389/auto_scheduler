import 'package:calendar/models/event.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:calendar/auth/user_Logged_data.dart';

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
    try {
      // Get the scheduler document
      final schedulerDoc =
          await firestore.collection('schedulers').doc(schedulerId).get();
      if (!schedulerDoc.exists) {
        throw Exception('Calendar not found');
      }

      final schedulerData = schedulerDoc.data() as Map<String, dynamic>;

      // Remove from pending invitations. pendingRequest is the canonical
      // field; pendingInvitations is cleaned as well for older documents.
      List<dynamic> pendingRequests = schedulerData['pendingRequest'] ?? [];
      List<dynamic> pendingInvitations =
          schedulerData['pendingInvitations'] ?? [];
      List<dynamic> taskPermission = schedulerData['taskPermission'] ?? [];
      List<dynamic> peoplePermission = schedulerData['peoplePermission'] ?? [];
      pendingRequests.remove(userId);
      pendingInvitations.remove(userId);
      taskPermission.remove(userId);
      peoplePermission.remove(userId);

      // Update the scheduler document
      await firestore.collection('schedulers').doc(schedulerId).update({
        'pendingRequest': pendingRequests,
        'pendingInvitations': pendingInvitations,
        'taskPermission': taskPermission,
        'peoplePermission': peoplePermission,
      });

      // Also remove from the user's calendar invitations
      final userDoc = await firestore.collection('users').doc(userId).get();
      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        List<dynamic> calendarInvitations =
            userData['calendarInvitations'] ?? [];

        // Find and remove the invitation for this calendar
        calendarInvitations.removeWhere(
          (invitation) =>
              invitation is Map<String, dynamic> &&
              invitation['schedulerId'] == schedulerId,
        );

        // Update the user document
        await firestore.collection('users').doc(userId).update({
          'calendarInvitations': calendarInvitations,
        });
      }
    } catch (e) {
      print('Error canceling calendar invitation: $e');
      throw e;
    }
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
    try {
      // Get members before deleting to update their user documents
      final schedulerDoc =
          await firestore.collection('schedulers').doc(schedulerId).get();
      if (schedulerDoc.exists) {
        final schedulerData = schedulerDoc.data() as Map<String, dynamic>;
        final members = schedulerData['members'] as List<dynamic>? ?? [];
        final pendingRequests =
            schedulerData['pendingRequest'] as List<dynamic>? ?? [];
        final pendingInvitations =
            schedulerData['pendingInvitations'] as List<dynamic>? ?? [];
        final pendingUserIds = <String>{
          ...pendingRequests.map((id) => id.toString()),
          ...pendingInvitations.map((id) => id.toString()),
        };

        // Remove scheduler from all members' schedulers arrays
        for (var memberId in members) {
          await _removeSchedulerFromUser(memberId.toString(), schedulerId);
        }

        // Remove outstanding invitations for the deleted calendar
        for (var pendingUserId in pendingUserIds) {
          final userDoc =
              await firestore.collection('users').doc(pendingUserId).get();
          if (userDoc.exists) {
            final userData = userDoc.data() as Map<String, dynamic>;
            final calendarInvitations =
                userData['calendarInvitations'] is List
                    ? List<dynamic>.from(
                      userData['calendarInvitations'] as List,
                    )
                    : <dynamic>[];
            calendarInvitations.removeWhere(
              (invitation) =>
                  invitation is Map && invitation['schedulerId'] == schedulerId,
            );
            await firestore.collection('users').doc(pendingUserId).update({
              'calendarInvitations': calendarInvitations,
            });
          }
        }
      }

      // Delete the scheduler document
      await firestore.collection('schedulers').doc(schedulerId).delete();

      // Delete all events in this calendar
      final eventsSnapshot =
          await firestore
              .collection('schedulers')
              .doc(schedulerId)
              .collection('events')
              .get();

      for (var doc in eventsSnapshot.docs) {
        await doc.reference.delete();
      }
    } catch (e) {
      print('Error deleting calendar: $e');
      throw e;
    }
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

    final friendDoc = await friendRef.get();
    if (!friendDoc.exists) {
      throw Exception('Invited user does not exist');
    }

    final friendData = friendDoc.data() as Map<String, dynamic>;
    final List<dynamic> calendarInvitations =
        friendData['calendarInvitations'] is List
            ? List<dynamic>.from(friendData['calendarInvitations'] as List)
            : <dynamic>[];

    final alreadyInvited = calendarInvitations.any(
      (invitation) =>
          invitation is Map && invitation['schedulerId'] == schedulerId,
    );

    if (!alreadyInvited) {
      calendarInvitations.add({
        'schedulerId': schedulerId,
        'calendarName': calendarName,
        'invitedBy': inviterId,
        'inviterName': inviterName,
        'timestamp': DateTime.now().toIso8601String(),
      });
    }

    final batch = firestore.batch();
    batch.update(friendRef, {'calendarInvitations': calendarInvitations});
    batch.update(schedulerRef, {
      'pendingRequest': FieldValue.arrayUnion([friendId]),
    });
    await batch.commit();
  }

  Future<bool> acceptCalendarInvitation(
    String schedulerId,
    String userId,
  ) async {
    try {
      // Get the scheduler document
      final schedulerDoc =
          await firestore.collection('schedulers').doc(schedulerId).get();
      if (!schedulerDoc.exists) {
        return false;
      }

      final schedulerData = schedulerDoc.data() as Map<String, dynamic>;

      // Check if user is in pending requests. pendingRequest is canonical;
      // pendingInvitations is accepted for older documents.
      List<dynamic> pendingRequests = schedulerData['pendingRequest'] ?? [];
      List<dynamic> pendingInvitations =
          schedulerData['pendingInvitations'] ?? [];
      if (!pendingRequests.contains(userId) &&
          !pendingInvitations.contains(userId)) {
        return false; // User not invited
      }

      // Remove from pending requests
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

      // Remove from user's calendar invitations
      final userDoc = await firestore.collection('users').doc(userId).get();
      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        List<dynamic> calendarInvitations =
            userData['calendarInvitations'] ?? [];

        // Find and remove the invitation for this calendar
        calendarInvitations.removeWhere(
          (invitation) =>
              invitation is Map<String, dynamic> &&
              invitation['schedulerId'] == schedulerId,
        );

        // Update the user document
        await firestore.collection('users').doc(userId).update({
          'calendarInvitations': calendarInvitations,
        });
      }

      // Invalidate caches

      return true;
    } catch (e) {
      print('Error accepting calendar invitation: $e');
      return false;
    }
  }

  Future<void> _removeSchedulerFromUser(
    String userId,
    String schedulerId,
  ) async {
    try {
      final userDoc = await firestore.collection('users').doc(userId).get();

      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        List<dynamic> schedulers =
            userData['schedulers'] as List<dynamic>? ?? [];

        if (schedulers.contains(schedulerId)) {
          schedulers.remove(schedulerId);
          await firestore.collection('users').doc(userId).update({
            'schedulers': schedulers,
          });
        }
      }
    } catch (e) {
      print('Error removing scheduler from user: $e');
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
    try {
      // Get the scheduler document
      final schedulerDoc =
          await firestore.collection('schedulers').doc(schedulerId).get();
      if (!schedulerDoc.exists) {
        throw Exception('Calendar not found');
      }

      final schedulerData = schedulerDoc.data() as Map<String, dynamic>;

      // Remove from members
      List<dynamic> members = schedulerData['members'] ?? [];
      members.remove(userId);

      // Remove from permissions
      List<dynamic> taskPermission = schedulerData['taskPermission'] ?? [];
      taskPermission.remove(userId);

      List<dynamic> peoplePermission = schedulerData['peoplePermission'] ?? [];
      peoplePermission.remove(userId);

      // Update the scheduler document
      await firestore.collection('schedulers').doc(schedulerId).update({
        'members': members,
        'taskPermission': taskPermission,
        'peoplePermission': peoplePermission,
      });

      // Remove scheduler from user's schedulers array
      await _removeSchedulerFromUser(userId, schedulerId);

      // Invalidate caches
    } catch (e) {
      print('Error removing calendar member: $e');
      throw e;
    }
  }
}
