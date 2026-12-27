import 'package:fitness_ai_ui/core/auth/auth_state.dart';
import 'package:fitness_ai_ui/core/errors/app_exception.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:fitness_ai_ui/features/profile/data/profile_dtos.dart';
import 'package:fitness_ai_ui/features/profile/profile_screen.dart';
import 'package:fitness_ai_ui/features/workout/log_workout_screen.dart';
import 'package:fitness_ai_ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class _SignedIn extends AuthStateController {
  @override
  User? build() => const User(
        id: 'u1',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        email: 'sam@example.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
}

Future<void> _pump(WidgetTester tester, Widget screen, {
  double textScale = 1,
  ThemeData? theme,
  Future<UserProfile> Function()? loadProfile,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(640, 3200); // 320 dp wide, tall enough to build every row
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateControllerProvider.overrideWith(_SignedIn.new),
      profileProvider.overrideWith(
        (ref) => loadProfile != null
            ? loadProfile()
            : Future.value(UserProfile.fromJson({'user_id': 'u1', 'username': 'Sam', 'unit_system': 'metric'})),
      ),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.darkTheme,
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: screen,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Icons larger than any foreground icon on these screens are watermarks.
Finder _watermarks() => find.byWidgetPredicate((widget) => widget is Icon && (widget.size ?? 24) > 48);

void main() {
  testWidgets('a profile that fails to load says so and can be retried', (tester) async {
    var fails = true;
    await _pump(tester, const ProfileScreen(), textScale: 1.6, loadProfile: () async {
      if (fails) throw const AppException(statusCode: 503, code: 'database_unavailable');
      return UserProfile.fromJson({'user_id': 'u1', 'username': 'Sam', 'unit_system': 'imperial'});
    });
    expect(tester.takeException(), isNull);
    expect(find.text('Couldn\'t load your profile right now. Please try again.'), findsOneWidget);
    expect(find.text('Metric (kg, cm)'), findsNothing); // not known, so not claimed

    fails = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn\'t load'), findsNothing);
    expect(find.text('Imperial (lb, ft/in)'), findsOneWidget);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('profile header and theme row fit 320dp at text scale $scale', (tester) async {
      await _pump(tester, const ProfileScreen(), textScale: scale);
      expect(tester.takeException(), isNull);
      expect(_watermarks(), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Privacy policy'), findsOneWidget); // Google Play requires the link

      // "Theme" is on one line, like the single-line title above it.
      expect(tester.getSize(find.text('Theme')).height, tester.getSize(find.text('Units')).height);

      final widths = [
        for (final label in ['Light', 'System', 'Dark'])
          tester.getSize(find.ancestor(of: find.text(label), matching: find.byType(TextButton))).width,
      ];
      expect(widths[1], moreOrLessEquals(widths[0], epsilon: 0.5));
      expect(widths[2], moreOrLessEquals(widths[0], epsilon: 0.5));
    });

    testWidgets('empty workout card has one icon at text scale $scale', (tester) async {
      await _pump(tester, const LogWorkoutScreen(), textScale: scale);
      expect(tester.takeException(), isNull);
      expect(_watermarks(), findsNothing);
      expect(find.byIcon(Icons.add_task), findsOneWidget);
    });
  }
}
