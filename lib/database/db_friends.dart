import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:calendar/auth/user_Logged_data.dart';

final HiveService _hiveService = HiveService();

String _profileInitial(dynamic name) {
  final displayName = name?.toString().trim() ?? '';
  return displayName.isEmpty ? 'U' : displayName[0];
}

class FriendsDB {
  final FirebaseFirestore firestore = FirebaseFirestore.instance;
  String get _userId => _hiveService.getUserUuid();

  // Cache for friend IDs
  Set<String> _myFriendIds = {};
  Set<String> _pendingFriendIds = {};
  Set<String> _incomingFriendIds = {};
  bool _dataLoaded = false;
  String? _cachedUserId;

  // Constructor that loads friend IDs
  FriendsDB() {}

  // Load friend IDs in the background
  Future<void> _loadUserData() async {
    final userId = _userId;
    try {
      final DocumentSnapshot userDoc =
          await firestore.collection('users').doc(userId).get();

      final userData = userDoc.data() as Map<String, dynamic>?;
      if (!userDoc.exists || userData == null) {
        _myFriendIds = {};
        _pendingFriendIds = {};
        _incomingFriendIds = {};
        _dataLoaded = true;
        _cachedUserId = userId;
        return;
      }

      // Load friends
      if (userData.containsKey('friends')) {
        final List<dynamic> friendsData = userData['friends'] as List<dynamic>;
        _myFriendIds = friendsData.map((friend) => friend.toString()).toSet();
      } else {
        _myFriendIds = {};
      }

      // Load outgoing friend requests (pending)
      if (userData.containsKey('pendingFriends')) {
        final List<dynamic> pendingData =
            userData['pendingFriends'] as List<dynamic>;
        _pendingFriendIds =
            pendingData.map((friend) => friend.toString()).toSet();
      } else {
        _pendingFriendIds = {};
      }

      // Load incoming friend requests
      if (userData.containsKey('incomingInvites')) {
        final List<dynamic> incomingData =
            userData['incomingInvites'] as List<dynamic>;
        _incomingFriendIds =
            incomingData.map((friend) => friend.toString()).toSet();
      } else {
        _incomingFriendIds = {};
      }

      _dataLoaded = true;
      _cachedUserId = userId;
    } catch (e) {
      print('Error loading user data: $e');
      _myFriendIds = {};
      _pendingFriendIds = {};
      _incomingFriendIds = {};
      _dataLoaded = false;
      _cachedUserId = null;
    }
  }

