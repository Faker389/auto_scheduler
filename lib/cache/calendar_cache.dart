/// A centralized caching system for calendar data
class CalendarCache {
  // Cache for user calendars
  static final Map<String, List<Map<String, dynamic>>> _userCalendarsCache = {};

  // Cache for individual calendar data
  static final Map<String, Map<String, dynamic>> _calendarDataCache = {};

  // Cache expiration times
  static final Map<String, DateTime> _userCalendarExpiration = {};
  static final Map<String, DateTime> _calendarDataExpiration = {};

  // Flag to track if data has changed
  static bool _dataChanged = false;

  // Cache duration (2 minutes)
  static const Duration _cacheDuration = Duration(minutes: 2);

  // Get user calendars from cache
  static List<Map<String, dynamic>>? getUserCalendars(String userId) {
    final expiration = _userCalendarExpiration[userId];
    if (expiration != null &&
        expiration.isAfter(DateTime.now()) &&
        _userCalendarsCache.containsKey(userId)) {
      return _userCalendarsCache[userId];
    }
    return null;
  }

  // Store user calendars in cache
  static void storeUserCalendars(
    String userId,
    List<Map<String, dynamic>> calendars,
  ) {
    _userCalendarsCache[userId] = calendars;
    _userCalendarExpiration[userId] = DateTime.now().add(_cacheDuration);
  }

  // Get calendar data from cache
  static Map<String, dynamic>? getCalendarData(String calendarId) {
    final expiration = _calendarDataExpiration[calendarId];
    if (expiration != null &&
        expiration.isAfter(DateTime.now()) &&
        _calendarDataCache.containsKey(calendarId)) {
      return _calendarDataCache[calendarId];
    }
    return null;
  }

  // Store calendar data in cache
  static void storeCalendarData(String calendarId, Map<String, dynamic> data) {
    _calendarDataCache[calendarId] = data;
    _calendarDataExpiration[calendarId] = DateTime.now().add(_cacheDuration);
  }

  // Invalidate user calendars cache
  static void invalidateUserCalendars(String userId) {
    _userCalendarsCache.remove(userId);
    _userCalendarExpiration.remove(userId);
    _dataChanged = true;
  }

  // Invalidate calendar data cache
  static void invalidateCalendar(String calendarId) {
    _calendarDataCache.remove(calendarId);
    _calendarDataExpiration.remove(calendarId);
    _dataChanged = true;
  }

  // Check if data has changed
  static bool hasDataChanged() {
    return _dataChanged;
  }

  // Reset data changed flag
  static void resetDataChangedFlag() {
    _dataChanged = false;
  }

  // Notify that data has changed
  static void notifyDataChanged() {
    _dataChanged = true;
  }

  // Clear all caches
  static void clearAllCaches() {
    _userCalendarsCache.clear();
    _calendarDataCache.clear();
    _userCalendarExpiration.clear();
    _calendarDataExpiration.clear();
    _dataChanged = true;
  }
}
