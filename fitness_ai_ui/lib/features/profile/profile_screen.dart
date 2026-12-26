import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_state.dart';
import '../../core/providers.dart';

import '../../theme/app_theme.dart';
import '../history/presentation/export_workout_sheet.dart';
import 'application/profile_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _showDeleteAccountDialog(BuildContext context, WidgetRef ref) async {
    bool isConfirmed = false;
    bool isDeleting = false;
    String? errorMessage;

    await showDialog(
      context: context,
      barrierDismissible: !isDeleting,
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

                          try {
                            final api = ref.read(fitnessApiProvider);
                            final res = await api.deleteAccount();

                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }

                            final msg = res['message'] as String? ?? 'Your account and associated data have been permanently deleted.';
                            if (context.mounted) {
                              // Confirmed before signing out, which rebuilds the whole app.
                              await showDialog<void>(
                                context: context,
                                barrierDismissible: false,
                                builder: (done) => AlertDialog(
                                  title: const Text('Account deleted'),
                                  content: Text(msg),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(done), child: const Text('OK')),
                                  ],
                                ),
                              );
                            }

                            // Sign out & clear cached user state
                            await ref.read(authStateControllerProvider.notifier).signOut();
                          } catch (e) {
                            setDialogState(() {
                              isDeleting = false;
                              final errStr = e.toString().replaceAll('Exception: ', '');
                              if (errStr.contains('401')) {
                                errorMessage = 'Session expired. Please sign in again.';
                              } else if (errStr.contains('502') || errStr.contains('503')) {
                                errorMessage = 'Deletion failed or could not be confirmed. Please try again.';
                              } else {
                                errorMessage = 'Failed to delete account: $errStr';
                              }
                            });
                          }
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
                  // Clean Header Banner Card
                  AppGymImage(
                    assetPath: AppAssets.profileBanner,
                    height: 180,
                    borderRadius: BorderRadius.circular(20),
                    fallbackIcon: Icons.person_pin,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => context.push('/onboarding'),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.4),
                          ),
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
                                            color: AppTheme.darkText,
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
                                              color: AppTheme.darkText.withValues(alpha: 0.8),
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
                                            color: AppTheme.primaryGold,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, color: AppTheme.darkText),
                                onPressed: () => context.push('/onboarding'),
                                tooltip: 'Edit profile',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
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
                      profileAsync.valueOrNull?.unitSystem == 'imperial'
                          ? 'Imperial (lb, ft/in)'
                          : 'Metric (kg, cm)',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/onboarding'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Theme'),
                    trailing: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode)),
                        ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto)),
                        ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode)),
                      ],
                      selected: {themeMode},
                      onSelectionChanged: (Set<ThemeMode> newSelection) {
                        ref.read(themeModeProvider.notifier).setThemeMode(newSelection.first);
                      },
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
