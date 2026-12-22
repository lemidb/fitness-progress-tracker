import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/profile/application/profile_provider.dart';

/// Call after the username (Supabase user metadata) changes.
///
/// Refreshes the Supabase session so `currentUser.userMetadata` carries the new
/// value, and reloads the profile, which every greeting reads first. It does not
/// push a new user into `authStateControllerProvider`: the router watches that
/// provider, and replacing it would rebuild the router and reset navigation.
Future<void> refreshAuthUser(WidgetRef ref) async {
  try {
    await Supabase.instance.client.auth.refreshSession();
  } catch (_) {
    // Non-fatal: the profile endpoint already returns the new username.
  }
  ref.invalidate(profileProvider);
}
