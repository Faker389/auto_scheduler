import 'package:flutter/material.dart';
import 'package:calendar/auth/auth_service.dart';

class SharedMenu extends StatelessWidget {
  final BuildContext parentContext;

  const SharedMenu({Key? key, required this.parentContext}) : super(key: key);

  Future<void> _logout() async {
    final navigator = Navigator.of(parentContext);
    await AuthService().logout();
    navigator.pushNamedAndRemoveUntil('/login', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      // Wrap the Column with SingleChildScrollView to make it scrollable
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.home),
              title: const Text('Home'),
              onTap: () {
                Navigator.pop(context); // Close the bottom sheet
                // Navigate to the calendar list screen
                Navigator.pushNamed(parentContext, '/home');
              },
            ),
            ListTile(
              leading: const Icon(Icons.person),
              title: const Text('Profile'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(parentContext, '/account');
              },
            ),
            ListTile(
              leading: const Icon(Icons.monetization_on_outlined),
              title: const Text('Billing'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(parentContext, '/billing');
              },
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('Manage Schedulers'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(parentContext, '/scheduler');
              },
            ),
            ListTile(
              leading: const Icon(Icons.people),
              title: const Text('Friends'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(parentContext, '/friends');
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications),
              title: const Text('Notifications'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(parentContext, '/notifications');
              },
            ),
            ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('Help & Feedback'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(parentContext, '/help');
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Logout'),
              onTap: () {
                Navigator.pop(context);
                _logout();
              },
            ),
          ],
        ),
      ),
    );
  }
}
