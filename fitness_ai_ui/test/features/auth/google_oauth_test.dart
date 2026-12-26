import 'dart:convert';
import 'dart:io';

import 'package:fitness_ai_ui/app/account_scope.dart';
import 'package:fitness_ai_ui/app/router.dart';
import 'package:fitness_ai_ui/core/auth/auth_state.dart';
import 'package:fitness_ai_ui/core/auth/google_sign_in.dart';
import 'package:fitness_ai_ui/features/auth/sign_in_screen.dart';
import 'package:fitness_ai_ui/features/auth/sign_up_screen.dart';
import 'package:fitness_ai_ui/features/calendar/application/calendar_provider.dart';
import 'package:fitness_ai_ui/features/calendar/presentation/calendar_screen.dart';
import 'package:fitness_ai_ui/features/history/application/history_provider.dart';
import 'package:fitness_ai_ui/features/profile/application/profile_provider.dart';
import 'package:fitness_ai_ui/features/recommendations/application/recommendations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MemoryStorage extends GotrueAsyncStorage {
  final _items = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _items[key];
  @override
  Future<void> setItem({required String key, required String value}) async => _items[key] = value;
  @override
  Future<void> removeItem({required String key}) async => _items.remove(key);
}

const _googleUser = {
  'id': 'c3a2f12d-448f-4a37-9e56-93a34852f2e1',
  'aud': 'authenticated',
  'email': 'athlete@example.com',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': {'provider': 'google'},
  'user_metadata': {'full_name': 'Google Athlete', 'name': 'Google Athlete'},
};

String _jwt() {
  String part(Object value) => base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': _googleUser['id'], 'exp': exp})}.c2ln';
}

/// Supabase's token endpoint. Refreshes fail in the way [refreshFailure] says.
class _FakeSupabase {
  int? refreshFailure;
  String userId = _googleUser['id']! as String;

  late final auth = GoTrueClient(
    url: 'https://example.supabase.co/auth/v1',
    autoRefreshToken: false,
    asyncStorage: _MemoryStorage(),
    httpClient: MockClient((request) async {
      const headers = {'content-type': 'application/json'};
      if (request.url.path.endsWith('/logout')) return http.Response('', 204);
      final grant = request.url.queryParameters['grant_type'];
      final failure = refreshFailure;
      if (grant == 'refresh_token' && failure != null) {
        return http.Response(
          jsonEncode({'code': 'refresh_token_not_found', 'message': 'Invalid Refresh Token'}),
          failure,
          headers: headers,
        );
      }
      return http.Response(
        jsonEncode({
          'access_token': _jwt(),
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'refresh',
          'user': {..._googleUser, 'id': userId},
        }),
        200,
        headers: headers,
      );
    }),
  );

  Future<void> completeGoogleSignIn() async {
    await auth.getOAuthSignInUrl(provider: OAuthProvider.google, redirectTo: oauthRedirectUri);
    await auth.getSessionFromUrl(Uri.parse('$oauthRedirectUri?code=auth-code'));
  }
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  group('callback URI', () {
    test('is a valid URI that the app recognises, with the code attached', () {
      expect(isAuthCallbackUri(Uri.parse('$oauthRedirectUri?code=abc')), isTrue);
      expect(isAuthCallbackUri(Uri.parse('$oauthRedirectUri/?code=abc')), isTrue);
      expect(isAuthCallbackUri(Uri.parse('$oauthCallbackScheme://other?code=abc')), isFalse);
    });

    test('is registered on Android and iOS', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        manifest,
        contains('android:scheme="$oauthCallbackScheme" android:host="$oauthCallbackHost"'),
      );
      expect(manifest, contains('android:launchMode="singleTop"'));
      expect(File('ios/Runner/Info.plist').readAsStringSync(), contains('<string>$oauthCallbackScheme</string>'));
    });

