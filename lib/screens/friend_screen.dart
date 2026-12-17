import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/widgets/shared_menu.dart';
import 'dart:async';
import 'package:calendar/screens/account_screen.dart';

class FriendsPage extends StatefulWidget {
  const FriendsPage({Key? key}) : super(key: key);

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _myFriendsSearchController =
      TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FriendsDB _friendService = FriendsDB();
  final HiveService _hiveService = HiveService();

  List<dynamic> _searchResults = [];
  List<dynamic> _myFriends = [];
  List<dynamic> _pendingRequests = [];
  List<dynamic> _incomingRequests = [];
  List<dynamic> _filteredMyFriends = [];
  List<dynamic> _filteredPendingRequests = [];
  List<dynamic> _filteredIncomingRequests = [];

  Set<String> _processingFriendIds = {};
  String? userID;

  bool _isSearching = false;
  bool _isLoadingMore = false;
  bool _hasMoreUsers = true;
  int _currentPage = 1;
  final int _usersPerPage = 10;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this); // Now 3 tabs
    userID = _hiveService.getUserUuid();

    _loadFriends();
    _loadPendingRequests();
    _loadIncomingRequests();

    _searchController.addListener(() {
      if (_searchController.text.isNotEmpty) {
        _searchUsers(_searchController.text);
      } else {
        // Clear search results when search field is empty
        setState(() {
          _searchResults = [];
          _isSearching = false;
          _currentPage = 1;
          _hasMoreUsers = false;
        });
      }
    });

    _myFriendsSearchController.addListener(() {
      _filterLists(_myFriendsSearchController.text);
    });

    _scrollController.addListener(_scrollListener);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _myFriendsSearchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollListener() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _hasMoreUsers &&
        _searchController.text.isNotEmpty) {
      _loadMoreUsers();
    }
  }

  Future<void> _searchUsers(String query) async {
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _currentPage = 1;
      _hasMoreUsers = true;
    });

    try {
      final nonFriends = await _friendService.getNonFriends(
        searchQuery: query,
        limit: _usersPerPage,
        page: _currentPage,
      );

      setState(() {
        _searchResults = nonFriends;
        _isSearching = false;
        _hasMoreUsers = nonFriends.length >= _usersPerPage;
      });
    } catch (e) {
      print('Error searching users: $e');
      setState(() {
        _isSearching = false;
      });
    }
  }

  Future<void> _loadMoreUsers() async {
    if (_isLoadingMore || !_hasMoreUsers || _searchController.text.isEmpty)
      return;

    setState(() {
      _isLoadingMore = true;
      _currentPage++;
    });

    try {
      final moreUsers = await _friendService.getNonFriends(
        searchQuery: _searchController.text,
        limit: _usersPerPage,
        page: _currentPage,
      );

      setState(() {
        _searchResults.addAll(moreUsers);
        _isLoadingMore = false;
        _hasMoreUsers = moreUsers.length >= _usersPerPage;
      });
    } catch (e) {
      print('Error loading more users: $e');
      setState(() {
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await _friendService.getMyFriends(
        _hiveService.getUserUuid(),
      );
      setState(() {
        _myFriends = friends;
        _filteredMyFriends = friends;
      });
    } catch (e) {
      print('Error loading friends: $e');
    }
  }

  Future<void> _loadPendingRequests() async {
    try {
      final pendingRequests = await _friendService.getPendingRequests();
      setState(() {
        _pendingRequests = pendingRequests;
        _filteredPendingRequests = pendingRequests;
      });
    } catch (e) {
      print('Error loading pending requests: $e');
    }
  }

  Future<void> _loadIncomingRequests() async {
    try {
      final incomingRequests = await _friendService.getIncomingRequests();
      setState(() {
        _incomingRequests = incomingRequests;
        _filteredIncomingRequests = incomingRequests;
      });
    } catch (e) {
      print('Error loading incoming requests: $e');
    }
  }

  Future<void> _sendFriendRequest(dynamic user) async {
    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.addFriend(user['id']);

      if (success) {
        // Add to pending requests
        setState(() {
          _pendingRequests.add({
            'id': user['id'],
            'name': user['name'],
            'email': user['email'],
            'phoneNumber': user['phoneNumber'] ?? '',
            'profileImage': user['profileImage'],
          });
          _filteredPendingRequests = _pendingRequests;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Friend request sent to ${user['name']}"),
            backgroundColor: const Color(0xFF6C63FF),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to send friend request. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error sending friend request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _processingFriendIds.remove(user['id']);
      });
    }
  }

  Future<void> _cancelFriendRequest(dynamic user) async {
    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.removeFriend(user['id']);

      if (success) {
        // Remove from pending requests
        setState(() {
          _pendingRequests.removeWhere(
            (request) => request['id'] == user['id'],
          );
          _filteredPendingRequests = _pendingRequests;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Friend request to ${user['name']} canceled"),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to cancel friend request. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error canceling friend request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _processingFriendIds.remove(user['id']);
      });
    }
  }

  Future<void> _acceptFriendRequest(dynamic user) async {
    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.acceptFriend(user['id']);

      if (success) {
        // Move from incoming requests to friends
        setState(() {
          _incomingRequests.removeWhere(
            (request) => request['id'] == user['id'],
          );
          _filteredIncomingRequests = _incomingRequests;

          // Add to friends list
          _myFriends.add(user);
          _filteredMyFriends = _myFriends;
        });

        // Update local storage
        await _hiveService.addFriendToList(user['id']);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("You are now friends with ${user['name']}"),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to accept friend request. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error accepting friend request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _processingFriendIds.remove(user['id']);
      });
    }
  }

  Future<void> _rejectFriendRequest(dynamic user) async {
    setState(() {
      _processingFriendIds.add(user['id']);
    });

    try {
      final success = await _friendService.removeFriend(user['id']);

      if (success) {
        // Remove from incoming requests
        setState(() {
          _incomingRequests.removeWhere(
            (request) => request['id'] == user['id'],
          );
          _filteredIncomingRequests = _incomingRequests;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Friend request from ${user['name']} rejected"),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to reject friend request. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error rejecting friend request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _processingFriendIds.remove(user['id']);
      });
    }
  }

  Future<void> _removeFriend(dynamic friend) async {
    setState(() {
      _processingFriendIds.add(friend['id']);
    });

    try {
      final success = await _friendService.removeFriend(friend['id']);

      if (success) {
        // Remove from friends list
        setState(() {
          _myFriends.removeWhere((item) => item['id'] == friend['id']);
          _filteredMyFriends = _myFriends;
        });

        // Update local storage
        await _hiveService.removeFriendToList(friend['id']);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Removed ${friend['name']} from your friends"),
            backgroundColor: Colors.red,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to remove friend. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error removing friend: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _processingFriendIds.remove(friend['id']);
      });
    }
  }

  void _filterLists(String query) {
    if (query.isEmpty) {
      setState(() {
        _filteredMyFriends = _myFriends;
        _filteredPendingRequests = _pendingRequests;
        _filteredIncomingRequests = _incomingRequests;
      });
    } else {
      final lowerQuery = query.toLowerCase();

      setState(() {
        _filteredMyFriends =
            _myFriends
                .where(
                  (friend) =>
                      friend['name'].toLowerCase().contains(lowerQuery) ||
                      (friend['email']?.toLowerCase().contains(lowerQuery) ??
                          false),
                )
                .toList();

        _filteredPendingRequests =
            _pendingRequests
                .where(
                  (friend) =>
                      friend['name'].toLowerCase().contains(lowerQuery) ||
                      (friend['email']?.toLowerCase().contains(lowerQuery) ??
                          false),
                )
                .toList();

        _filteredIncomingRequests =
            _incomingRequests
                .where(
                  (friend) =>
                      friend['name'].toLowerCase().contains(lowerQuery) ||
                      (friend['email']?.toLowerCase().contains(lowerQuery) ??
                          false),
                )
                .toList();
      });
    }
  }

  void _showMenu() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E2E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheetContext) {
        return SharedMenu(parentContext: context);
      },
    );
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
        centerTitle: true,
        title: const Text(
          "Friends",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu, color: Colors.white),
            onPressed: _showMenu,
          ),
        ],
      ),
      body: Column(
        children: [
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFF6C63FF),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withOpacity(0.5),
            indicatorWeight: 3,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.normal,
            ),
            tabs: [
              const Tab(text: "My Friends"),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text("Requests"),
                    if (_incomingRequests.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _incomingRequests.length.toString(),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Tab(text: "Find Friends"),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildMyFriendsTab(),
                _buildRequestsTab(),
                _buildFindFriendsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyFriendsTab() {
    return Column(
      children: [
        // Search Input
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _myFriendsSearchController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: "Search your friends...",
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
              prefixIcon: const Icon(Icons.search, color: Colors.white70),
              filled: true,
              fillColor: const Color(0xFF1E1E2E),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),

        // Friends List
        Expanded(
          child:
              _filteredMyFriends.isEmpty
                  ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.people_outline,
                          size: 64,
                          color: Colors.white.withOpacity(0.5),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "No friends yet",
                          style: TextStyle(fontSize: 18, color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Start adding friends to see them here",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  )
                  : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _filteredMyFriends.length,
                    itemBuilder: (context, index) {
                      final friend = _filteredMyFriends[index];
                      final bool isProcessing = _processingFriendIds.contains(
                        friend['id'],
                      );

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E2E),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            radius: 24,
                            backgroundColor: const Color(
                              0xFF6C63FF,
                            ).withOpacity(0.2),
                            backgroundImage: NetworkImage(
                              friend['profileImage'],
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
                            friend['email'] ?? '',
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
                                      color: Colors.red,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : IconButton(
                                    icon: const Icon(
                                      Icons.remove_circle,
                                      color: Colors.red,
                                    ),
                                    onPressed: () => _removeFriend(friend),
                                  ),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (context) =>
                                        AccountPage(userId: friend['id']),
                              ),
                            ).then((_) {
                              // Refresh data when returning from account page
                              _loadFriends();
                            });
                          },
                        ),
                      );
                    },
                  ),
        ),
      ],
    );
  }

  Widget _buildRequestsTab() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          // Search Input
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _myFriendsSearchController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: "Search requests...",
                hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                prefixIcon: const Icon(Icons.search, color: Colors.white70),
                filled: true,
                fillColor: const Color(0xFF1E1E2E),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),

          // Sub-tabs for Incoming and Outgoing
          TabBar(
            indicatorColor: const Color(0xFF6C63FF),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withOpacity(0.5),
            indicatorSize: TabBarIndicatorSize.label,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_downward, size: 16),
                    const SizedBox(width: 4),
                    const Text("Incoming"),
                    if (_filteredIncomingRequests.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _filteredIncomingRequests.length.toString(),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_upward, size: 16),
                    const SizedBox(width: 4),
                    const Text("Outgoing"),
                    if (_filteredPendingRequests.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade600,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _filteredPendingRequests.length.toString(),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              children: [
                // Incoming Requests
                _filteredIncomingRequests.isEmpty
                    ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.mail_outline,
                            size: 64,
                            color: Colors.white.withOpacity(0.5),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            "No incoming friend requests",
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    )
                    : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _filteredIncomingRequests.length,
                      itemBuilder: (context, index) {
                        final request = _filteredIncomingRequests[index];
                        final bool isProcessing = _processingFriendIds.contains(
                          request['id'],
                        );

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E1E2E),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: const Color(
                                0xFF6C63FF,
                              ).withOpacity(0.2),
                              backgroundImage: NetworkImage(
                                request['profileImage'],
                              ),
                            ),
                            title: Text(
                              request['name'],
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            subtitle: Text(
                              request['email'] ?? '',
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
                                    : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.check_circle,
                                            color: Colors.green,
                                          ),
                                          onPressed:
                                              () =>
                                                  _acceptFriendRequest(request),
                                          tooltip: "Accept",
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.cancel,
                                            color: Colors.red,
                                          ),
                                          onPressed:
                                              () =>
                                                  _rejectFriendRequest(request),
                                          tooltip: "Reject",
                                        ),
                                      ],
                                    ),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder:
                                      (context) =>
                                          AccountPage(userId: request['id']),
                                ),
                              ).then((_) {
                                // Refresh data when returning from account page
                                _loadIncomingRequests();
                              });
                            },
                          ),
                        );
                      },
                    ),

                // Outgoing Requests (Pending)
                _filteredPendingRequests.isEmpty
                    ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.hourglass_empty,
                            size: 64,
                            color: Colors.white.withOpacity(0.5),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            "No pending friend requests",
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    )
                    : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _filteredPendingRequests.length,
                      itemBuilder: (context, index) {
                        final request = _filteredPendingRequests[index];
                        final bool isProcessing = _processingFriendIds.contains(
                          request['id'],
                        );

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E1E2E),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: const Color(
                                0xFF6C63FF,
                              ).withOpacity(0.2),
                              backgroundImage: NetworkImage(
                                request['profileImage'],
                              ),
                            ),
                            title: Text(
                              request['name'],
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            subtitle: Text(
                              request['email'] ?? '',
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
                                    : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withOpacity(
                                              0.2,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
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
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.cancel,
                                            color: Colors.red,
                                          ),
                                          onPressed:
                                              () =>
                                                  _cancelFriendRequest(request),
                                          tooltip: "Cancel",
                                        ),
                                      ],
                                    ),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder:
                                      (context) =>
                                          AccountPage(userId: request['id']),
                                ),
                              ).then((_) {
                                // Refresh data when returning from account page
                                _loadPendingRequests();
                              });
                            },
                          ),
                        );
                      },
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFindFriendsTab() {
    return Column(
      children: [
        // Search Input
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: "Search for friends...",
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
              prefixIcon: const Icon(Icons.search, color: Colors.white70),
              filled: true,
              fillColor: const Color(0xFF1E1E2E),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),

        // Search Results
        Expanded(
          child:
              _isSearching
                  ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
                  )
                  : _searchResults.isEmpty && _searchController.text.isNotEmpty
                  ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: Colors.white.withOpacity(0.5),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "No users found",
                          style: TextStyle(fontSize: 18, color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Try a different search term",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  )
                  : _searchController.text.isEmpty
                  ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search,
                          size: 64,
                          color: Colors.white.withOpacity(0.5),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "Search for new friends",
                          style: TextStyle(fontSize: 18, color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Enter a name or email to find people",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  )
                  : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _searchResults.length + (_isLoadingMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _searchResults.length) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16.0),
                            child: CircularProgressIndicator(
                              color: Color(0xFF6C63FF),
                            ),
                          ),
                        );
                      }

                      final user = _searchResults[index];
                      final bool isInFriends = _myFriends.any(
                        (f) => f['id'] == user['id'],
                      );
                      final bool isPending = _pendingRequests.any(
                        (r) => r['id'] == user['id'],
                      );
                      final bool isIncoming = _incomingRequests.any(
                        (r) => r['id'] == user['id'],
                      );
                      final bool isProcessing = _processingFriendIds.contains(
                        user['id'],
                      );

                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) => AccountPage(
                                    userId: user['id'],
                                    viewOnly: true,
                                  ),
                            ),
                          ).then((_) {
                            // Refresh all data when returning from account page
                            _loadFriends();
                            _loadPendingRequests();
                            _loadIncomingRequests();
                          });
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E1E2E),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: const Color(
                                0xFF6C63FF,
                              ).withOpacity(0.2),
                              backgroundImage: NetworkImage(
                                user['profileImage'],
                              ),
                            ),
                            title: Text(
                              user['name'],
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            subtitle: Text(
                              user['email'] ?? '',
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
                                    : isInFriends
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
                                    : isPending
                                    ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withOpacity(
                                              0.2,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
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
                                          onPressed:
                                              () => _cancelFriendRequest(user),
                                        ),
                                      ],
                                    )
                                    : isIncoming
                                    ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.check_circle,
                                            color: Colors.green,
                                          ),
                                          onPressed:
                                              () => _acceptFriendRequest(user),
                                          tooltip: "Accept",
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.cancel,
                                            color: Colors.red,
                                          ),
                                          onPressed:
                                              () => _rejectFriendRequest(user),
                                          tooltip: "Reject",
                                        ),
                                      ],
                                    )
                                    : ElevatedButton(
                                      onPressed: () => _sendFriendRequest(user),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFF6C63FF,
                                        ),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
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
                  ),
        ),
      ],
    );
  }
}
