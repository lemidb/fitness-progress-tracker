import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/profile/application/profile_provider.dart';

/// Call after the username (Supabase user metadata) changes.
///
/// Refreshes the Supabase session so `currentUser.userMetadata` carries the new
/// value, and reloads the profile, which every greeting reads first. The refresh
/// also updates `authStateControllerProvider`; navigation is unaffected because
/// the router only reacts when a different user signs in or out.
Future<void> refreshAuthUser(WidgetRef ref) async {
  try {
    await Supabase.instance.client.auth.refreshSession();
  } catch (_) {
    // Non-fatal: the profile endpoint already returns the new username.
  }
  ref.invalidate(profileProvider);
}
