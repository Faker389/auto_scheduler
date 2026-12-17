import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:calendar/widgets/shared_menu.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/screens/calendar_settings.dart';
import 'package:calendar/screens/add_calendar_page.dart';

class SchedulerManagerPage extends StatefulWidget {
  const SchedulerManagerPage({Key? key}) : super(key: key);

  @override
  State<SchedulerManagerPage> createState() => _SchedulerManagerPageState();
}

class _SchedulerManagerPageState extends State<SchedulerManagerPage> {
  final DbActions _dbActions = DbActions();
  // Calendar data grouped by types
  Map<String, List<Map<String, dynamic>>> _groupedCalendars = {
    'personal': [],
    'family': [],
    'team': [],
  };

  // Limits for each category
  final Map<String, int> _categoryLimits = {
    'personal': 3,
    'family': 5,
    'team': 10,
  };

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCalendars();
  }

  Future<void> _loadCalendars() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Load only calendars referenced by the signed-in user's document.
      final calendars = await _dbActions.getUserCalendars();

      final grouped = <String, List<Map<String, dynamic>>>{
        'personal': [],
        'family': [],
        'team': [],
      };

      for (var calendar in calendars) {
        final type = calendar['type']?.toString().toLowerCase() ?? 'personal';
        if (grouped.containsKey(type)) {
          grouped[type]!.add(calendar);
        } else {
          grouped['personal']!.add(calendar);
        }
      }

      setState(() {
        _groupedCalendars = grouped;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading calendars: $e');
      setState(() {
        _isLoading = false;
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

  void _addNewCalendar(String category) {
    final currentCount = _groupedCalendars[category]?.length ?? 0;
    final limit = _categoryLimits[category] ?? 0;
    if (currentCount >= limit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'You have reached the limit of $limit $category schedulers',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddCalendarPage(calendarType: category),
      ),
    ).then((result) {
      // Reload calendars if a new one was created
      if (result == true) {
        _loadCalendars();
      }
    });
  }

  void _navigateToCalendar(Map<String, dynamic> calendar) {
    // Navigate to the calendar settings page
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (context) => CalendarSettingsPage(
              schedulerId: calendar['scheduler_id'],
              calendarName: calendar['name'],
              calendarType: calendar['type'] ?? 'personal',
            ),
      ),
    ).then((_) {
      if (mounted) {
        _loadCalendars();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E2E),
        title: const Text(
          "Auto Scheduler",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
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
      body:
          _isLoading
              ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
              )
              : SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "My Schedulers",
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "Manage all your calendars in one place",
                        style: TextStyle(fontSize: 14, color: Colors.white70),
                      ),
                      const SizedBox(height: 24),

                      // Personal Calendars Section
                      _buildCalendarSection(
                        'personal',
                        _groupedCalendars['personal']!,
                        _categoryLimits['personal']!,
                        const Color(0xFF6C63FF),
                        Icons.person,
                      ),

                      const SizedBox(height: 24),

                      // Family Calendars Section
                      _buildCalendarSection(
                        'family',
                        _groupedCalendars['family']!,
                        _categoryLimits['family']!,
                        const Color(0xFF00B894),
                        Icons.family_restroom,
                      ),

                      const SizedBox(height: 24),

                      // Team Calendars Section (changed from Work)
                      _buildCalendarSection(
                        'team',
                        _groupedCalendars['team']!,
                        _categoryLimits['team']!,
                        const Color(0xFFFF7675),
                        Icons.groups, // Changed icon to represent team
                      ),
                    ],
                  ),
                ),
              ),
    );
  }

  Widget _buildCalendarSection(
    String type,
    List<Map<String, dynamic>> calendars,
    int limit,
    Color color,
    IconData icon,
  ) {
    final displayName = type.capitalize();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Text(
                  "$displayName Schedulers",
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                "${calendars.length} of $limit",
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Calendars list
        if (calendars.isEmpty)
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
                  Icons.calendar_today,
                  color: color.withOpacity(0.5),
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  "No $displayName schedulers yet",
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  "Tap the + button to create one",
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
            itemCount: calendars.length,
            itemBuilder: (context, index) {
              final calendar = calendars[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E2E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white10),
                ),
                child: ListTile(
                  onTap: () => _navigateToCalendar(calendar),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.calendar_month, color: color),
                  ),
                  title: Text(
                    calendar['name'] as String,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    "Created on ${calendar['created_at'] ?? 'Unknown date'}",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 12,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    color: Colors.white54,
                    size: 16,
                  ),
                ),
              );
            },
          ),

        // Add new calendar button
        const SizedBox(height: 12),
        InkWell(
          onTap: () => _addNewCalendar(type),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withOpacity(0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline, color: color),
                const SizedBox(width: 8),
                Text(
                  "Add New $displayName Scheduler",
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// Extension to capitalize the first letter of a string