  Future<List<Map<String, dynamic>>> getIncomingRequests() async {
    try {
      if (!_dataLoaded || _cachedUserId != _userId) {
        await _loadUserData();
      }

      // Get the current user's ID
      final String userId = _userId;

      // Fetch the current user's document
      final DocumentSnapshot userDoc =
          await firestore.collection('users').doc(userId).get();

      final userData = userDoc.data() as Map<String, dynamic>?;
      if (!userDoc.exists || userData == null) {
        return [];
      }

      // Extract the incoming invites array from the user document
      final List<dynamic> incomingData =
          userData['incomingInvites'] as List<dynamic>? ?? [];

      // Transform the data into the required format
      final List<Map<String, dynamic>> incomingRequests = [];

      for (var friendId in incomingData) {
        try {
          final friendDoc =
              await firestore
                  .collection('users')
                  .doc(friendId.toString())
                  .get();
          if (friendDoc.exists) {
            final friendData = friendDoc.data() as Map<String, dynamic>;
            incomingRequests.add({
              'id': friendId.toString(),
              'name': friendData['name'] ?? 'Unknown',
              'phoneNumber': friendData['phoneNumber'] ?? '',
              'email': friendData['email'] ?? '',
              'profileImage':
                  'https://via.placeholder.com/150?text=${_profileInitial(friendData['name'])}',
            });
          }
        } catch (e) {
          print('Error fetching incoming friendF data: $e');
        }
      }

      return incomingRequests;
    } catch (e) {
      print('Error fetching incoming requests: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getPendingRequests() async {
    try {
      if (!_dataLoaded || _cachedUserId != _userId) {
        await _loadUserData();
      }

      // Get the current user's ID
      final String userId = _userId;

      // Fetch the current user's document
      final DocumentSnapshot userDoc =
          await firestore.collection('users').doc(userId).get();

      final userData = userDoc.data() as Map<String, dynamic>?;
      if (!userDoc.exists || userData == null) {
        return [];
      }

      // Extract the pending friends array from the user document
      final List<dynamic> pendingData =
          userData['pendingFriends'] as List<dynamic>? ?? [];

      // Transform the data into the required format
      final List<Map<String, dynamic>> pendingRequests = [];

      for (var friendId in pendingData) {
        try {
          final friendDoc =
              await firestore
                  .collection('users')
                  .doc(friendId.toString())
                  .get();
          if (friendDoc.exists) {
            final friendData = friendDoc.data() as Map<String, dynamic>;
            pendingRequests.add({
              'id': friendId.toString(),
              'name': friendData['name'] ?? 'Unknown',
              'phoneNumber': friendData['phoneNumber'] ?? '',
              'email': friendData['email'] ?? '',
              'profileImage':
                  'https://via.placeholder.com/150?text=${_profileInitial(friendData['name'])}',
            });
          }
        } catch (e) {
          print('Error fetching pending friend data: $e');
        }
      }

      return pendingRequests;
    } catch (e) {
      print('Error fetching pending requests: $e');
      return [];
    }
  }

  Future<void> refreshUserData() async {
    _dataLoaded = false;
    return _loadUserData();
  }

  Future<List<Map<String, dynamic>>> getMyFriends(String userId) async {
    try {
      if (!_dataLoaded || _cachedUserId != _userId) {
        await _loadUserData();
      }

      // Get the current user's ID

      // Fetch the current user's document
      final DocumentSnapshot userDoc =
          await firestore.collection('users').doc(userId).get();

      final userData = userDoc.data() as Map<String, dynamic>?;
      if (!userDoc.exists ||
          userData == null ||
          !userData.containsKey('friends')) {
        return [];
      }

      // Extract the friends array from the user document
      final List<dynamic> friendsData = userData['friends'] as List<dynamic>;

      // Transform the data into the required format
      final List<Map<String, dynamic>> friends = [];

      for (var friendId in friendsData) {
        try {
          final friendDoc =
              await firestore
                  .collection('users')
                  .doc(friendId.toString())
                  .get();
          if (friendDoc.exists) {
            final friendData = friendDoc.data() as Map<String, dynamic>;
            friends.add({
              'id': friendId.toString(),
              'name': friendData['name'] ?? 'Unknown',
              'phoneNumber': friendData['phoneNumber'] ?? '',
              'email': friendData['email'] ?? '',
              'profileImage':
                  'https://via.placeholder.com/150?text=${_profileInitial(friendData['name'])}',
            });
          }
        } catch (e) {
          print('Error fetching friend data: $e');
        }
      }

      return friends;
    } catch (e) {
      print('Error fetching friends: $e');
      return [];
    }
  }

  /// Fetches all users who are not friends with the current user
  /// Returns a list of maps containing id, name, and phoneNumber
  /// Supports pagination and search
  Future<List<Map<String, dynamic>>> getNonFriends({
    String? searchQuery,
    int limit = 10,
    int page = 1,
  }) async {
    try {
      if (!_dataLoaded || _cachedUserId != _userId) {
        await _loadUserData();
      }

      // Get the current user's ID
      final String userId = _userId;

      // Fetch all users
      QuerySnapshot usersSnapshot = await firestore.collection('users').get();

      // Filter out friends and transform the data
      final List<Map<String, dynamic>> nonFriends = [];

      for (var doc in usersSnapshot.docs) {
        final String docId = doc.id;

        // Skip if this user is the current user or a friend
        if (docId == userId || _myFriendIds.contains(docId)) {
          continue;
        }

        // Extract user data
        final userData = doc.data() as Map<String, dynamic>;
        final String name = userData['name']?.toString() ?? 'Unknown';
        final String email = userData['email']?.toString() ?? '';

        // If searching, check if name or email contains the search query
        if (searchQuery != null && searchQuery.isNotEmpty) {
          final String searchLower = searchQuery.toLowerCase();
          if (!name.toLowerCase().contains(searchLower) &&
              !email.toLowerCase().contains(searchLower)) {
            continue;
          }
        }

        nonFriends.add({
          'id': docId,
          'name': name,
          'phoneNumber': userData['phoneNumber'] ?? '',
          'email': email,
          'profileImage': 'https://via.placeholder.com/150?text=${_profileInitial(name)}',
        });
      }

      // Apply pagination manually
      final int startIndex = (page - 1) * limit;
      final int endIndex = startIndex + limit;

      if (startIndex >= nonFriends.length) {
        return [];
      }

      return nonFriends.sublist(
        startIndex,
        endIndex > nonFriends.length ? nonFriends.length : endIndex,
      );
    } catch (e) {
      print('Error fetching non-friends: $e');
      return [];
    }
  }

  /// Adds a user as a friend
  Future<bool> addFriend(String friendId) async {
    try {
      final String userId = _userId;
      if (friendId == userId) return false;

      final userRef = firestore.collection('users').doc(userId);
      final friendRef = firestore.collection('users').doc(friendId);

      final friendDoc = await friendRef.get();
      final userDoc = await userRef.get();
      if (!friendDoc.exists || !userDoc.exists) return false;

      final batch = firestore.batch();
      batch.update(friendRef, {
        'incomingInvites': FieldValue.arrayUnion([userId]),
      });
      batch.update(userRef, {
        'pendingFriends': FieldValue.arrayUnion([friendId]),
      });
      await batch.commit();

      // Update local cache
      _pendingFriendIds.add(friendId);

      return true;
    } catch (e) {
      print('Error adding friend: $e');
      return false;
    }
  }

  Future<bool> acceptFriend(String friendId) async {
    try {
      final String userId = _userId;
      final userRef = firestore.collection('users').doc(userId);
      final friendRef = firestore.collection('users').doc(friendId);

      final userDoc = await userRef.get();
      final friendDoc = await friendRef.get();
      if (!userDoc.exists || !friendDoc.exists) return false;

      final batch = firestore.batch();
      batch.update(userRef, {
        'friends': FieldValue.arrayUnion([friendId]),
        'incomingInvites': FieldValue.arrayRemove([friendId]),
        'pendingFriends': FieldValue.arrayRemove([friendId]),
      });
      batch.update(friendRef, {
        'friends': FieldValue.arrayUnion([userId]),
        'pendingFriends': FieldValue.arrayRemove([userId]),
        'incomingInvites': FieldValue.arrayRemove([userId]),
      });
      await batch.commit();

      // Update local cache
      _myFriendIds.add(friendId);
      _pendingFriendIds.remove(friendId);
      _incomingFriendIds.remove(friendId);

      return true;
    } catch (e) {
      print('Error accepting friend: $e');
      return false;
    }
  }

  Future<bool> removeFriend(String friendId) async {
    try {
      final String userId = _userId;
      final userRef = firestore.collection('users').doc(userId);
      final friendRef = firestore.collection('users').doc(friendId);

      final userDoc = await userRef.get();
      if (!userDoc.exists) return false;
      final friendDoc = await friendRef.get();

      final batch = firestore.batch();
      final relationshipValues = [friendId];
      batch.update(userRef, {
        'friends': FieldValue.arrayRemove(relationshipValues),
        'pendingFriends': FieldValue.arrayRemove(relationshipValues),
        'incomingInvites': FieldValue.arrayRemove(relationshipValues),
      });

      if (friendDoc.exists) {
        final userValues = [userId];
        batch.update(friendRef, {
          'friends': FieldValue.arrayRemove(userValues),
          'pendingFriends': FieldValue.arrayRemove(userValues),
          'incomingInvites': FieldValue.arrayRemove(userValues),
        });
      }
      await batch.commit();

      // Update local cache
      _myFriendIds.remove(friendId);
      _pendingFriendIds.remove(friendId);
      _incomingFriendIds.remove(friendId);

      return true;
    } catch (e) {
      print('Error removing friend: $e');
      return false;
    }
  }

  bool isFriend(String userId) {
    return _myFriendIds.contains(userId);
  }

  // Check if a user has a pending friend request
  bool isPending(String userId) {
    return _pendingFriendIds.contains(userId);
  }

  // Check if a user has sent a friend request
  bool isIncoming(String userId) {
    return _incomingFriendIds.contains(userId);
  }

  Future<int> getFriendsCount() async {
    final doc = await firestore.collection('users').doc(_userId).get();

    if (doc.exists) {
      final data = doc.data() as Map<String, dynamic>;

      // Get the friends list safely
      final List<dynamic> friends = data['friends'] ?? [];

      return friends.length;
    }

    return 0; // Return 0 if the document doesn't exist
  }
}
