import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:calendar/widgets/shared_menu.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/screens/user_friends_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:calendar/screens/friend_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AccountPage extends StatefulWidget {
  final String userId;
  final bool viewOnly;

  const AccountPage({Key? key, this.userId = '', this.viewOnly = false})
    : super(key: key);

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final DbActions _dbActions = DbActions();
  final HiveService _hiveService = HiveService();
  final FriendsDB _friendService = FriendsDB();

  String userName = "";
  String userEmail = "";
  String userPhone = "";
  int friendsCount = 0;
  String profileImageUrl = "https://via.placeholder.com/150?text=JD";
  late DocumentSnapshot? user;
  late Map<String, dynamic> userMap;
  String? currentUserId;
  bool isCurrentUser = false;
  bool isAlreadyFriend = false;
  bool isAddingFriend = false;
  bool isRemovingFriend = false;
  bool hasIncomingFriendRequest = false;
  bool hasOutgoingFriendRequest = false;

  // Email dialog controllers
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    currentUserId = _hiveService.getUserUuid();
    isCurrentUser = widget.userId.isEmpty || widget.userId == currentUserId;
    _loadUserData();
  }

  String _profileInitial(String name) {
    final trimmedName = name.trim();
    return trimmedName.isEmpty ? 'U' : trimmedName[0];
  }

  Future<void> _loadUserData() async {
    final friendC = await _friendService.getFriendsCount();
    if (isCurrentUser) {
      setState(() {
        userName = _hiveService.getName();
        userEmail = _hiveService.getUserEmail();
        userPhone = _hiveService.getPhoneNumber();
        friendsCount = friendC;
        profileImageUrl =
            'https://via.placeholder.com/150?text=${_profileInitial(userName)}';
      });
    } else {
      try {
        await _friendService.refreshUserData();
        user = await _dbActions.getUser(widget.userId);

        if (user == null || !user!.exists) {
          setState(() {
            userName = 'Unknown user';
            userEmail = '';
            userPhone = '';
            friendsCount = 0;
            profileImageUrl = 'https://via.placeholder.com/150?text=U';
          });
          return;
        }

        userMap = user!.data() as Map<String, dynamic>;
        final friendsData =
            userMap['friends'] is List
                ? userMap['friends'] as List<dynamic>
                : <dynamic>[];
        final pendingFriends =
            userMap['pendingFriends'] is List
                ? userMap['pendingFriends'] as List<dynamic>
                : <dynamic>[];
        final incomingInvites =
            userMap['incomingInvites'] is List
                ? userMap['incomingInvites'] as List<dynamic>
                : <dynamic>[];

        isAlreadyFriend = _friendService.isFriend(widget.userId);

        setState(() {
          hasIncomingFriendRequest = pendingFriends.contains(currentUserId);
          hasOutgoingFriendRequest = incomingInvites.contains(currentUserId);
          userName = userMap['name']?.toString() ?? 'Unknown';
          userEmail = userMap['email']?.toString() ?? '';
          userPhone = userMap['phoneNumber']?.toString() ?? '';
          friendsCount = friendsData.length;
          profileImageUrl =
              'https://via.placeholder.com/150?text=${_profileInitial(userName)}';
        });
      } catch (e) {
        print('Error loading user data: $e');
      }
    }
  }

  Future<void> _acceptFriendRequest() async {
    try {
      final success = await _friendService.acceptFriend(widget.userId);

      if (success) {
        await _hiveService.addFriendToList(widget.userId);
        setState(() {
          isAlreadyFriend = true;
          hasIncomingFriendRequest = false;
          friendsCount++;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('You are now friends with $userName'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to accept friend request. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error accepting friend request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('An error occurred. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _rejectFriendRequest() async {
    try {
      final success = await _friendService.removeFriend(widget.userId);

      if (success) {
        setState(() {
          hasIncomingFriendRequest = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Friend request from $userName rejected'),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to reject friend request. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error rejecting friend request: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('An error occurred. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendEmail(String subject, String message) async {
    final recipient = userEmail.trim();
    if (recipient.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This user does not have an email address.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final emailUri = Uri(
      scheme: 'mailto',
      path: recipient,
      queryParameters: {'subject': subject, 'body': message},
    );

    bool launched = false;
    try {
      launched = await launchUrl(emailUri);
    } catch (_) {
      launched = false;
    }
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          launched
              ? 'Opening your email app...'
              : 'Could not open an email app.',
        ),
        backgroundColor: launched ? const Color(0xFF6C63FF) : Colors.red,
      ),
    );
  }

  void _showEmailDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: const Color(0xFF1E1E2E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Send Email",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _titleController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: "Subject",
                    labelStyle: const TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF6C63FF)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF6C63FF)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Color(0xFF6C63FF),
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _messageController,
                  style: const TextStyle(color: Colors.white),
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: "Message",
                    labelStyle: const TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF6C63FF)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFF6C63FF)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Color(0xFF6C63FF),
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                      },
                      child: const Text(
                        "Cancel",
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        final subject = _titleController.text.trim();
                        final message = _messageController.text.trim();
                        Navigator.pop(context);
                        _sendEmail(subject, message);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF6C63FF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text("Send"),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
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

  Future<void> _addFriend() async {
    if (currentUserId == null || isCurrentUser || isAlreadyFriend) return;

    setState(() {
      isAddingFriend = true;
    });

    try {
      final success = await _friendService.addFriend(widget.userId);

      if (success) {
        setState(() {
          hasOutgoingFriendRequest = true;
          isAddingFriend = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Friend request sent to $userName"),
            backgroundColor: const Color(0xFF6C63FF),
          ),
        );
      } else {
        setState(() {
          isAddingFriend = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to add friend. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error adding friend: $e');
      setState(() {
        isAddingFriend = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _cancelFriendRequest() async {
    if (currentUserId == null || isCurrentUser || !hasOutgoingFriendRequest) {
      return;
    }

    setState(() {
      isRemovingFriend = true;
    });

    try {
      final success = await _friendService.removeFriend(widget.userId);
      if (success) {
        setState(() {
          hasOutgoingFriendRequest = false;
          isRemovingFriend = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Friend request to $userName canceled'),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        setState(() {
          isRemovingFriend = false;
        });
      }
    } catch (e) {
      setState(() {
        isRemovingFriend = false;
      });
    }
  }

  Future<void> _removeFriend() async {
    if (currentUserId == null || isCurrentUser || !isAlreadyFriend) return;

    setState(() {
      isRemovingFriend = true;
    });

    try {
      // Remove friend from database
      final success = await _friendService.removeFriend(widget.userId);

      if (success) {
        // Update local state
        setState(() {
          isAlreadyFriend = false;
          isRemovingFriend = false;
          // Update friend count
          friendsCount = friendsCount > 0 ? friendsCount - 1 : 0;
        });

        // Update local storage
        await _hiveService.removeFriendToList(widget.userId);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Removed $userName from your friends"),
            backgroundColor: Colors.red,
          ),
        );
      } else {
        setState(() {
          isRemovingFriend = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to remove friend. Please try again."),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error removing friend: $e');
      setState(() {
        isRemovingFriend = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An error occurred. Please try again."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _viewUserFriends() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            widget.userId == ""
                ? (context) => const FriendsPage()
                : (context) => UserFriendsScreen(
                  userId: isCurrentUser ? currentUserId! : widget.userId,
                  username: userName,
                ),
      ),
    ).then((_) {
      // Refresh data when returning from friends screen
      _loadUserData();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E2E),
        title: Text(
          isCurrentUser ? "Account" : userName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading:
            !isCurrentUser
                ? IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                )
                : null,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Color(0xFF1E1E2E),
          statusBarIconBrightness: Brightness.light,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu, color: Colors.white),
            onPressed: _showMenu,
          ),
        ],
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF6C63FF),
                          width: 3,
                        ),
                        image: DecorationImage(
                          image: NetworkImage(profileImageUrl),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: _viewUserFriends,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6C63FF).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.people,
                                  color: Color(0xFF6C63FF),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  "$friendsCount Friends",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!isCurrentUser) ...[
                          const SizedBox(width: 16),
                          isAlreadyFriend
                              ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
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
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    onPressed:
                                        isRemovingFriend ? null : _removeFriend,
                                    icon:
                                        isRemovingFriend
                                            ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.person_remove,
                                              size: 18,
                                            ),
                                    label: const Text("Remove"),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                              : hasIncomingFriendRequest
                              ? Row(
                                mainAxisSize: MainAxisSize.min, // Added this
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: () => _acceptFriendRequest(),
                                    icon:
                                        isAddingFriend
                                            ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.check_circle,
                                              color: Colors.white,
                                              size: 18,
                                            ),
                                    label: const Text("Accept"),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed:
                                        isRemovingFriend
                                            ? null
                                            : () => _rejectFriendRequest(),
                                    icon:
                                        isRemovingFriend
                                            ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                color: Colors.red,
                                                strokeWidth: 2,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.cancel,
                                              color: Colors.red,
                                              size: 18,
                                            ),
                                    label: const Text("Decline"),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      side: const BorderSide(color: Colors.red),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                              : hasOutgoingFriendRequest
                              ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.withOpacity(0.2),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text(
                                      'Request Pending',
                                      style: TextStyle(
                                        color: Colors.orange,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed:
                                        isRemovingFriend
                                            ? null
                                            : _cancelFriendRequest,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.orange,
                                      side: const BorderSide(
                                        color: Colors.orange,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                    child: const Text('Cancel'),
                                  ),
                                ],
                              )
                              : ElevatedButton.icon(
                                onPressed: isAddingFriend ? null : _addFriend,
                                icon:
                                    isAddingFriend
                                        ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        )
                                        : const Icon(
                                          Icons.person_add,
                                          size: 18,
                                        ),
                                label: const Text("Add Friend"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: Color(0xFF6C63FF),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                              ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              const Text(
                "Personal Information",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E2E),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.email, color: Color(0xFF6C63FF)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Email",
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                userEmail,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isCurrentUser)
                          IconButton(
                            icon: const Icon(
                              Icons.send,
                              color: Color(0xFF6C63FF),
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            alignment: Alignment.center,
                            onPressed: _showEmailDialog,
                          ),
                      ],
                      crossAxisAlignment: CrossAxisAlignment.center,
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Colors.white24),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Icon(Icons.phone, color: Color(0xFF6C63FF)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Phone",
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                userPhone,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isCurrentUser) ...[
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      // Save changes functionality
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Changes saved successfully!"),
                          backgroundColor: Color(0xFF6C63FF),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6C63FF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      "Save Changes",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
