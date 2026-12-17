import 'package:flutter/material.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Feedback')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          Text(
            'Help & Feedback',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 16),
          Text(
            'Auto Scheduler helps you manage personal, family, and team calendars, invite friends, and coordinate events.',
          ),
          SizedBox(height: 24),
          _HelpItem(
            title: 'Create a calendar',
            description:
                'Open Manage Schedulers, choose a calendar type, and tap Add New Scheduler.',
          ),
          _HelpItem(
            title: 'Invite members',
            description:
                'Add friends while creating a shared calendar or invite them later from Calendar Settings.',
          ),
          _HelpItem(
            title: 'Manage events',
            description:
                'Double-tap a day or use the add button to create events. You can edit or delete events if you have permission.',
          ),
          _HelpItem(
            title: 'Notifications',
            description:
                'Friend requests and calendar invitations appear in the Notifications screen.',
          ),
          SizedBox(height: 24),
          Text(
            'Need more help? Please contact the app developer with a description of the problem and the steps to reproduce it.',
          ),
        ],
      ),
    );
  }
}

class _HelpItem extends StatelessWidget {
  final String title;
  final String description;

  const _HelpItem({required this.title, required this.description});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(description),
          ],
        ),
      ),
    );
  }
}
