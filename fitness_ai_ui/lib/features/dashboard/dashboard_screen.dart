import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/auth/auth_state.dart';
import '../../core/formatting/icon_utils.dart';
import '../../core/formatting/units.dart';
import '../../theme/app_theme.dart';
import '../calendar/application/calendar_provider.dart';
import '../history/application/history_provider.dart';
import '../profile/application/profile_provider.dart';
import '../recommendations/application/recommendations_provider.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateControllerProvider);
    final theme = Theme.of(context);
    final historyAsync = ref.watch(workoutHistoryProvider);
    final calendarAsync = ref.watch(calendarEventsProvider);
    final profileAsync = ref.watch(profileProvider);
    final recsAsync = ref.watch(goalRecommendationsProvider);
    final units = ref.watch(unitsProvider);

    // Profile first (fresh after an edit), then session metadata; never the email address.
    final displayName = [
      profileAsync.valueOrNull?.username,
      user?.userMetadata?['username'] as String?,
    ].map((name) => name?.trim() ?? '').firstWhere((name) => name.isNotEmpty, orElse: () => 'Athlete');

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: Text('Dashboard', style: theme.textTheme.headlineLarge),
            actions: [
              IconButton(
                tooltip: 'AI Labs',
                icon: const Icon(Icons.auto_awesome_outlined),
                onPressed: () => context.push('/ai-labs'),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: IconButton(
                  tooltip: 'Profile',
                  onPressed: () => context.go('/profile'),
                  icon: CircleAvatar(
                    radius: 16,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(Icons.person, color: theme.colorScheme.primary, size: 18),
                  ),
                ),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Hero Banner Card
                  AppGymImage(
                    assetPath: AppAssets.heroGym,
                    height: 200,
                    borderRadius: BorderRadius.circular(24),
                    fallbackIcon: Icons.fitness_center,
                    fallbackGradientColors: [
                      theme.colorScheme.primary,
                      theme.colorScheme.secondary,
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: LinearGradient(
                          colors: [
                            theme.colorScheme.scrim.withValues(alpha: 0.65),
                            theme.colorScheme.scrim.withValues(alpha: 0.30),
                          ],
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'WELCOME BACK',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppTheme.primaryGold,
                                    letterSpacing: 2.0,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              profileAsync.when(
                                data: (p) {
                                  final goalText = (p.goal ?? 'Set goal').replaceAll('_', ' ').toUpperCase();
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryGold,
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: Text(
                                      goalText,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                                    ),
                                  );
                                },
                                loading: () => const SizedBox.shrink(),
                                error: (e, st) => const SizedBox.shrink(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: AppTheme.darkText,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => context.go('/workout'),
                            icon: const Icon(Icons.fitness_center),
                            label: const Text('Start workout'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // AI Coaching Focus Section
                  _SectionHeader(title: 'Coaching focus', actionLabel: 'View all', onAction: () => context.push('/recommendations')),
                  const SizedBox(height: 8),
                  recsAsync.when(
                    loading: () => const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    error: (e, st) => _SectionError(
                      message: 'Couldn\'t load your coaching focus. ${_errorText(e)}',
                      onRetry: () => ref.invalidate(goalRecommendationsProvider),
                    ),
                    data: (recs) {
                      if (recs.overallStatus == 'profile_incomplete') {
                        return _buildFocusCard(
                          theme,
                          'Finish your profile',
                          'Set your goal to get coaching recommendations.',
                          Icons.person_outline,
                          theme.colorScheme.primary,
                          () => context.push('/onboarding'),
                        );
                      } else if (recs.overallStatus == 'insufficient_data') {
                        return _buildFocusCard(
                          theme,
                          'Keep logging',
                          'A few more sessions and your coaching focus will appear here.',
                          Icons.query_stats,
                          theme.colorScheme.primary,
                          () => context.go('/workout'),
                        );
                      }

                      final topDo = recs.doRecommendations.isNotEmpty ? recs.doRecommendations.first : null;
                      final topDont = recs.dontRecommendations.isNotEmpty ? recs.dontRecommendations.first : null;

                      if (topDo == null && topDont == null) {
                        return _buildFocusCard(
                          theme,
                          'You\'re on track',
                          'Keep your current routine and session volume.',
                          Icons.check_circle,
                          AppTheme.successEmerald,
                          null,
                        );
                      }

                      return Column(
                        children: [
                          if (topDo != null)
                            _buildFocusCard(
                              theme,
                              'Do: ${topDo.title}',
                              topDo.action,
                              Icons.play_arrow,
                              AppTheme.successEmerald,
                              () => context.push('/recommendations'),
                            ),
                          if (topDo != null && topDont != null) const SizedBox(height: 8),
                          if (topDont != null)
                            _buildFocusCard(
                              theme,
                              'Avoid: ${topDont.title}',
                              topDont.action,
                              Icons.warning_amber,
                              AppTheme.errorRose,
                              () => context.push('/recommendations'),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  _buildFocusCard(
                    theme,
                    'AI Labs',
                    'Form check from a video, plus training analytics across your sessions.',
                    Icons.auto_awesome,
                    theme.colorScheme.primary,
                    () => context.push('/ai-labs'),
                  ),
                  const SizedBox(height: 32),

                  // Upcoming Schedule Section
                  _SectionHeader(title: 'Upcoming', actionLabel: 'Calendar', onAction: () => context.push('/calendar')),
                  const SizedBox(height: 8),
                  calendarAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (e, st) => _SectionError(
                        message: 'Couldn\'t load your schedule. ${_errorText(e)}',
                        onRetry: () => ref.invalidate(calendarEventsProvider),
                      ),
                      data: (events) {
                        if (events.isEmpty) {
                          return Card(
                            margin: EdgeInsets.zero,
                            elevation: 0,
                            color: theme.colorScheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(color: theme.colorScheme.outlineVariant),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.surfaceContainerHighest,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.event_note, color: theme.colorScheme.primary),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Nothing scheduled',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Plan your next training session.',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  FilledButton.tonal(
                                    // The theme's full-width minimum can't size inside a Row.
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                    ),
                                    onPressed: () => context.push('/calendar'),
                                    child: const Text('Schedule'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return SizedBox(
                          height: 140,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: events.length,
                            itemBuilder: (context, index) {
                              final event = events[index];
                              final formattedDate = DateFormat('MMM d, h:mm a').format(event.startAt);
                              return Container(
                                width: 220,
                                margin: const EdgeInsets.only(right: 12),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: theme.colorScheme.outlineVariant),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.event, size: 16, color: theme.colorScheme.primary),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            formattedDate,
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: theme.colorScheme.primary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(event.title, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    const Spacer(),
                                    if (event.aiInsights != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.primaryContainer,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.auto_awesome, size: 12, color: theme.colorScheme.onPrimaryContainer),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Warm-up ready',
                                              style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 32),

                  // Weekly Overview Section
                  const _SectionHeader(title: 'Last 7 days'),
                  const SizedBox(height: 12),
                  historyAsync.when(
                    loading: () => const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    error: (e, st) => _SectionError(
                      message: 'Couldn\'t load your weekly stats. ${_errorText(e)}',
                      onRetry: () => ref.invalidate(workoutHistoryProvider),
                    ),
                    data: (response) {
                      double totalVol = 0;
                      int workouts = 0;
                      final now = DateTime.now();
                      final oneWeekAgo = now.subtract(const Duration(days: 7));
                      for (var record in response.records) {
                        final date = record.startedAt;
                        if (date.isAfter(oneWeekAgo)) {
                          totalVol += record.totalVolume;
                          workouts++;
                        }
                      }

                      return Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              title: 'Volume',
                              value: units.formatVolume(totalVol, withUnit: false),
                              unit: units.weightLabel,
                              icon: Icons.monitor_weight_outlined,
                              color: AppTheme.secondaryAmber,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              title: 'Workouts',
                              value: workouts.toString(),
                              unit: workouts == 1 ? 'session' : 'sessions',
                              icon: Icons.calendar_today_outlined,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 32),

                  // Recent Activity Section
                  _SectionHeader(title: 'Recent activity', actionLabel: 'History', onAction: () => context.go('/history')),
                  const SizedBox(height: 8),
                  historyAsync.when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, st) => _SectionError(
                      message: 'Couldn\'t load recent activity. ${_errorText(e)}',
                      onRetry: () => ref.invalidate(workoutHistoryProvider),
                    ),
                    data: (response) {
                      if (response.records.isEmpty) {
                        return Card(
                          elevation: 0,
                          color: theme.colorScheme.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(color: theme.colorScheme.outlineVariant),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surfaceContainerHighest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(Icons.history_toggle_off, size: 36, color: theme.colorScheme.primary),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No workouts yet',
                                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Your latest sessions will show up here.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: () => context.go('/workout'),
                                  child: const Text('Log a workout'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final recentRecords = response.records.take(3).toList();
                      return Column(
                        children: recentRecords.map((record) {
                          final date = record.startedAt;
                          final formattedDate = DateFormat('EEE, MMM d').format(date.toLocal());
                          final exName = record.entries.isNotEmpty ? record.entries.first.exercise : 'Workout';

                          return Card(
                            elevation: 0,
                            margin: const EdgeInsets.only(bottom: 8),
                            color: theme.colorScheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(color: theme.colorScheme.outlineVariant),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: theme.colorScheme.primaryContainer,
                                child: Icon(getIconForExercise(exName), color: theme.colorScheme.primary),
                              ),
                              title: Text(formattedDate, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                '$exName${record.exerciseCount > 1 ? ' +${record.exerciseCount - 1}' : ''} • ${units.formatVolume(record.totalVolume)}',
                                style: tabular(theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => context.go('/history'),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFocusCard(
    ThemeData theme,
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback? onTap,
  ) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(Icons.arrow_forward_ios, size: 14, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tabular(theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    )),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


String _errorText(Object error) => error.toString().replaceAll('Exception: ', '');

/// Inline error for a dashboard section: says the load failed (never shows zeros
/// or an empty state in its place) and offers a retry.
class _SectionError extends StatelessWidget {
  const _SectionError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.cloud_off, color: theme.colorScheme.error),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

/// Section title that ellipsizes on narrow screens or large text, with an optional action.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