    test('is sent to Supabase with a PKCE challenge', () async {
      final result = await _FakeSupabase()
          .auth
          .getOAuthSignInUrl(provider: OAuthProvider.google, redirectTo: oauthRedirectUri);
      final query = Uri.parse(result.url).queryParameters;
      expect(query['provider'], 'google');
      expect(query['redirect_to'], oauthRedirectUri);
      expect(query['code_challenge'], isNotEmpty);
    });
  });

  group('auth state', () {
    late _FakeSupabase supabase;
    late ProviderContainer container;

    setUp(() {
      supabase = _FakeSupabase();
      container = ProviderContainer(overrides: [
        supabaseAuthProvider.overrideWithValue(supabase.auth),
        googleOAuthLauncherProvider.overrideWithValue(() async => true),
      ]);
      container.listen(authStateControllerProvider, (_, _) {});
      container.listen(googleSignInProvider, (_, _) {});
    });
    tearDown(() => container.dispose());

    AuthStateController controller() => container.read(authStateControllerProvider.notifier);

    test('follows the OAuth callback and falls back to the Google name', () async {
      expect(container.read(authStateControllerProvider), isNull);
      await supabase.completeGoogleSignIn();
      await _settle();
      final user = container.read(authStateControllerProvider);
      expect(user?.id, _googleUser['id']);
      expect(metadataUsername(user), 'Google Athlete');
    });

    test('an invalid refresh token expires the session', () async {
      await supabase.completeGoogleSignIn();
      await _settle();
      supabase.refreshFailure = 400;
      await expectLater(supabase.auth.refreshSession(), throwsA(isA<AuthException>()));
      controller().expireSession();
      await _settle();
      expect(container.read(authStateControllerProvider), isNull);
      expect(controller().sessionExpired, isTrue);
    });

    test('a temporary refresh failure keeps the user signed in', () async {
      await supabase.completeGoogleSignIn();
      await _settle();
      supabase.refreshFailure = 503;
      await expectLater(supabase.auth.refreshSession(), throwsA(isA<AuthRetryableFetchException>()));
      controller().expireSession();
      await _settle();
      expect(container.read(authStateControllerProvider), isNotNull);
      expect(container.read(googleSignInProvider).error, isNull);
    });

    test('a deliberate sign-out is not an expiry', () async {
      await supabase.completeGoogleSignIn();
      await _settle();
      await controller().signOut();
      await _settle();
      expect(container.read(authStateControllerProvider), isNull);
      expect(controller().sessionExpired, isFalse);
    });

    test('a callback error is reported once Google sign-in was started', () async {
      await container.read(googleSignInProvider.notifier).start();
      // The same call supabase_flutter makes when a callback link fails.
      // ignore: invalid_use_of_internal_member
      supabase.auth.notifyException(const AuthException('denied', code: 'access_denied'));
      await _settle();
      expect(container.read(googleSignInProvider).error, 'Sign-in was cancelled.');
    });
  });

  test('a browser that does not open is an error', () async {
    final container = ProviderContainer(overrides: [
      supabaseAuthProvider.overrideWithValue(_FakeSupabase().auth),
      googleOAuthLauncherProvider.overrideWithValue(() async => false),
    ]);
    addTearDown(container.dispose);
    await container.read(googleSignInProvider.notifier).start();
    expect(container.read(googleSignInProvider).error, 'Couldn\'t sign in with Google right now. Please try again.');
    expect(container.read(googleSignInProvider).isLaunching, isFalse);
  });

  testWidgets('cached data is dropped on sign-out and never reaches another account', (tester) async {
    final supabase = _FakeSupabase()..userId = 'user-a';
    await supabase.completeGoogleSignIn();
    var loads = 0;
    // Not autoDispose, like the history, calendar and progress providers.
    final cached = FutureProvider<String>((ref) async {
      loads++;
      return 'data of ${supabase.auth.currentUser!.id}';
    });

    await tester.pumpWidget(AccountScope(
      auth: supabase.auth,
      overrides: [supabaseAuthProvider.overrideWithValue(supabase.auth)],
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Consumer(
          builder: (_, ref, _) => ref.watch(authStateControllerProvider) == null
              ? const Text('signed out')
              : Text(ref.watch(cached).valueOrNull ?? 'loading'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('data of user-a'), findsOneWidget);

    await supabase.auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('signed out'), findsOneWidget);
    await supabase.completeGoogleSignIn();
    await tester.pumpAndSettle();
    expect(find.text('data of user-a'), findsOneWidget);
    expect(loads, 2);

    // An expired session keeps the data for the same user.
    supabase.refreshFailure = 400;
    await expectLater(supabase.auth.refreshSession(), throwsA(isA<AuthException>()));
    await tester.pumpAndSettle();
    expect(find.text('signed out'), findsOneWidget);
    supabase.refreshFailure = null;
    await supabase.completeGoogleSignIn();
    await tester.pumpAndSettle();
    expect(find.text('data of user-a'), findsOneWidget);
    expect(loads, 2);

    // A different user signing in after an expiry starts clean.
    supabase.refreshFailure = 400;
    await expectLater(supabase.auth.refreshSession(), throwsA(isA<AuthException>()));
    await tester.pumpAndSettle();
    supabase.refreshFailure = null;
    supabase.userId = 'user-b';
    await supabase.completeGoogleSignIn();
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump();
      expect(find.text('data of user-a'), findsNothing);
    }
    expect(find.text('data of user-b'), findsOneWidget);
    expect(loads, 3);
  });

  testWidgets('navigation survives a token refresh and an expired session', (tester) async {
    final supabase = _FakeSupabase();
    await supabase.completeGoogleSignIn();
    final container = ProviderContainer(overrides: [
      supabaseAuthProvider.overrideWithValue(supabase.auth),
      profileProvider.overrideWith((ref) => throw Exception('unused')),
      recentWorkoutsProvider.overrideWith((ref) => throw Exception('unused')),
      goalRecommendationsProvider.overrideWith((ref) => throw Exception('unused')),
      calendarEventsProvider.overrideWith((ref) async => []),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (_, ref, _) => MaterialApp.router(routerConfig: ref.watch(routerProvider)),
      ),
    ));
    await tester.pumpAndSettle();
    final router = container.read(routerProvider);
    router.go('/calendar');
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);

    await supabase.auth.refreshSession();
    await tester.pumpAndSettle();
    expect(container.read(routerProvider), same(router));
    expect(find.byType(CalendarScreen), findsOneWidget);

    supabase.refreshFailure = 400;
    await expectLater(supabase.auth.refreshSession(), throwsA(isA<AuthException>()));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    // Google sign-up from the pushed Sign Up screen also lands back in the app.
    router.push('/signup');
    await tester.pumpAndSettle();
    expect(find.byType(SignUpScreen), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    supabase.refreshFailure = null;
    await supabase.completeGoogleSignIn();
    await tester.pumpAndSettle();
    expect(find.byType(SignUpScreen), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.byType(CalendarScreen), findsOneWidget);

    await container.read(authStateControllerProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/signin');
  });
}
