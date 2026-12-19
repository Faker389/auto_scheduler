import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/database/widget_bridge.dart';
import 'package:calendar/screens/workspace_pages.dart';
import 'package:calendar/screens/workspace_people.dart';
import 'package:calendar/widgets/ai_chat_screen.dart';
import 'package:calendar/widgets/workspace_calendar.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:calendar/widgets/workspace_event_editor.dart';
import 'package:calendar/widgets/workspace_onboarding.dart';
import 'package:flutter/material.dart';

class HomeScreen extends StatefulWidget {
  final int initialPage;
  @visibleForTesting
  final WorkspaceStore? debugStore;
  const HomeScreen({super.key, this.initialPage = 0, this.debugStore});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final WorkspaceStore _store;
  late int _page;
  bool _offeredOnboarding = false;
  String? _widgetCalendarId;
  DateTime? _widgetDate;
  int _widgetNavigation = 0;
  @override
  void initState() {
    super.initState();
    _page = widget.initialPage;
    _store =
        widget.debugStore ??
        (WorkspaceStore(HiveService().getUserUuid())..start());
    _store.addListener(_syncWidget);
    WidgetBridge.action.addListener(_widgetAction);
    WidgetBridge.initialize();
  }

  @override
  void dispose() {
    WidgetBridge.action.removeListener(_widgetAction);
    _store.removeListener(_syncWidget);
    _store.dispose();
    super.dispose();
  }

