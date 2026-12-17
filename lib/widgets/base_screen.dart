import 'package:flutter/material.dart';
import 'package:calendar/widgets/shared_menu.dart';

class BaseScreen extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? bottomBar;
  final List<Widget>? actions;

  const BaseScreen({
    Key? key,
    required this.title,
    required this.child,
    this.bottomBar,
    this.actions,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header with menu
            _buildHeader(context),

            // Main content
            Expanded(child: child),
          ],
        ),
      ),
      bottomNavigationBar: bottomBar,
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // App Title
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),

          // Action buttons
          Row(
            children: [
              // Optional action buttons
              if (actions != null) ...actions!,

              // Menu button
              IconButton(
                icon: const Icon(Icons.menu),
                onPressed: () {
                  // Show menu
                  showModalBottomSheet(
                    context: context,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    builder:
                        (sheetContext) => SharedMenu(parentContext: context),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
