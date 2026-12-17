import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

class CalendarSettingsPage extends StatefulWidget {
  final String schedulerId;
  final String calendarName;
  final String calendarType; // 'personal', 'shared', or 'team'

  const CalendarSettingsPage({
    Key? key,
    required this.schedulerId,
    required this.calendarName,
    required this.calendarType,
  }) : super(key: key);

  @override
  State<CalendarSettingsPage> createState() => _CalendarSettingsPageState();
}

class _CalendarSettingsPageState extends State<CalendarSettingsPage> {
  final DbActions _dbActions = DbActions();
  final FriendsDB _friendService = FriendsDB();
  final HiveService _hiveService = HiveService();

  // Calendar theme color
  Color _themeColor = const Color(0xFF6C63FF);

  // Priority colors
  Color _lowPriorityColor = Colors.green;
  Color _mediumPriorityColor = Colors.orange;
  Color _highPriorityColor = Colors.red;

  // Calendar members
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _availableFriends = [];

  // Loading states
  bool _isLoading = true;
  bool _isSaving = false;

  // Limits
  int get _memberLimit => widget.calendarType == 'team' ? 10 : 5;

  // Controller for calendar name
  late TextEditingController _nameController;

  // Add this variable to the state class
  List<Map<String, dynamic>> _pendingMembers = [];
  Map<String, dynamic>? _calendarData;