  void _syncWidget() {
    WidgetBridge.update(_store);
    final launchedFromWidget = WidgetBridge.action.value != null;
    if (!_store.loading) _widgetAction();
    if (!_offeredOnboarding &&
        !_store.loading &&
        _store.error == null &&
        !_store.fromCache &&
        _store.profile.isNotEmpty) {
      _offeredOnboarding = true;
      if (_store.profile['onboardingComplete'] != true &&
          _store.calendars.isEmpty &&
          !launchedFromWidget) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted)
            showDialog<int>(
              context: context,
              barrierDismissible: false,
              builder: (_) => WorkspaceOnboarding(store: _store),
            ).then((page) {
              if (mounted && page != null) setState(() => _page = page);
            });
        });
      }
    }
  }

  void _widgetAction() {
    final action = WidgetBridge.action.value;
    if (!mounted || _store.loading || action == null) return;
    WidgetBridge.action.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (action.action == 'voice' || action.action == 'capture') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder:
                (_) => AIChatScreen(
                  store: _store,
                  startVoice: action.action == 'voice',
                  focusInput: action.action == 'capture',
                ),
          ),
        );
      } else if (action.action == 'add') {
        if (_store.calendars.isEmpty) {
          createWorkspaceCalendar(context, _store);
        } else {
          openEventEditor(context, _store, calendarId: action.calendarId);
        }
      } else {
        setState(() {
          _page = 0;
          _widgetCalendarId = action.calendarId;
          _widgetDate = action.date;
          _widgetNavigation++;
        });
      }
    });
    // Native method calls can arrive while Flutter has no scheduled frame.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _assistant() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => AIChatScreen(store: _store)),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _store,
    builder:
        (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= 900;
            final titles = [
              'Calendar',
              'Calendars',
              'Inbox',
              'Profile',
              'People',
            ];
            return Scaffold(
              body: SafeArea(
                child: Row(
                  children: [
                    if (desktop) _sidebar(),
                    Expanded(
                      child: Column(
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: desktop ? 32 : 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                if (!desktop) ...[
                                  Icon(
                                    Icons.auto_awesome,
                                    size: 20,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  desktop ? titles[_page] : 'Auto Scheduler',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const Spacer(),
                                if (_store.pendingWrites)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 8),
                                    child: Text('Syncing…'),
                                  ),
                                if (desktop)
                                  TextButton.icon(
                                    onPressed: _assistant,
                                    icon: const Icon(
                                      Icons.auto_awesome,
                                      size: 16,
                                    ),
                                    label: const Text('Ask assistant'),
                                  ),
                                IconButton(
                                  tooltip:
                                      'Inbox, ${_store.unreadCount} pending invitations',
                                  onPressed: () => setState(() => _page = 2),
                                  icon: Badge(
                                    isLabelVisible: _store.unreadCount > 0,
                                    label: Text('${_store.unreadCount}'),
                                    child: const Icon(Icons.notifications_none),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_store.error != null)
                            FeedbackBanner(
                              message: _store.error!,
                              onRetry: _store.retry,
                            ),
                          if (_store.fromCache && _store.error == null)
                            const FeedbackBanner(
                              message:
                                  'Showing cached data. Changes need a connection to be confirmed.',
                            ),
                          Expanded(
                            child:
                                _store.loading
                                    ? const WorkspaceSkeleton()
                                    : IndexedStack(
                                      index: _page,
                                      children: [
                                        WorkspaceCalendarView(
                                          key: ValueKey(_widgetNavigation),
                                          store: _store,
                                          initialCalendarId: _widgetCalendarId,
                                          initialDate: _widgetDate,
                                          onCreateCalendar:
                                              () => createWorkspaceCalendar(
                                                context,
                                                _store,
                                              ),
                                        ),
                                        WorkspaceCalendarsPage(store: _store),
                                        WorkspaceInboxPage(store: _store),
                                        WorkspaceProfilePage(
                                          store: _store,
                                          onPeople:
                                              () => setState(() => _page = 4),
                                        ),
                                        WorkspacePeoplePage(store: _store),
                                      ],
                                    ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              bottomNavigationBar:
                  desktop
                      ? null
                      : SafeArea(
                        top: false,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            border: Border(
                              top: BorderSide(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 4,
                          ),
                          child: Row(
                            children: [
                              _mobileItem(
                                0,
                                Icons.calendar_today_outlined,
                                'Calendar',
                              ),
                              _mobileItem(
                                1,
                                Icons.calendar_month_outlined,
                                'Calendars',
                              ),
                              Expanded(
                                child: SizedBox(
                                  height: 52,
                                  child: Center(
                                    child: IconButton.filled(
                                      tooltip: 'Schedule with text or voice',
                                      onPressed: _assistant,
                                      style: IconButton.styleFrom(
                                        minimumSize: const Size(52, 52),
                                        backgroundColor:
                                            Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                      ),
                                      icon: const Icon(Icons.auto_awesome),
                                    ),
                                  ),
                                ),
                              ),
                              _mobileItem(2, Icons.inbox_outlined, 'Inbox'),
                              _mobileItem(3, Icons.person_outline, 'Profile'),
                            ],
                          ),
                        ),
                      ),
            );
          },
        ),
  );

  Widget _mobileItem(int page, IconData icon, String label) => Expanded(
    child: Semantics(
      selected: _page == page,
      child: InkWell(
        onTap: () => setState(() => _page = page),
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color:
                    _page == page
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: _page == page ? FontWeight.w700 : FontWeight.w400,
                  color:
                      _page == page
                          ? Theme.of(context).colorScheme.primary
                          : null,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _sidebar() => Container(
    width: 232,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        right: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              const Text(
                'Auto Scheduler',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _sideItem(0, Icons.calendar_today_outlined, 'Calendar'),
        _sideItem(1, Icons.calendar_month_outlined, 'Calendars'),
        _sideItem(4, Icons.people_outline, 'People'),
        _sideItem(2, Icons.inbox_outlined, 'Inbox'),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _assistant,
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('Ask assistant'),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            'Speak it.\nSchedule it.\nShare it.',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.35,
              letterSpacing: -.5,
            ),
          ),
        ),
        const SizedBox(height: 24),
        _sideItem(3, Icons.person_outline, 'Profile & settings'),
      ],
    ),
  );

  Widget _sideItem(int index, IconData icon, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: ListTile(
      minTileHeight: 52,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: _page == index,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      leading: Icon(icon, size: 21),
      title: Text(label, style: const TextStyle(fontSize: 14)),
      trailing:
          index == 2 && _store.unreadCount > 0
              ? Badge(label: Text('${_store.unreadCount}'))
              : null,
      onTap: () => setState(() => _page = index),
    ),
  );
}
