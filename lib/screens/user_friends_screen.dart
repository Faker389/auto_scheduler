import 'package:calendar/screens/account_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/auth/user_Logged_data.dart';

class UserFriendsScreen extends StatefulWidget {
  final String userId;
  final String? username;

  const UserFriendsScreen({Key? key, required this.userId, this.username})
    : super(key: key);

  @override
  State<UserFriendsScreen> createState() => _UserFriendsScreenState();
}

class _UserFriendsScreenState extends State<UserFriendsScreen> {
  final FriendsDB _friendService = FriendsDB();
  final HiveService _hiveService = HiveService();

  List<dynamic> _userFriends = [];
  Set<String> _myFriendIds = {};
  Set<String> _myPendingIds = {};
  Set<String> _myIncomingIds = {};
  Set<String> _processingFriendIds = {};
  String? _currentUserId;
  String _username = '';
  bool _isLoading = true;
  bool _hasInternetConnection = true;

  @override
  void initState() {
    super.initState();
    _currentUserId = _hiveService.getUserUuid();
    _username = widget.username ?? 'User';
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final userFriends = await _friendService.getMyFriends(widget.userId);

      // If username wasn't provided, load the viewed user's document.
      if (widget.username == null) {
        final userDoc =
            await _friendService.firestore
                .collection('users')
                .doc(widget.userId)
                .get();
        if (userDoc.exists) {
          final userData = userDoc.data() as Map<String, dynamic>;
          _username = userData['name']?.toString() ?? 'User';
        }
      }

      // Load the signed-in user's relationship data to check statuses.
      if (_currentUserId != null) {
        await _friendService.refreshUserData();
        final myFriends = await _friendService.getMyFriends(_currentUserId!);
        _myFriendIds =
            myFriends.map((friend) => friend['id'] as String).toSet();

        final myPendingRequests = await _friendService.getPendingRequests();
        _myPendingIds =
            myPendingRequests.map((friend) => friend['id'] as String).toSet();

        final myIncomingRequests = await _friendService.getIncomingRequests();
        _myIncomingIds =
            myIncomingRequests.map((friend) => friend['id'] as String).toSet();
      }

      setState(() {
        _userFriends = userFriends;
        _hasInternetConnection = true;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading data: $e');
      setState(() {
        _hasInternetConnection = false;
        _isLoading = false;
      });
    }
  }

  Future<void> _sendFriendRequest(dynamic user) async {
    if (_currentUserId == null) return;

    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.addFriend(user['id']);

      if (success) {
        setState(() {
          _myPendingIds.add(user['id']);
          _processingFriendIds.remove(user['id']);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Friend request sent to ${user['name']}'),
            backgroundColor: const Color(0xFF6C63FF),
          ),
        );
      } else {
        setState(() {
          _processingFriendIds.remove(user['id']);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send friend request. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error sending friend request: $e');
      setState(() {
        _processingFriendIds.remove(user['id']);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('An error occurred. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _cancelFriendRequest(dynamic user) async {
    if (_currentUserId == null) return;

    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.removeFriend(user['id']);

      if (success) {
        setState(() {
          _myPendingIds.remove(user['id']);
          _processingFriendIds.remove(user['id']);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Friend request to ${user['name']} canceled'),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        setState(() {
          _processingFriendIds.remove(user['id']);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to cancel friend request. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error canceling friend request: $e');
      setState(() {
        _processingFriendIds.remove(user['id']);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('An error occurred. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _acceptFriendRequest(dynamic user) async {
    if (_currentUserId == null) return;

    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.acceptFriend(user['id']);

      if (success) {
        setState(() {
          _myIncomingIds.remove(user['id']);
          _myFriendIds.add(user['id']);
          _processingFriendIds.remove(user['id']);
        });

        // Update local storage
        await _hiveService.addFriendToList(user['id']);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('You are now friends with ${user['name']}'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        setState(() {
          _processingFriendIds.remove(user['id']);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to accept friend request. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error accepting friend request: $e');
      setState(() {
        _processingFriendIds.remove(user['id']);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('An error occurred. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0F0E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F0E17),
        elevation: 0,
        title: Text(
          "$_username's Friends",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body:
          !_hasInternetConnection
              ? _buildNoInternetView()
              : _isLoading
              ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
              )
              : _userFriends.isEmpty
              ? _buildEmptyView()
              : _buildFriendsList(),
    );
  }

  Widget _buildNoInternetView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wifi_off, size: 64, color: Colors.white.withOpacity(0.5)),
          const SizedBox(height: 16),
          const Text(
            "No internet connection",
            style: TextStyle(fontSize: 18, color: Colors.white70),
          ),
          const SizedBox(height: 8),
          Text(
            "Please check your connection and try again",
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.5),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loadData,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text("Retry"),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.people_outline,
            size: 64,
            color: Colors.white.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          Text(
            "$_username doesn't have any friends yet",
            style: const TextStyle(fontSize: 18, color: Colors.white70),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildFriendsList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _userFriends.length,
      itemBuilder: (context, index) {
        final friend = _userFriends[index];
        final bool isAlreadyMyFriend = _myFriendIds.contains(friend['id']);
        final bool isPendingRequest = _myPendingIds.contains(friend['id']);
        final bool isIncomingRequest = _myIncomingIds.contains(friend['id']);
        final bool isProcessing = _processingFriendIds.contains(friend['id']);
        final bool isCurrentUser = _currentUserId == friend['id'];

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder:
                      (context) =>
                          isCurrentUser
                              ? const AccountPage()
                              : AccountPage(userId: friend['id']),
                ),
              ).then((_) {
                // Refresh data when returning from account page
                _loadData();
              });
            },
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: const Color(0xFF6C63FF).withOpacity(0.2),
                backgroundImage: NetworkImage(
                  friend['profileImage'] ??
                      'https://via.placeholder.com/150?text=${friend['name'][0]}',
                ),
              ),
              title: Text(
                friend['name'],
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              subtitle: Text(
                friend['phoneNumber'] ?? '',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 14,
                ),
              ),
              trailing:
                  isProcessing
                      ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                      : isCurrentUser
                      ? const Text(
                        "You",
                        style: TextStyle(
                          color: Colors.white70,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                      : isAlreadyMyFriend
                      ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "Friend",
                              style: TextStyle(
                                color: Colors.green,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.check_circle,
                              color: Colors.green,
                              size: 16,
                            ),
                          ],
                        ),
                      )
                      : isPendingRequest
                      ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              "Pending",
                              style: TextStyle(
                                color: Colors.orange,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.cancel,
                              color: Colors.red,
                              size: 20,
                            ),
                            onPressed: () => _cancelFriendRequest(friend),
                          ),
                        ],
                      )
                      : isIncomingRequest
                      ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.check_circle,
                              color: Colors.green,
                            ),
                            onPressed: () => _acceptFriendRequest(friend),
                            tooltip: "Accept",
                          ),
                          IconButton(
                            icon: const Icon(Icons.cancel, color: Colors.red),
                            onPressed: () => _cancelFriendRequest(friend),
                            tooltip: "Reject",
                          ),
                        ],
                      )
                      : ElevatedButton(
                        onPressed: () => _sendFriendRequest(friend),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6C63FF),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                        ),
                        child: const Text("Add Friend"),
                      ),
            ),
          ),
        );
      },
    );
  }
}