  // Add these variables to the state class
  bool _isOwner = false;
  bool _hasPeoplePermission = false;
  final Set<String> _expandedMemberIds = {};

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.calendarName);
    _loadCalendarData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _profileInitial(dynamic name) {
    final displayName = name?.toString().trim() ?? '';
    return displayName.isEmpty ? 'U' : displayName[0];
  }

  // Add this method to load pending invitations
  Future<void> _loadPendingInvitations() async {
    if (_calendarData == null) return;

    try {
      final pendingRequests =
          _calendarData!['pendingRequest'] as List<dynamic>? ?? [];
      final pendingInvitations =
          _calendarData!['pendingInvitations'] as List<dynamic>? ?? [];
      final pendingUserIds = <dynamic>{
        ...pendingRequests,
        ...pendingInvitations,
      };
      final List<Map<String, dynamic>> pendingMembers = [];

      for (var userId in pendingUserIds) {
        final userData = await _dbActions.getUser(userId.toString());
        if (userData.exists) {
          pendingMembers.add({
            'id': userId.toString(),
            'name': userData['name'] ?? 'Unknown',
            'email': userData['email'] ?? '',
            'profileImage':
                'https://via.placeholder.com/150?text=${_profileInitial(userData['name'])}',
            'isPending': true,
          });
        }
      }

      setState(() {
        _pendingMembers = pendingMembers;
      });
    } catch (e) {
      print('Error loading pending invitations: $e');
    }
  }

  // Add this method to load members
  Future<void> _loadMembers() async {
    if (_calendarData == null) return;

    try {
      final members = _calendarData!['members'] as List<dynamic>? ?? [];
      final List<Map<String, dynamic>> membersList = [];

      for (var userId in members) {
        final userData = await _dbActions.getUser(userId.toString());
        if (userData.exists) {
          membersList.add({
            'id': userId.toString(),
            'name': userData['name'] ?? 'Unknown',
            'email': userData['email'] ?? '',
            'profileImage':
                'https://via.placeholder.com/150?text=${_profileInitial(userData['name'])}',
          });
        }
      }

      setState(() {
        _members = membersList;
      });
    } catch (e) {
      print('Error loading members: $e');
    }
  }

  // Add this method to cancel a pending invitation
  Future<void> _cancelInvitation(Map<String, dynamic> member) async {
    try {
      await _dbActions.cancelCalendarInvitation(
        widget.schedulerId,
        member['id'],
      );

      setState(() {
        _pendingMembers.removeWhere((m) => m['id'] == member['id']);
        if (!_availableFriends.any((friend) => friend['id'] == member['id'])) {
          _availableFriends.add(member);
        }

        // Also update the calendar data
        if (_calendarData != null) {
          final pendingRequests =
              _calendarData!['pendingRequest'] as List<dynamic>? ?? [];
          final pendingInvitations =
              _calendarData!['pendingInvitations'] as List<dynamic>? ?? [];
          pendingRequests.remove(member['id']);
          pendingInvitations.remove(member['id']);
          _calendarData!['pendingRequest'] = pendingRequests;
          _calendarData!['pendingInvitations'] = pendingInvitations;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Invitation to ${member['name']} canceled'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      print('Error canceling invitation: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error canceling invitation: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Add this method to the _CalendarSettingsPageState class
  void _toggleMemberPermission(String memberId, String permissionType) {
    setState(() {
      // Get the current permissions
      List<dynamic> permissions = [];
      if (permissionType == 'taskPermission') {
        permissions = _calendarData?['taskPermission'] ?? [];
      } else if (permissionType == 'peoplePermission') {
        permissions = _calendarData?['peoplePermission'] ?? [];
      }

      // Toggle the permission
      if (permissions.contains(memberId)) {
        permissions.remove(memberId);
      } else {
        permissions.add(memberId);
      }

      // Update the local state
      if (_calendarData != null) {
        _calendarData![permissionType] = permissions;
      }
    });
  }

  // Update the _loadCalendarData method to check permissions
  Future<void> _loadCalendarData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Fetch calendar data
      final calendarData = await _dbActions.getCalendarById(widget.schedulerId);
      final String currentUserId = _hiveService.getUserUuid();

      if (calendarData != null) {
        // Check if current user is owner
        final bool isOwner =
            (calendarData['ownerId'] ?? calendarData['ownerID']) ==
            currentUserId;

        // Check if current user has people permission
        final List<dynamic> peoplePermission =
            calendarData['peoplePermission'] ?? [];
        final bool hasPeoplePermission = peoplePermission.contains(
          currentUserId,
        );

        setState(() {
          _calendarData = calendarData;
          _isOwner = isOwner;
          _hasPeoplePermission = hasPeoplePermission;

          // Set theme color
          if (calendarData.containsKey('themeColor')) {
            _themeColor = Color(int.parse(calendarData['themeColor']));
          }

          // Set priority colors
          if (calendarData.containsKey('priorityColors')) {
            final priorityColors =
                calendarData['priorityColors'] as Map<String, dynamic>;
            _lowPriorityColor = Color(
              int.parse(priorityColors['low'] ?? '0xFF00FF00'),
            );
            _mediumPriorityColor = Color(
              int.parse(priorityColors['medium'] ?? '0xFFFF9800'),
            );
            _highPriorityColor = Color(
              int.parse(priorityColors['high'] ?? '0xFFFF0000'),
            );
          }

          // Set name
          _nameController.text = calendarData['name'] ?? widget.calendarName;
        });

        // Load members
        await _loadMembers();

        // Load pending invitations
        await _loadPendingInvitations();

        // Only load friends if user is owner or has people permission
        if (_isOwner || _hasPeoplePermission) {
          await _loadFriends();
        }
      }
    } catch (e) {
      print('Error loading calendar data: $e');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await _friendService.getMyFriends(
        _hiveService.getUserUuid(),
      );

      // Filter out friends who are already members or have pending invitations
      final memberIds = _members.map((m) => m['id']).toSet();
      final pendingIds = _pendingMembers.map((m) => m['id']).toSet();
      final availableFriends =
          friends
              .where(
                (f) =>
                    !memberIds.contains(f['id']) &&
                    !pendingIds.contains(f['id']),
              )
              .toList();

      setState(() {
        _availableFriends = availableFriends;
      });
    } catch (e) {
      print('Error loading friends: $e');
    }
  }

  // Update the _saveChanges method to save permission changes
  Future<void> _saveChanges() async {
    setState(() {
      _isSaving = true;
    });

    try {
      // Prepare data to save
      final Map<String, dynamic> updateData = {
        'name': _nameController.text,
        'themeColor': _themeColor.value.toString(),
        'priorityColors': {
          'low': _lowPriorityColor.value.toString(),
          'medium': _mediumPriorityColor.value.toString(),
          'high': _highPriorityColor.value.toString(),
        },
        // Include the updated permissions
        'taskPermission': _calendarData?['taskPermission'] ?? [],
        'peoplePermission': _calendarData?['peoplePermission'] ?? [],
      };

      // Update calendar in database
      await _dbActions.updateCalendar(widget.schedulerId, updateData);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Calendar settings saved successfully'),
          backgroundColor: Color(0xFF6C63FF),
        ),
      );
    } catch (e) {
      print('Error saving calendar settings: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving settings: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isSaving = false;
      });
    }
  }

  void _showColorPicker(
    Color initialColor,
    Function(Color) onColorChanged,
    String title,
  ) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        Color pickedColor = initialColor;
        return AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: ColorPicker(
              pickerColor: initialColor,
              onColorChanged: (color) {
                pickedColor = color;
              },
              pickerAreaHeightPercent: 0.8,
              enableAlpha: false,
              displayThumbColor: true,
              paletteType: PaletteType.hsvWithHue,
              pickerAreaBorderRadius: const BorderRadius.all(
                Radius.circular(10),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            ElevatedButton(
              child: const Text('Select'),
              onPressed: () {
                onColorChanged(pickedColor);
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _inviteFriend(Map<String, dynamic> friend) async {
    if (_members.length + _pendingMembers.length >= _memberLimit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'You can only have $_memberLimit members in this calendar',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await _dbActions.sendCalendarInvitation(
        schedulerId: widget.schedulerId,
        friendId: friend['id'],
        calendarName: _nameController.text.trim(),
        inviterId: _hiveService.getUserUuid(),
        inviterName: _hiveService.getName(),
      );

      // Update local state
      setState(() {
        _pendingMembers.add(friend);
        _availableFriends.removeWhere((f) => f['id'] == friend['id']);
        if (_calendarData != null) {
          final pendingRequests = List<dynamic>.from(
            _calendarData!['pendingRequest'] as List<dynamic>? ?? [],
          );
          if (!pendingRequests.contains(friend['id'])) {
            pendingRequests.add(friend['id']);
          }
          _calendarData!['pendingRequest'] = pendingRequests;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Invitation sent to ${friend['name']}'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      print('Error inviting friend: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error inviting friend: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _removeMember(Map<String, dynamic> member) async {
    try {
      // Remove member from calendar
      await _dbActions.removeCalendarMember(widget.schedulerId, member['id']);

      // Update local state
      setState(() {
        _members.removeWhere((m) => m['id'] == member['id']);
        _availableFriends.add(member);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${member['name']} removed from calendar'),
          backgroundColor: const Color(0xFF6C63FF),
        ),
      );
    } catch (e) {
      print('Error removing member: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error removing member: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Add this method to toggle member permission visibility
  void _toggleMemberPermissionVisibility(String memberId) {
    setState(() {
      if (_expandedMemberIds.contains(memberId)) {
        _expandedMemberIds.remove(memberId);
      } else {
        _expandedMemberIds.add(memberId);
      }
    });
  }

  // Replace the _buildMemberItem method with this updated version
  Widget _buildMemberItem(Map<String, dynamic> member) {
    final isCurrentUser = member['id'] == _hiveService.getUserUuid();
    final calendarOwnerId =
        _calendarData?['ownerId'] ?? _calendarData?['ownerID'];
    final isOwner = calendarOwnerId == member['id'];
    final isExpanded = _expandedMemberIds.contains(member['id']);

    // Check if this member has permissions
    final hasTaskPermission = (_calendarData?['taskPermission'] ?? []).contains(
      member['id'],
    );
    final hasPeoplePermission = (_calendarData?['peoplePermission'] ?? [])
        .contains(member['id']);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          ListTile(
            leading: CircleAvatar(
              radius: 20,
              backgroundColor: _themeColor.withOpacity(0.2),
              backgroundImage: NetworkImage(member['profileImage']),
            ),
            title: Row(
              children: [
                Text(
                  member['name'],
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                if (isOwner)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _themeColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      "Owner",
                      style: TextStyle(
                        color: _themeColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Text(
              member['email'] ?? '',
              style: TextStyle(
                color: Colors.white.withOpacity(0.7),
                fontSize: 12,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Show remove button only if user is owner or has people permission and the member is not the owner
                if ((_isOwner || _hasPeoplePermission) &&
                    !isOwner &&
                    !isCurrentUser)
                  IconButton(
                    icon: const Icon(Icons.remove_circle, color: Colors.red),
                    onPressed: () => _removeMember(member),
                    iconSize: 20,
                  ),

                // Show arrow to expand/collapse permissions
                if (!isOwner) // Don't show arrow for owner as they have all permissions
                  IconButton(
                    icon: Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: Colors.white70,
                    ),
                    onPressed:
                        () => _toggleMemberPermissionVisibility(member['id']),
                    iconSize: 20,
                  ),
              ],
            ),
          ),

          // Only show permission toggles for non-owners when expanded
          if (!isOwner && isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Permissions:",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap:
                              _isOwner
                                  ? () => _toggleMemberPermission(
                                    member['id'],
                                    'taskPermission',
                                  )
                                  : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  hasTaskPermission
                                      ? _themeColor.withOpacity(0.3)
                                      : Colors.grey.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    hasTaskPermission
                                        ? _themeColor
                                        : Colors.grey.withOpacity(0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  hasTaskPermission
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  color:
                                      hasTaskPermission
                                          ? _themeColor
                                          : Colors.grey,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  "Manage Tasks",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap:
                              _isOwner
                                  ? () => _toggleMemberPermission(
                                    member['id'],
                                    'peoplePermission',
                                  )
                                  : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  hasPeoplePermission
                                      ? _themeColor.withOpacity(0.3)
                                      : Colors.grey.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    hasPeoplePermission
                                        ? _themeColor
                                        : Colors.grey.withOpacity(0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  hasPeoplePermission
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  color:
                                      hasPeoplePermission
                                          ? _themeColor
                                          : Colors.grey,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  "Manage People",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Add these methods to handle leaving and deleting calendars

  Future<void> _leaveCalendar() async {
    // Show confirmation dialog
    final bool confirm =
        await showDialog(
          context: context,
          builder:
              (context) => AlertDialog(
                title: const Text('Leave Calendar'),
                content: Text(
                  'Are you sure you want to leave "${_nameController.text}"? You will no longer have access to this calendar.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Leave'),
                  ),
                ],
              ),
        ) ??
        false;

    if (!confirm) return;

    setState(() {
      _isSaving = true;
    });

    try {
      final currentUserId = _hiveService.getUserUuid();

      // Remove the current user from the calendar
      await _dbActions.removeCalendarMember(widget.schedulerId, currentUserId);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You have left the calendar'),
          backgroundColor: Colors.orange,
        ),
      );

      // Navigate back to the previous screen
      Navigator.pop(context);
    } catch (e) {
      print('Error leaving calendar: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error leaving calendar: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isSaving = false;
      });
    }
  }

  Future<void> _deleteCalendar() async {
    // Show confirmation dialog
    final bool confirm =
        await showDialog(
          context: context,
          builder:
              (context) => AlertDialog(
                title: const Text('Delete Calendar'),
                content: Text(
                  'Are you sure you want to delete "${_nameController.text}"? This action cannot be undone and all events will be permanently deleted.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Delete'),
                  ),
                ],
              ),
        ) ??
        false;

    if (!confirm) return;

    setState(() {
      _isSaving = true;
    });

    try {
      // Delete the calendar
      await _dbActions.deleteCalendar(widget.schedulerId);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Calendar deleted successfully'),
          backgroundColor: Colors.red,
        ),
      );

      // Navigate back to the previous screen
      Navigator.pop(context);
    } catch (e) {
      print('Error deleting calendar: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error deleting calendar: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isSaving = false;
      });
    }
  }

  // Update the build method to add the buttons at the bottom
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E2E),
        title: Text(
          "${widget.calendarName} Settings",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Color(0xFF1E1E2E),
          statusBarIconBrightness: Brightness.light,
        ),
        elevation: 0,
      ),
      body:
          _isLoading
              ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
              )
              : Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Calendar Name - editable only for owner
                        const Text(
                          "Calendar Name",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _nameController,
                          style: const TextStyle(color: Colors.white),
                          enabled: _isOwner,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFF1E1E2E),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Theme Color - editable only for owner
                        const Text(
                          "Calendar Theme",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap:
                              _isOwner
                                  ? () {
                                    _showColorPicker(_themeColor, (color) {
                                      setState(() {
                                        _themeColor = color;
                                      });
                                    }, "Select Calendar Theme Color");
                                  }
                                  : null,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E1E2E),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: _themeColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Text(
                                  "Theme Color",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                  ),
                                ),
                                const Spacer(),
                                Icon(
                                  Icons.color_lens,
                                  color:
                                      _isOwner
                                          ? Colors.white54
                                          : Colors.white24,
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Priority Colors - editable only for owner
                        const Text(
                          "Priority Colors",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPriorityColorItem(
                          "Low Priority",
                          _lowPriorityColor,
                          (color) {
                            if (_isOwner) {
                              setState(() {
                                _lowPriorityColor = color;
                              });
                            }
                          },
                          isEditable: _isOwner,
                        ),
                        const SizedBox(height: 8),
                        _buildPriorityColorItem(
                          "Medium Priority",
                          _mediumPriorityColor,
                          (color) {
                            if (_isOwner) {
                              setState(() {
                                _mediumPriorityColor = color;
                              });
                            }
                          },
                          isEditable: _isOwner,
                        ),
                        const SizedBox(height: 8),
                        _buildPriorityColorItem(
                          "High Priority",
                          _highPriorityColor,
                          (color) {
                            if (_isOwner) {
                              setState(() {
                                _highPriorityColor = color;
                              });
                            }
                          },
                          isEditable: _isOwner,
                        ),

                        // Members section (only for shared and team calendars)
                        if (widget.calendarType != 'personal') ...[
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                "Members",
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _themeColor.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  "${_members.length} of $_memberLimit",
                                  style: TextStyle(
                                    color: _themeColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Current members
                          if (_members.isEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E1E2E),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white10),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.people_outline,
                                    color: _themeColor.withOpacity(0.5),
                                    size: 48,
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    "No members yet",
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    "Invite friends to collaborate",
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _members.length,
                              itemBuilder: (context, index) {
                                final member = _members[index];
                                return _buildMemberItem(member);
                              },
                            ),

                          // Only show invite friends section if user is owner or has people permission
                          if (_isOwner || _hasPeoplePermission) ...[
                            const SizedBox(height: 16),

                            // Invite friends section
                            const Text(
                              "Invite Friends",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),

                            if (_availableFriends.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 24,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E1E2E),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white10),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.people_outline,
                                      color: _themeColor.withOpacity(0.5),
                                      size: 48,
                                    ),
                                    const SizedBox(height: 16),
                                    const Text(
                                      "No friends available to invite",
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      "Add more friends to invite them",
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.5),
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _availableFriends.length,
                                itemBuilder: (context, index) {
                                  final friend = _availableFriends[index];

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E1E2E),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white10),
                                    ),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        radius: 20,
                                        backgroundColor: _themeColor
                                            .withOpacity(0.2),
                                        backgroundImage: NetworkImage(
                                          friend['profileImage'],
                                        ),
                                      ),
                                      title: Text(
                                        friend['name'],
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      subtitle: Text(
                                        friend['email'] ?? '',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.7),
                                          fontSize: 12,
                                        ),
                                      ),
                                      trailing: ElevatedButton(
                                        onPressed: () => _inviteFriend(friend),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: _themeColor,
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
                                        child: const Text("Invite"),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ],

                        // Only show pending invitations if user is owner or has people permission
                        if ((_isOwner || _hasPeoplePermission) &&
                            _pendingMembers.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          const Text(
                            "Pending Invitations",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _pendingMembers.length,
                            itemBuilder: (context, index) {
                              final member = _pendingMembers[index];

                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E1E2E),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white10),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    radius: 20,
                                    backgroundColor: _themeColor.withOpacity(
                                      0.2,
                                    ),
                                    backgroundImage: NetworkImage(
                                      member['profileImage'],
                                    ),
                                  ),
                                  title: Text(
                                    member['name'],
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    member['email'] ?? '',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.7),
                                      fontSize: 12,
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.orange.withOpacity(0.2),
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
                                            () => _cancelInvitation(member),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],

                        // Add extra space at the bottom for the buttons
                        const SizedBox(height: 120),
                      ],
                    ),
                  ),

                  // Bottom buttons container
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E2E),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 10,
                            offset: const Offset(0, -5),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Save button - only for owners
                          if (_isOwner)
                            ElevatedButton(
                              onPressed: _isSaving ? null : _saveChanges,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _themeColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                minimumSize: const Size(double.infinity, 50),
                              ),
                              child:
                                  _isSaving
                                      ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                      : const Text(
                                        "Save Changes",
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                            ),

                          // Add spacing between buttons
                          if (_isOwner) const SizedBox(height: 12),

                          // Delete calendar button - only for owners
                          if (_isOwner)
                            ElevatedButton(
                              onPressed: _isSaving ? null : _deleteCalendar,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade800,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                minimumSize: const Size(double.infinity, 50),
                              ),
                              child:
                                  _isSaving
                                      ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          backgroundColor: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                      : const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.delete_forever,
                                            color: Colors.white,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            "Delete Scheduler",
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                            ),

                          // Leave calendar button - only for members (not owners)
                          if (!_isOwner &&
                              _members.any(
                                (m) => m['id'] == _hiveService.getUserUuid(),
                              ))
                            ElevatedButton(
                              onPressed: _isSaving ? null : _leaveCalendar,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade800,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                minimumSize: const Size(double.infinity, 50),
                              ),
                              child:
                                  _isSaving
                                      ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                      : const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.exit_to_app,
                                            color: Colors.white,
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            "Leave Scheduler",
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
    );
  }

  // Update the _buildPriorityColorItem method to handle editability
  Widget _buildPriorityColorItem(
    String title,
    Color color,
    Function(Color) onColorChanged, {
    bool isEditable = true,
  }) {
    return GestureDetector(
      onTap:
          isEditable
              ? () {
                _showColorPicker(color, onColorChanged, "Select $title Color");
              }
              : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E2E),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 16),
            Text(
              title,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            const Spacer(),
            Icon(
              Icons.color_lens,
              color: isEditable ? Colors.white54 : Colors.white24,
            ),
          ],
        ),
      ),
    );
  }
}
