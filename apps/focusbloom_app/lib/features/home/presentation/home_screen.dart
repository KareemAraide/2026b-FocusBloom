import 'package:flutter/material.dart';

import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'FocusBloom',
      currentRoute: AppRoutes.home,
      goldAmount: 0,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: CircleAvatar(
                radius: 48,
                child: Icon(Icons.pets, size: 44),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Welcome back',
              key: const Key('home_screen_title'),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Quick Actions', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pushNamed(AppRoutes.timer);
                      },
                      icon: const Icon(Icons.play_circle_outline),
                      label: const Text('Start Focus Timer'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Today\'s Tasks',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 10),
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.check_box_outline_blank),
                      title: Text('Task list will appear here'),
                    ),
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.check_box_outline_blank),
                      title: Text('Add-task flow integration next'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Scroll area placeholder',
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 520),
          ],
        ),
      ),
    );
  }
}
