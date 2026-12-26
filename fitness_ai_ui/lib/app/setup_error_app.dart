import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shown instead of the app when the build's configuration is unsafe or missing,
/// so that nothing is sent anywhere. Users should never see it: a wrongly
/// configured build already shows it on its first launch.
class SetupErrorApp extends StatelessWidget {
  const SetupErrorApp(this.problem, {super.key});

  /// From `AppConfig.problem`, which never includes configured values.
  final String problem;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fitness AI',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Builder(
                builder: (context) => Column(
                  children: [
                    const Icon(Icons.build_circle_outlined, size: 56),
                    const SizedBox(height: 16),
                    Text(
                      'This version of the app can\'t be used. Please install the latest version.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'For developers: $problem',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
