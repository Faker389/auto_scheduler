import 'package:flutter/material.dart';
import 'package:calendar/widgets/base_screen.dart';
import 'package:calendar/widgets/calendar_screen.dart';
import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/database/db_actions.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentCalendarIndex = 0;

  final HiveService _hiveService = HiveService();
  late String userID;
  List<String> _calendarNames = [];
  List<Map<String, dynamic>> _calendars = [];
  String schedulerId = "";
  final DbActions _dbActions = DbActions();
  bool _isLoading = true;

  // Permission variables
  Map<String, bool> _calendarPermissions = {};

  @override
  void initState() {
    super.initState();
    userID = _hiveService.getUserUuid();
    _loadUserCalendars(userID);
  }

  Future<void> _loadUserCalendars(String currentUserId) async {
    setState(() {
      _isLoading = true;
    });

    final calendars = await _dbActions.getUserCalendars();
    if (calendars.isNotEmpty) {
      // Check permissions for each calendar
      Map<String, bool> permissions = {};

      for (var calendar in calendars) {
        final calendarId = calendar['scheduler_id'] as String;
        final calendarData = await _dbActions.getCalendarById(calendarId);

        if (calendarData != null) {
          final ownerId = (calendarData['ownerId'] ?? calendarData['ownerID']) as String?;
          final taskPermission =
              calendarData['taskPermission'] as List<dynamic>? ?? [];

          // Store if user is owner or has task permission
          permissions[calendarId] =
              (ownerId == currentUserId) ||
              taskPermission.contains(currentUserId);
        }
      }

      if (_currentCalendarIndex >= calendars.length) {
        _currentCalendarIndex = 0;
      }

      setState(() {
        schedulerId = calendars[_currentCalendarIndex]['scheduler_id'];
        _calendars = calendars;
        _calendarNames =
            calendars.map((calendar) => calendar['name'] as String).toList();
        _calendarPermissions = permissions;
        _isLoading = false;
      });
    } else {
      // No calendars found
      setState(() {
        _calendarNames = [];
        _calendars = [];
        schedulerId = "";
        _isLoading = false;
      });
    }
  }

  void _previousCalendar() {
    if (_calendars.isEmpty) return;

    setState(() {
      if (_currentCalendarIndex > 0) {
        _currentCalendarIndex--;
      } else {
        _currentCalendarIndex = _calendarNames.length - 1;
      }
      schedulerId = _calendars[_currentCalendarIndex]['scheduler_id'];
    });
  }

  void _nextCalendar() {
    if (_calendars.isEmpty) return;

    setState(() {
      if (_currentCalendarIndex < _calendarNames.length - 1) {
        _currentCalendarIndex++;
      } else {
        _currentCalendarIndex = 0;
      }
      schedulerId = _calendars[_currentCalendarIndex]['scheduler_id'];
    });
  }

  void _navigateToSchedulerCreation() {
    Navigator.pushNamed(context, '/scheduler').then((_) {
      if (mounted) {
        _loadUserCalendars(userID);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BaseScreen(
      title: 'Auto Scheduler',
      child:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _calendars.isEmpty
              ? _buildNoCalendarsView()
              : Column(
                children: [
                  // Calendar Navigation
                  _buildCalendarNavigation(),

                  // Calendar View
                  Expanded(
                    child: CalendarScreen(
                      schedulerId: schedulerId,
                      calendarName: _calendarNames[_currentCalendarIndex],
                    ),
                  ),
                ],
              ),
    );
  }

  Widget _buildNoCalendarsView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.calendar_today, size: 80, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            'No Schedulers Found',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(color: Colors.grey[700]),
          ),
          const SizedBox(height: 8),
          Text(
            'You don\'t have any calendars yet',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _navigateToSchedulerCreation,
            icon: const Icon(Icons.add, color: Colors.white),
            label: const Text('Create New Calendar'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarNavigation() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                onPressed: _previousCalendar,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _calendarNames.isNotEmpty
                          ? _calendarNames[_currentCalendarIndex]
                          : 'No Calendar',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    if (_calendars.isNotEmpty &&
                        _calendarPermissions.containsKey(schedulerId))
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              _calendarPermissions[schedulerId] == true
                                  ? Colors.green.withOpacity(0.2)
                                  : Colors.grey.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _calendarPermissions[schedulerId] == true
                              ? "Can Edit"
                              : "View Only",
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color:
                                _calendarPermissions[schedulerId] == true
                                    ? Colors.green
                                    : Colors.grey,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios),
                onPressed: _nextCalendar,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
