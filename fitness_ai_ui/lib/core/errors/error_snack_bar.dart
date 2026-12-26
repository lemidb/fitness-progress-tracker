import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Shows [message] as the only snackbar, replacing any that are showing or queued,
/// so repeated failures never stack up. Use it where the screen has no inline
/// place for the error; never for the same failure as an inline message.
void showErrorSnackBar(ScaffoldMessengerState messenger, String message, {VoidCallback? onRetry}) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorRose,
        duration: const Duration(seconds: 6),
        persist: false,
        action: onRetry == null
            ? null
            : SnackBarAction(label: 'Retry', textColor: Colors.white, onPressed: onRetry),
      ),
    );
}
