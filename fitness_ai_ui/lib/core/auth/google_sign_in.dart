import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_state.dart';

/// Must match the intent-filter in AndroidManifest.xml, CFBundleURLTypes in
/// Info.plist and the Redirect URLs allow-list in Supabase. URI schemes cannot
/// contain underscores, so this is not identical to the Android application ID.
const oauthCallbackScheme = 'com.example.fitnessaiui';
const oauthCallbackHost = 'login-callback';
const oauthRedirectUri = '$oauthCallbackScheme://$oauthCallbackHost';

bool isAuthCallbackUri(Uri uri) =>
    uri.scheme == oauthCallbackScheme && uri.host == oauthCallbackHost;

/// Opens Google's consent page. Returns false if no browser could be opened.
final googleOAuthLauncherProvider = Provider<Future<bool> Function()>((ref) {
  return () => ref.read(supabaseAuthProvider).signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : oauthRedirectUri,
        // Google blocks embedded web views, and only a real browser reliably
        // hands the custom scheme back to the app.
        authScreenLaunchMode:
            kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
});

class GoogleSignInState {
  const GoogleSignInState({this.isLaunching = false, this.error});

  final bool isLaunching;
  final String? error;
}

/// Starts Google sign-in/sign-up and reports failures. Success is not reported
/// here: the callback creates a session, and `authStateControllerProvider`
/// follows it.
class GoogleSignInController extends Notifier<GoogleSignInState> {
  bool _awaitingCallback = false;

  @override
  GoogleSignInState build() {
    final auth = ref.watch(supabaseAuthProvider);
    final subscription = auth.onAuthStateChange.listen(
      (change) {
        if (change.session != null) _awaitingCallback = false;
      },
      onError: (Object error, StackTrace _) {
        // The stream also carries unrelated errors, such as offline refreshes.
        if (!_awaitingCallback) return;
        _awaitingCallback = false;
        state = GoogleSignInState(error: googleSignInErrorMessage(error));
      },
    );
    ref.onDispose(subscription.cancel);
    return const GoogleSignInState();
  }

  Future<void> start() async {
    if (state.isLaunching) return;
    state = const GoogleSignInState(isLaunching: true);
    _awaitingCallback = true;
    try {
      final opened = await ref.read(googleOAuthLauncherProvider)();
      if (!opened) throw const AuthException('Could not open the browser.');
      state = const GoogleSignInState();
    } catch (error) {
      _awaitingCallback = false;
      state = GoogleSignInState(error: googleSignInErrorMessage(error));
    }
  }

  void clearError() {
    if (state.error != null) state = const GoogleSignInState();
  }
}

final googleSignInProvider =
    NotifierProvider<GoogleSignInController, GoogleSignInState>(
  GoogleSignInController.new,
);

String googleSignInErrorMessage(Object error) {
  if (error is AuthRetryableFetchException) {
    return 'Could not reach the sign-in service. Check your connection and try again.';
  }
  if (error is AuthException) {
    if (error.code == 'access_denied') return 'Google sign-in was cancelled.';
    return error.message;
  }
  return 'Google sign-in failed. Please try again.';
}
