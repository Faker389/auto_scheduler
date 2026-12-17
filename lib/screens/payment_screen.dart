import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/widgets/workspace_components.dart';
import 'package:flutter/material.dart';

/// No checkout is exposed until a real billing provider supplies products,
/// entitlements and restore-purchases support.
class PaymentPage extends StatelessWidget {
  const PaymentPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scheduling assistant')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SectionHeading(
          title: 'Less planning.\nMore living.',
          subtitle:
              'Turn your plans into editable event drafts, with text or voice.',
        ),
        for (final benefit in [
          (
            Icons.mic_none,
            'Speak your plans',
            'Dictate a request on a supported device, then review the transcript.',
          ),
          (
            Icons.playlist_add,
            'Plan several events at once',
            'Split a clear scheduling request into individual proposals.',
          ),
          (
            Icons.event_available,
            'Review before you commit',
            'Check dates, calendars and overlaps before saving.',
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: Icon(
                  benefit.$1,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(benefit.$2),
                subtitle: Text(benefit.$3),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your account',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text('Current plan: ${HiveService().getUsersPlan()}'),
                const SizedBox(height: 16),
                const Text(
                  'Core calendars and sharing remain available without an AI subscription.',
                ),
                const SizedBox(height: 16),
                const Text(
                  'Paid plans are not available in this build. Pricing, usage limits and purchase restoration '
                  'will appear here when a billing provider is connected. No payment information is collected.',
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
