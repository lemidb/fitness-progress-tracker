import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseAuthProvider = Provider<GoTrueClient>(
  (ref) => Supabase.instance.client.auth,
);

/// The signed-in user, kept in step with Supabase's auth events: password and
/// OAuth sign-in, token refresh, metadata updates, sign-out and expiry.
class AuthStateController extends Notifier<User?> {
  bool _sessionExpired = false;

  /// Whether the last sign-out was an expired session rather than the user's
  /// choice. The router uses it to return to the same place after sign-in.
  bool get sessionExpired => _sessionExpired;

  @override
  User? build() {
    final auth = ref.watch(supabaseAuthProvider);
    final subscription = auth.onAuthStateChange.listen(
      // The stream replays past events to new listeners, so read the client's
      // current user instead of the session carried by the event.
      (change) => _apply(
        auth.currentUser,
        expired: change.signOutReason == SignOutReason.sessionExpired,
      ),
      // Offline token refreshes surface here; the session is still valid.
      onError: (Object _, StackTrace _) {},
    );
    ref.onDispose(subscription.cancel);
    return auth.currentUser;
  }

  void _apply(User? user, {required bool expired}) {
    if (user != null) {
      _sessionExpired = false;
    } else if (state != null) {
      _sessionExpired = expired;
    }
    state = user;
  }

  /// Called when the API rejects the token and it could not be refreshed.
  /// Supabase drops the session itself when the refresh token is invalid; if it
  /// is still there the refresh failed for a temporary reason, so stay signed in.
  void expireSession() {
    if (ref.read(supabaseAuthProvider).currentSession == null) {
      _apply(null, expired: true);
    }
  }

  Future<void> signOut() async {
    try {
      await ref.read(supabaseAuthProvider).signOut();
    } on AuthException {
      // The local session is already cleared; only the server call failed.
    }
  }
}

// Manually define the provider to avoid build_runner/generator crashes
final authStateControllerProvider = NotifierProvider<AuthStateController, User?>(
  AuthStateController.new,
);

/// The chosen username, or the name Google supplied for users who never picked one.
String? metadataUsername(User? user) {
  for (final key in const ['username', 'name', 'full_name']) {
    final value = user?.userMetadata?[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
