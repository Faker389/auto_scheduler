import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/database/scheduling_service.dart';
import 'package:calendar/database/workspace_store.dart';
import 'package:calendar/models/scheduling_request.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:calendar/widgets/workspace_event_editor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:speech_to_text/speech_to_text.dart';

class AIChatScreen extends StatefulWidget {
  final WorkspaceStore? store;
  final bool startVoice;
  final String? initialText;
  const AIChatScreen({
    super.key,
    this.store,
    this.startVoice = false,
    this.initialText,
  });
  @override
  State<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends State<AIChatScreen> {
  final _input = TextEditingController();
  final _speech = SpeechToText();
  late final WorkspaceStore _store;
  List<SchedulingProposal> _proposals = [];
  bool _working = false;
  bool _listening = false;
  double _level = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    _store =
        widget.store ?? (WorkspaceStore(HiveService().getUserUuid())..start());
    _input.text = widget.initialText ?? '';
    if (widget.startVoice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _voice();
      });
    }
  }

  Future<void> _interpret() async {
    if (_working || _input.text.trim().isEmpty) return;
    if (_listening) await _speech.stop();
    if (!mounted) return;
    setState(() {
      _working = true;
      _listening = false;
      _message = null;
      _proposals = [];
    });
    try {
      final proposals = await SchedulingService().interpret(
        _input.text.trim(),
        _store,
      );
      if (mounted) setState(() => _proposals = proposals);
    } catch (e) {
      if (mounted)
        setState(
          () =>
              _message =
                  e is FormatException
                      ? e.message
                      : 'The request could not be interpreted. Check your connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _voice() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!kIsWeb &&
        {
          TargetPlatform.windows,
          TargetPlatform.linux,
        }.contains(defaultTargetPlatform)) {
      setState(
        () =>
            _message =
                'Voice capture is not available on this platform. Type your request below.',
      );
      return;
    }
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (mounted && (status == 'done' || status == 'notListening')) {
            setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted)
            setState(() {
              _listening = false;
              _message =
                  'Voice capture stopped. Check microphone access or type your request.';
            });
        },
      );
      if (!mounted) return;
      if (!available) {
        setState(
          () =>
              _message =
                  'Speech recognition is unavailable. Check microphone permission in device settings.',
        );
        return;
      }
      setState(() {
        _listening = true;
        _message = null;
      });
      await _speech.listen(
        onResult: (result) {
          if (mounted)
            setState(() {
              _input.text = result.recognizedWords;
              if (result.finalResult) _listening = false;
            });
        },
        onSoundLevelChange: (level) {
          if (mounted) setState(() => _level = ((level + 2) / 12).clamp(0, 1));
        },
        listenFor: const Duration(seconds: 45),
        pauseFor: const Duration(seconds: 5),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
        ),
      );
    } catch (_) {
      if (mounted)
        setState(() {
          _listening = false;
          _message =
              'Voice capture is unavailable. You can still type your request.';
        });
    }
  }

  Future<void> _review(SchedulingProposal proposal) async {
    final saved = await openEventEditor(
      context,
      _store,
      title: proposal.title,
      date: proposal.start,
      end: proposal.end,
      calendarId: proposal.calendarId,
    );
    if (saved == true && mounted)
      setState(() {
        _proposals.remove(proposal);
        _message = '“${proposal.title}” was saved to your calendar.';
      });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scheduling assistant')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SectionHeading(
              title: 'Say it. Make time for it.',
              subtitle: 'Turn a thought into a plan you can review.',
            ),
            if (!SchedulingService.connected)
              const FeedbackBanner(
                message:
                    'Quick scheduling is available in English. Advanced AI is not connected. '
                    'Use a date and an explicit time for each one-time event.',
              ),
            const SizedBox(height: 24),
            TextField(
              controller: _input,
              minLines: 3,
              maxLines: 8,
              maxLength: 4000,
              decoration: const InputDecoration(
                hintText:
                    'Gym tomorrow at 7am for 1 hour; dentist Friday at 10am for 30 minutes',
                labelText: 'What would you like to plan?',
                alignLabelWithHint: true,
              ),
            ),
            if (_listening) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                label: 'Recording. Tap stop when finished.',
                child: Column(
                  children: [
                    LinearProgressIndicator(value: _level),
                    const SizedBox(height: 8),
                    const Text('Listening… Your transcript appears above.'),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _working ? null : _interpret,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(_working ? 'Interpreting…' : 'Preview events'),
                ),
                OutlinedButton.icon(
                  onPressed: _working ? null : _voice,
                  icon: Icon(_listening ? Icons.stop : Icons.mic_none),
                  label: Text(_listening ? 'Stop recording' : 'Use voice'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Nothing is saved until you review and confirm. '
              'Quick scheduling proposes one hour when no duration is given. '
              'Voice starts only when you tap the microphone; the app does not store recordings.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
            if (_working)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: LinearProgressIndicator(),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: FeedbackBanner(message: _message!),
              ),
            if (_proposals.isNotEmpty) ...[
              const SizedBox(height: 32),
              Text(
                '${_proposals.length} event proposal${_proposals.length == 1 ? '' : 's'}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              for (final proposal in _proposals) _proposalCard(proposal),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _proposalCard(SchedulingProposal proposal) {
    final conflicts =
        _store.events
            .where(
              (event) =>
                  event.date.isBefore(proposal.end) &&
                  event.displayEnd.isAfter(proposal.start),
            )
            .length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                proposal.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '${DateFormat('EEE, MMM d · HH:mm').format(proposal.start)}'
                ' – ${DateFormat.Hm().format(proposal.end)} · ${proposal.start.timeZoneName}',
              ),
              if (conflicts > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '$conflicts overlapping event${conflicts == 1 ? '' : 's'}. Review before saving.',
                  ),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () => _review(proposal),
                    child: const Text('Review & save'),
                  ),
                  TextButton(
                    onPressed:
                        () => setState(() => _proposals.remove(proposal)),
                    child: const Text('Discard'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (_speech.isListening) _speech.cancel();
    _input.dispose();
    if (widget.store == null) _store.dispose();
    super.dispose();
  }
}
