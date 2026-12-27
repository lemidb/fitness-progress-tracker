import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors/app_exception.dart';
import '../../core/errors/error_log.dart';
import '../../core/errors/error_messages.dart';
import '../../core/errors/error_snack_bar.dart';
import '../../core/errors/inline_error.dart';
import '../../core/auth/auth_state.dart';
import '../../core/providers.dart';

import '../history/presentation/export_workout_sheet.dart';
import 'application/profile_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _openPrivacyPolicy(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final url = Uri.parse(ref.read(appConfigProvider).apiBaseUrl).resolve('/privacy');
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e, st) {
      logError(e, st, context: 'Opening the privacy policy failed');
    }
    if (!opened) showErrorSnackBar(messenger, 'Couldn\'t open the privacy policy. Please try again.');
  }

  Future<void> _showDeleteAccountDialog(BuildContext screenContext, WidgetRef ref) async {
    bool isConfirmed = false;
    bool isDeleting = false;
    String? errorMessage;

    await showDialog(
      context: screenContext,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final theme = Theme.of(context);
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error, size: 28),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Delete account',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This is permanent. Your account, profile, workout history and related data will be removed.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Optional Export Workouts First Step
                    OutlinedButton.icon(
                      onPressed: isDeleting
                          ? null
                          : () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: theme.colorScheme.surface,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                                ),
                                builder: (ctx) => const ExportWorkoutSheet(),
                              );
                            },
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Export workouts first (optional)'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline, color: theme.colorScheme.error, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                errorMessage!,
                                style: TextStyle(
                                  color: theme.colorScheme.onErrorContainer,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    CheckboxListTile(
                      value: isConfirmed,
                      onChanged: isDeleting
                          ? null
                          : (val) {
                              setDialogState(() => isConfirmed = val ?? false);
                            },
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'I understand that my account and data will be permanently deleted.',
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: (isConfirmed && !isDeleting)
                      ? () async {
                          setDialogState(() {
                            isDeleting = true;
                            errorMessage = null;
                          });

                          String done;
                          try {
                            await ref.read(fitnessApiProvider).deleteAccount();
                            done = 'Your account and its data have been permanently deleted.';
                          } catch (e, st) {
                            logError(e, st, context: 'Deleting the account failed');
                            final message = userMessage(
                              e,
                              action: 'delete your account',
                              unconfirmed: 'Couldn\'t confirm the deletion. Please try again.',
                            );
                            if (e is! AppException || e.code != 'account_deletion_incomplete') {
                              if (!ctx.mounted) return;
                              setDialogState(() {
                                isDeleting = false;
                                errorMessage = message;
                              });
                              return;
                            }
                            // The account itself is gone, so finish as a deletion.
                            done = message;
                          }

                          final auth = ref.read(authStateControllerProvider.notifier);
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                            // Confirmed before signing out, which rebuilds the whole app.
                            await showDialog<void>(
                              context: screenContext,
                              barrierDismissible: false,
                              builder: (dialog) => AlertDialog(
                                title: const Text('Account deleted'),
                                content: Text(done),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('OK')),
                                ],
                              ),
                            );
                          }
                          await auth.signOut();
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    foregroundColor: theme.colorScheme.onError,
                  ),
                  child: isDeleting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.onError,
                          ),
                        )
                      : const Text('Delete permanently'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateControllerProvider);
    final userMetaName = metadataUsername(user);
    final email = user?.email;
    final themeMode = ref.watch(themeModeProvider);
    final profileAsync = ref.watch(profileProvider);

    // Profile first (fresh after an edit), then session metadata.
    final displayName = [profileAsync.valueOrNull?.username, userMetaName]
        .map((name) => name?.trim() ?? '')
        .firstWhere((name) => name.isNotEmpty, orElse: () => 'Athlete');

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(profileProvider);
          try {
            await ref.read(profileProvider.future);
          } catch (_) {
            // Settings stay usable; the header falls back to session details.
          }
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => context.push('/onboarding'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 8, 20),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 32,
                              backgroundColor: Theme.of(context).colorScheme.primary,
                              child: Icon(Icons.person, size: 36, color: Theme.of(context).colorScheme.onPrimary),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    displayName,
                                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (email != null && email.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      email,
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Text(
                                    'Edit profile',
                                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => context.push('/onboarding'),
                              tooltip: 'Edit profile',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (profileAsync.hasError && !profileAsync.isLoading) ...[
                    const SizedBox(height: 12),
                    InlineError(userMessage(profileAsync.error!, action: 'load your profile')),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => ref.invalidate(profileProvider),
                        child: const Text('Retry'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Preferences Section
                  Text('Preferences', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Goal & training'),
                    subtitle: const Text('Goal, schedule, equipment and limits'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/onboarding'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.straighten),
                    title: const Text('Units'),
                    subtitle: Text(
                      switch (profileAsync.valueOrNull?.unitSystem) {
                        // Not loaded: don't claim a setting we haven't seen.
                        null => 'Kilograms or pounds',
                        'imperial' => 'Imperial (lb, ft/in)',
                        _ => 'Metric (kg, cm)',
                      },
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/onboarding'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Theme'),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SegmentedButton<ThemeMode>(
                        // Fills the row, so all segments get the same width.
                        expandedInsets: EdgeInsets.zero,
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        segments: const [
                          ButtonSegment(value: ThemeMode.light, label: _SegmentLabel('Light')),
                          ButtonSegment(value: ThemeMode.system, label: _SegmentLabel('System')),
                          ButtonSegment(value: ThemeMode.dark, label: _SegmentLabel('Dark')),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (Set<ThemeMode> newSelection) {
                          ref.read(themeModeProvider.notifier).setThemeMode(newSelection.first);
                        },
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.download_outlined),
                    title: const Text('Export workouts'),
                    subtitle: const Text('Download your history as JSON or CSV'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                        ),
                        builder: (ctx) => const ExportWorkoutSheet(),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // About Section
                  Text('About', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Privacy policy'),
                    subtitle: const Text('What we collect and how to delete it'),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => _openPrivacyPolicy(context, ref),
                  ),
                  const ListTile(
                    leading: Icon(Icons.health_and_safety_outlined),
                    title: Text('Not medical advice'),
                    subtitle: Text(
                      'JemawLift is not a medical device. Talk to a healthcare professional before changing how you train.',
                    ),
                  ),
                  const SizedBox(height: 32),
                  const Divider(),
                  const SizedBox(height: 32),

                  // Sign Out Action
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(authStateControllerProvider.notifier).signOut();
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign out'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.onSurface,
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Delete Account Action
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () => _showDeleteAccountDialog(context, ref),
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('Delete account'),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stays on one line, shrinking for large text sizes instead of wrapping.
class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}
