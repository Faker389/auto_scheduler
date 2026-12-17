import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:calendar/database/db_friends.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:uuid/uuid.dart';

class AddCalendarPage extends StatefulWidget {
  final String calendarType; // 'personal', 'family', or 'team'

  const AddCalendarPage({Key? key, required this.calendarType})
    : super(key: key);

  @override
  State<AddCalendarPage> createState() => _AddCalendarPageState();
}

class _AddCalendarPageState extends State<AddCalendarPage> {
  final DbActions _dbActions = DbActions();
  final FriendsDB _friendsDB = FriendsDB();
  final HiveService _hiveService = HiveService();
  final TextEditingController _nameController = TextEditingController();

  // Calendar theme color
  Color _themeColor = const Color(0xFF6C63FF);

  // Priority colors
  Color _lowPriorityColor = Colors.green;
  Color _mediumPriorityColor = Colors.orange;
  Color _highPriorityColor = Colors.red;

  // Calendar members and invitations
  List<Map<String, dynamic>> _selectedFriends = [];
  List<Map<String, dynamic>> _availableFriends = [];
  Set<String> _processingFriendIds = {};

  // Permissions
  Map<String, Set<String>> _permissions = {
    'taskPermission': {},
    'peoplePermission': {},
  };

  // Loading states
  bool _isLoading = true;
  bool _isCreating = false;

  // Limits
  int get _memberLimit => widget.calendarType == 'team' ? 10 : 5;

