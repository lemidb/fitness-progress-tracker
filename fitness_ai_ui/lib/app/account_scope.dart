import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors/error_log.dart';

/// The root [ProviderScope], replaced on sign-out and when the account changes.
///
/// Every provider, including cached API data, filters and workout drafts,
/// belongs to one account. Invalidating them one by one is not enough: Riverpod
/// keeps the previous value readable while it reloads. An expired session keeps
/// the scope until someone signs in: the same user then loses no unsaved work,
/// and a different one starts clean.
class AccountScope extends StatefulWidget {
  const AccountScope({
    super.key,
    required this.auth,
    this.overrides = const [],
    required this.child,
  });

  final GoTrueClient auth;
  final List<Override> overrides;
  final Widget child;

  @override
  State<AccountScope> createState() => _AccountScopeState();
}

class _AccountScopeState extends State<AccountScope> {
  late final StreamSubscription<AuthState> _subscription;
  late String? _accountId = widget.auth.currentUser?.id;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _subscription = widget.auth.onAuthStateChange.listen(
      _onAuthChange,
      onError: (Object _, StackTrace _) {},
    );
  }

  void _onAuthChange(AuthState change) {
    // The stream replays past events, so compare with the client's current user.
    final id = widget.auth.currentUser?.id;
    if (id == _accountId) return;
    final expired = change.signOutReason == SignOutReason.sessionExpired;
    if (id == null && (change.event != AuthChangeEvent.signedOut || expired)) return;
    // Nothing is cached before the first sign-in, so there is nothing to drop.
    if (_accountId != null) setState(() => _generation++);
    _accountId = id;
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
        key: ValueKey(_generation),
        overrides: widget.overrides,
        observers: const [ErrorLogObserver()],
        child: widget.child,
      );
}
