import 'package:calendar/database/widget_bridge.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/screens/workspace_pages.dart';
import 'package:calendar/widgets/ai_chat_screen.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class WorkspaceOnboarding extends StatefulWidget {
  final WorkspaceStore store;
  const WorkspaceOnboarding({super.key, required this.store});
  @override
  State<WorkspaceOnboarding> createState() => _WorkspaceOnboardingState();
}

class _WorkspaceOnboardingState extends State<WorkspaceOnboarding> {
  late final TextEditingController _name;
  int _step = 0;
  String _usage = 'personal';
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final name = widget.store.profile['name']?.toString() ?? '';
    _name = TextEditingController(
      text:
          RegExp(
                r'^(?:user)?[0-9a-f-]{32,}$',
                caseSensitive: false,
              ).hasMatch(name)
              ? ''
              : name,
    );
  }

  Future<void> _finish({bool sample = false, bool inbox = false}) async {
    if (_saving) return;
    if (_name.text.trim().length > 60) {
      setState(() => _error = 'Use a name of up to 60 characters.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.store.db.collection('users').doc(widget.store.uid).update({
        if (_name.text.trim().isNotEmpty) 'name': _name.text.trim(),
        'usageType': _usage,
        'onboardingComplete': true,
      });
      if (!mounted) return;
      final navigator = Navigator.of(context);
      navigator.pop(inbox ? 2 : null);
      if (sample) {
        navigator.push(
          MaterialPageRoute(
            builder:
                (_) => AIChatScreen(
                  store: widget.store,
                  initialText: 'Gym tomorrow at 7am for 1 hour',
                ),
          ),
        );
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = 'Could not save your preferences. Reconnect and try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WELCOME · ${_step + 1} OF 4',
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 8),
        Text(
          [
            'Make time for what matters',
            'A space for your plans',
            'Start with a calendar',
            'Speak it. Schedule it. Share it.',
          ][_step],
        ),
      ],
    ),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(value: (_step + 1) / 4),
            const SizedBox(height: 24),
            if (_error != null) FeedbackBanner(message: _error!),
            if (_step == 0) ...[
              TextField(
                controller: _name,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Your display name',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Language: English\nTimezone: ${DateTime.now().timeZoneName} (your device)',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (_step == 1) ...[
              const Text(
                'What would you like to organize first? You can always add more calendars.',
              ),
              const SizedBox(height: 16),
              for (final value in ['personal', 'family', 'team'])
                RadioListTile<String>(
                  value: value,
                  groupValue: _usage,
                  title: Text(toBeginningOfSentenceCase(value)),
                  onChanged:
                      _saving
                          ? null
                          : (value) => setState(() => _usage = value!),
                ),
            ],
            if (_step == 2) ...[
              const Text(
                'Keep your plans in one place, or join a calendar someone has shared with you.',
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed:
                    _saving
                        ? null
                        : () async {
                          await createWorkspaceCalendar(
                            context,
                            widget.store,
                            category: _usage,
                          );
                          if (mounted) setState(() => _step = 3);
                        },
                icon: const Icon(Icons.add),
                label: const Text('Create a calendar'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving ? null : () => _finish(inbox: true),
                child: const Text('Check my invitations'),
              ),
            ],
            if (_step == 3) ...[
              const Text(
                'Try “Gym tomorrow at 7am for 1 hour”. The assistant creates an editable proposal. '
                'Review the date, time and calendar before saving.',
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _saving ? null : () => _finish(sample: true),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Try the sample command'),
              ),
              if (WidgetBridge.supported) ...[
                const SizedBox(height: 24),
                const Text(
                  'Add a widget from your Android home screen: long-press an empty area, '
                  'choose Widgets, then Auto Scheduler. Choose Calendar or Quick schedule. '
                  'Enable calendar details in Profile, then resize the calendar to see your agenda.',
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Microphone access is requested only when you use voice.',
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : _finish,
        child: const Text('Skip setup'),
      ),
      if (_step > 0)
        TextButton(
          onPressed: _saving ? null : () => setState(() => _step--),
          child: const Text('Back'),
        ),
      FilledButton(
        onPressed:
            _saving
                ? null
                : _step == 3
                ? _finish
                : () => setState(() => _step++),
        child: Text(
          _saving
              ? 'Saving…'
              : _step == 3
              ? 'Open my calendar'
              : 'Continue',
        ),
      ),
    ],
  );
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }
}