  @override
  void initState() {
    super.initState();

    // Set default calendar name based on type
    _nameController.text = "My ${widget.calendarType.capitalize()} Calendar";

    // Set default theme color based on type
    switch (widget.calendarType) {
      case 'personal':
        _themeColor = const Color(0xFF6C63FF);
        break;
      case 'family':
        _themeColor = const Color(0xFF00B894);
        break;
      case 'team':
        _themeColor = const Color(0xFFFF7675);
        break;
    }

    if (widget.calendarType != 'personal') {
      _loadFriends();
    } else {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    try {
      final friends = await _friendsDB.getMyFriends(_hiveService.getUserUuid());
      setState(() {
        _availableFriends = friends;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading friends: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _createCalendar() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a calendar name'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isCreating = true;
    });

    try {
      // Generate a unique ID for the scheduler
      final uuid = Uuid();
      final schedulerId = 'scheduler_${uuid.v4()}';
      final userId = _hiveService.getUserUuid();

      // Prepare members list - only include the owner initially
      List<String> members = [userId];

      // Create calendar data
      final Map<String, dynamic> calendarData = {
        'name': _nameController.text.trim(),
        'ownerId': _hiveService.getUserUuid(),
        'type': widget.calendarType,
        'created_at': DateTime.now().toIso8601String(),
        'members': members,
        'pendingRequest': <String>[],
        'themeColor': _themeColor.value.toString(),
        'scheduler_id': schedulerId,
        'priorityColors': {
          'low': _lowPriorityColor.value.toString(),
          'medium': _mediumPriorityColor.value.toString(),
          'high': _highPriorityColor.value.toString(),
        },
        'taskPermission': _permissions['taskPermission']?.toList() ?? [],
        'peoplePermission': _permissions['peoplePermission']?.toList() ?? [],
      };
      // Add to Firestore
      await _dbActions.addScheduler(schedulerId, calendarData);

      // Send calendar invitations to selected friends
      for (var friend in _selectedFriends) {
        await _sendCalendarInvitation(
          friend['id'],
          schedulerId,
          _nameController.text.trim(),
        );
      }

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_nameController.text} created successfully'),
          backgroundColor: const Color(0xFF6C63FF),
        ),
      );

      // Return to previous screen
      Navigator.pop(context, true); // Pass true to indicate success
    } catch (e) {
      print('Error creating calendar: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error creating calendar: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() {
        _isCreating = false;
      });
    }
  }

  Future<void> _sendCalendarInvitation(
    String friendId,
    String schedulerId,
    String calendarName,
  ) async {
    try {
      await _dbActions.sendCalendarInvitation(
        schedulerId: schedulerId,
        friendId: friendId,
        calendarName: calendarName,
        inviterId: _hiveService.getUserUuid(),
        inviterName: _hiveService.getName(),
      );
    } catch (e) {
      print('Error sending calendar invitation: $e');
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

  void _toggleFriendSelection(Map<String, dynamic> friend) {
    setState(() {
      if (_selectedFriends.any((f) => f['id'] == friend['id'])) {
        // Remove friend if already selected
        _selectedFriends.removeWhere((f) => f['id'] == friend['id']);

        // Also remove any permissions
        _permissions['taskPermission']?.remove(friend['id']);
        _permissions['peoplePermission']?.remove(friend['id']);
      } else {
        // Add friend if not at limit
        if (_selectedFriends.length < _memberLimit - 1) {
          _selectedFriends.add(friend);
        } else {
          // Show error if at limit
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'A ${widget.calendarType} calendar can have up to $_memberLimit members, including you',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    });
  }

  void _togglePermission(String friendId, String permissionType) {
    setState(() {
      if (_permissions[permissionType]?.contains(friendId) ?? false) {
        _permissions[permissionType]?.remove(friendId);
      } else {
        _permissions[permissionType] ??= {};
        _permissions[permissionType]?.add(friendId);
      }
    });
  }

  void _cancelInvitation(Map<String, dynamic> friend) {
    setState(() {
      _processingFriendIds.add(friend['id']);
    });

    // Remove friend from selected friends
    setState(() {
      _selectedFriends.removeWhere((f) => f['id'] == friend['id']);
      _permissions['taskPermission']?.remove(friend['id']);
      _permissions['peoplePermission']?.remove(friend['id']);
      _processingFriendIds.remove(friend['id']);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Invitation to ${friend['name']} canceled'),
        backgroundColor: Colors.orange,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String displayType = widget.calendarType.capitalize();

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E2E),
        title: Text(
          "Create $displayType Calendar",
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
                        // Calendar Name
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
                            hintText: "Enter calendar name",
                            hintStyle: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Theme Color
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
                          onTap: () {
                            _showColorPicker(_themeColor, (color) {
                              setState(() {
                                _themeColor = color;
                              });
                            }, "Select Calendar Theme Color");
                          },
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
                                const Icon(
                                  Icons.color_lens,
                                  color: Colors.white54,
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Priority Colors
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
                            setState(() {
                              _lowPriorityColor = color;
                            });
                          },
                        ),
                        const SizedBox(height: 8),
                        _buildPriorityColorItem(
                          "Medium Priority",
                          _mediumPriorityColor,
                          (color) {
                            setState(() {
                              _mediumPriorityColor = color;
                            });
                          },
                        ),
                        const SizedBox(height: 8),
                        _buildPriorityColorItem(
                          "High Priority",
                          _highPriorityColor,
                          (color) {
                            setState(() {
                              _highPriorityColor = color;
                            });
                          },
                        ),

                        // Members section (only for shared and team calendars)
                        if (widget.calendarType != 'personal') ...[
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                "Invite Members",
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
                                  "${_selectedFriends.length} of $_memberLimit",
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

                          // Info about invitations
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _themeColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _themeColor.withOpacity(0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: _themeColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    "Members will receive an invitation to join this calendar. They'll need to accept before they can access it.",
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.8),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Selected friends
                          if (_selectedFriends.isNotEmpty) ...[
                            const Text(
                              "Pending Invitations",
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _selectedFriends.length,
                              itemBuilder: (context, index) {
                                final friend = _selectedFriends[index];
                                final bool isProcessing = _processingFriendIds
                                    .contains(friend['id']);
                                final bool hasTaskPermission =
                                    _permissions['taskPermission']?.contains(
                                      friend['id'],
                                    ) ??
                                    false;
                                final bool hasPeoplePermission =
                                    _permissions['peoplePermission']?.contains(
                                      friend['id'],
                                    ) ??
                                    false;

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
                                          backgroundColor: _themeColor
                                              .withOpacity(0.2),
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
                                          ),
                                        ),
                                        subtitle: Text(
                                          friend['email'] ?? '',
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.7,
                                            ),
                                            fontSize: 12,
                                          ),
                                        ),
                                        trailing:
                                            isProcessing
                                                ? const SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        color: Colors.white,
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                                : Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 12,
                                                            vertical: 6,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.orange
                                                            .withOpacity(0.2),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              20,
                                                            ),
                                                      ),
                                                      child: const Text(
                                                        "Pending",
                                                        style: TextStyle(
                                                          color: Colors.orange,
                                                          fontWeight:
                                                              FontWeight.bold,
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
                                                          () =>
                                                              _cancelInvitation(
                                                                friend,
                                                              ),
                                                    ),
                                                  ],
                                                ),
                                      ),

                                      // Permissions section
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          0,
                                          16,
                                          12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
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
                                                        () => _togglePermission(
                                                          friend['id'],
                                                          'taskPermission',
                                                        ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 12,
                                                            vertical: 8,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            hasTaskPermission
                                                                ? _themeColor
                                                                    .withOpacity(
                                                                      0.3,
                                                                    )
                                                                : Colors.grey
                                                                    .withOpacity(
                                                                      0.1,
                                                                    ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              hasTaskPermission
                                                                  ? _themeColor
                                                                  : Colors.grey
                                                                      .withOpacity(
                                                                        0.3,
                                                                      ),
                                                        ),
                                                      ),
                                                      child: Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          Icon(
                                                            hasTaskPermission
                                                                ? Icons
                                                                    .check_box
                                                                : Icons
                                                                    .check_box_outline_blank,
                                                            color:
                                                                hasTaskPermission
                                                                    ? _themeColor
                                                                    : Colors
                                                                        .grey,
                                                            size: 16,
                                                          ),
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          const Text(
                                                            "Manage Tasks",
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.white,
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
                                                        () => _togglePermission(
                                                          friend['id'],
                                                          'peoplePermission',
                                                        ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 12,
                                                            vertical: 8,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            hasPeoplePermission
                                                                ? _themeColor
                                                                    .withOpacity(
                                                                      0.3,
                                                                    )
                                                                : Colors.grey
                                                                    .withOpacity(
                                                                      0.1,
                                                                    ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              hasPeoplePermission
                                                                  ? _themeColor
                                                                  : Colors.grey
                                                                      .withOpacity(
                                                                        0.3,
                                                                      ),
                                                        ),
                                                      ),
                                                      child: Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                          Icon(
                                                            hasPeoplePermission
                                                                ? Icons
                                                                    .check_box
                                                                : Icons
                                                                    .check_box_outline_blank,
                                                            color:
                                                                hasPeoplePermission
                                                                    ? _themeColor
                                                                    : Colors
                                                                        .grey,
                                                            size: 16,
                                                          ),
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          const Text(
                                                            "Manage People",
                                                            style: TextStyle(
                                                              color:
                                                                  Colors.white,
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
                              },
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Available friends
                          const Text(
                            "Available Friends",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 8),

                          if (_availableFriends.isEmpty)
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
                                    "No friends available",
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    "Add friends to invite them to your calendar",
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
                                final bool isSelected = _selectedFriends.any(
                                  (f) => f['id'] == friend['id'],
                                );

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1E1E2E),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          isSelected
                                              ? _themeColor
                                              : Colors.white10,
                                      width: isSelected ? 2 : 1,
                                    ),
                                  ),
                                  child: ListTile(
                                    onTap: () => _toggleFriendSelection(friend),
                                    leading: CircleAvatar(
                                      radius: 20,
                                      backgroundColor: _themeColor.withOpacity(
                                        0.2,
                                      ),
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
                                      ),
                                    ),
                                    subtitle: Text(
                                      friend['email'] ?? '',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.7),
                                        fontSize: 12,
                                      ),
                                    ),
                                    trailing:
                                        isSelected
                                            ? Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.orange
                                                    .withOpacity(0.2),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: const Text(
                                                "Pending",
                                                style: TextStyle(
                                                  color: Colors.orange,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            )
                                            : ElevatedButton(
                                              onPressed:
                                                  () => _toggleFriendSelection(
                                                    friend,
                                                  ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: _themeColor,
                                                foregroundColor: Colors.white,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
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

                        // Add extra space at the bottom for the create button
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),

                  // Create button at the bottom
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
                      child: ElevatedButton(
                        onPressed: _isCreating ? null : _createCalendar,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _themeColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child:
                            _isCreating
                                ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                                : Text(
                                  "Create $displayType Calendar",
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                      ),
                    ),
                  ),
                ],
              ),
    );
  }

  Widget _buildPriorityColorItem(
    String title,
    Color color,
    Function(Color) onColorChanged,
  ) {
    return GestureDetector(
      onTap: () {
        _showColorPicker(color, onColorChanged, "Select $title Color");
      },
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
            const Icon(Icons.color_lens, color: Colors.white54),
          ],
        ),
      ),
    );
  }
}

// Extension to capitalize the first letter of a string
extension StringExtension on String {
  String capitalize() {
    if (this.isEmpty) return this;
    return "${this[0].toUpperCase()}${this.substring(1)}";
  }
}
