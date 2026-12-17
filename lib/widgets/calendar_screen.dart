import 'package:flutter/material.dart';
import 'package:calendar/widgets/calendar_view.dart';
import 'package:calendar/widgets/week_view.dart';
import 'package:calendar/widgets/day_view.dart';
import 'package:calendar/widgets/year_view.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/widgets/ai_chat_screen.dart';
import 'package:calendar/auth/user_Logged_data.dart';

class CalendarScreen extends StatefulWidget {
  final String schedulerId;
  final String calendarName;
  final Color themeColor;
  final Color lowPriorityColor;
  final Color mediumPriorityColor;
  final Color highPriorityColor;

  const CalendarScreen({
    Key? key,
    required this.schedulerId,
    required this.calendarName,
    this.themeColor = const Color(0xFF6C63FF),
    this.lowPriorityColor = Colors.green,
    this.mediumPriorityColor = Colors.orange,
    this.highPriorityColor = Colors.red,
  }) : super(key: key);

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final DbActions _dbActions = DbActions();
  final HiveService _hiveService = HiveService();
  bool _isLoading = true;

  // Theme color with default
  Color _themeColor = const Color(0xFF6C63FF);

  // Priority colors with defaults
  Color _lowPriorityColor = Colors.green;
  Color _mediumPriorityColor = Colors.orange;
  Color _highPriorityColor = Colors.red;

  // Permission variables
  bool _isOwner = false;
  bool _hasTaskPermission = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadCalendarData();
  }

  @override
  void didUpdateWidget(CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.schedulerId != widget.schedulerId) {
      _loadCalendarData();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadCalendarData() async {
    setState(() {
      _isLoading = true;
      _themeColor = widget.themeColor;
      _lowPriorityColor = widget.lowPriorityColor;
      _mediumPriorityColor = widget.mediumPriorityColor;
      _highPriorityColor = widget.highPriorityColor;
    });

    try {
      final calendarData = await _dbActions.getCalendarById(widget.schedulerId);
      final currentUserId = _hiveService.getUserUuid();

      if (calendarData != null) {
        // Check permissions
        final ownerId = (calendarData['ownerId'] ?? calendarData['ownerID']) as String?;
        final taskPermission =
            calendarData['taskPermission'] as List<dynamic>? ?? [];

        final isOwner = ownerId == currentUserId;
        final hasTaskPermission = taskPermission.contains(currentUserId);

        // Set theme color if available
        if (calendarData.containsKey('themeColor')) {
          setState(() {
            _themeColor = Color(int.parse(calendarData['themeColor']));
          });
        }

        // Set priority colors if available
        if (calendarData.containsKey('priorityColors')) {
          final priorityColors =
              calendarData['priorityColors'] as Map<String, dynamic>;
          setState(() {
            _lowPriorityColor = Color(
              int.parse(priorityColors['low'] ?? '0xFF00FF00'),
            );
            _mediumPriorityColor = Color(
              int.parse(priorityColors['medium'] ?? '0xFFFF9800'),
            );
            _highPriorityColor = Color(
              int.parse(priorityColors['high'] ?? '0xFFFF0000'),
            );
          });
        }

        setState(() {
          _isOwner = isOwner;
          _hasTaskPermission = hasTaskPermission;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading calendar data: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _openAIChat(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AIChatScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : Stack(
          children: [
            Theme(
              // Apply theme color to the calendar views
              data: Theme.of(context).copyWith(
                colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: _themeColor,
                  secondary: _themeColor,
                ),
                tabBarTheme: TabBarThemeData(
                  labelColor: _themeColor,
                  indicator: UnderlineTabIndicator(
                    borderSide: BorderSide(color: _themeColor, width: 2.0),
                  ),
                ),
              ),
              child: Column(
                children: [
                  // Permission indicator
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 4.0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                _isOwner
                                    ? _themeColor.withOpacity(0.2)
                                    : _hasTaskPermission
                                    ? Colors.green.withOpacity(0.2)
                                    : Colors.grey.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _isOwner
                                ? "Owner"
                                : _hasTaskPermission
                                ? "Can Edit"
                                : "View Only",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color:
                                  _isOwner
                                      ? _themeColor
                                      : _hasTaskPermission
                                      ? Colors.green
                                      : Colors.grey,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Tab bar for different calendar views
                  TabBar(
                    controller: _tabController,
                    tabs: const [
                      Tab(icon: Icon(Icons.calendar_month), text: 'Month'),
                      Tab(icon: Icon(Icons.view_week), text: 'Week'),
                      Tab(icon: Icon(Icons.view_day), text: 'Day'),
                      Tab(icon: Icon(Icons.calendar_view_month), text: 'Year'),
                    ],
                  ),

                  // Tab views
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        // Month view
                        CalendarView(
                          calendarName: widget.calendarName,
                          schedulerId: widget.schedulerId,
                          themeColor: _themeColor,
                          lowPriorityColor: _lowPriorityColor,
                          mediumPriorityColor: _mediumPriorityColor,
                          highPriorityColor: _highPriorityColor,
                        ),

                        // Week view
                        WeekView(
                          calendarName: widget.calendarName,
                          schedulerId: widget.schedulerId,
                          canEdit: _isOwner || _hasTaskPermission,
                          themeColor: _themeColor,
                          lowPriorityColor: _lowPriorityColor,
                          mediumPriorityColor: _mediumPriorityColor,
                          highPriorityColor: _highPriorityColor,
                        ),

                        // Day view
                        DayView(
                          calendarName: widget.calendarName,
                          schedulerId: widget.schedulerId,
                          canEdit: _isOwner || _hasTaskPermission,
                          themeColor: _themeColor,
                          lowPriorityColor: _lowPriorityColor,
                          mediumPriorityColor: _mediumPriorityColor,
                          highPriorityColor: _highPriorityColor,
                        ),

                        // Year view
                        YearView(
                          calendarName: widget.calendarName,
                          schedulerId: widget.schedulerId,
                          themeColor: _themeColor,
                          lowPriorityColor: _lowPriorityColor,
                          mediumPriorityColor: _mediumPriorityColor,
                          highPriorityColor: _highPriorityColor,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // AI Chat Button - positioned above the bottom panel
            Positioned(
              bottom: 100, // Position above the bottom events panel
              right: 20,
              child: FloatingActionButton(
                onPressed: () => _openAIChat(context),
                backgroundColor: _themeColor,
                child: const Icon(Icons.smart_toy, color: Colors.white),
              ),
            ),
          ],
        );
  }
}
