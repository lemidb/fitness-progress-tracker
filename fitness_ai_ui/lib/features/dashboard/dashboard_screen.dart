import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/auth/auth_state.dart';
import '../../core/formatting/icon_utils.dart';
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
    final rawUsername = user?.userMetadata?['username'] as String?;
    // Always display username or 'Athlete' - NEVER raw email address
    final displayName = (rawUsername != null && rawUsername.trim().isNotEmpty)
        ? rawUsername.trim()
        : 'Athlete';

    final theme = Theme.of(context);
    final historyAsync = ref.watch(workoutHistoryProvider);
    final calendarAsync = ref.watch(calendarEventsProvider);
    final profileAsync = ref.watch(profileProvider);
    final recsAsync = ref.watch(goalRecommendationsProvider);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: Text('Dashboard', style: theme.textTheme.headlineLarge),
            actions: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                onPressed: () {},
              ),
              Padding(
                padding: const EdgeInsets.only(right: 16.0),
                child: GestureDetector(
                  onTap: () => context.push('/profile'),
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(Icons.person, color: theme.colorScheme.primary, size: 20),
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
                            Colors.black.withValues(alpha: 0.65),
                            Colors.black.withValues(alpha: 0.30),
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
                                  final goalText = (p.goal ?? 'Set Goal').toUpperCase();
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryGold,
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    child: Text(
                                      goalText,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0B0D12),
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
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => context.go('/workout'),
                            icon: const Icon(Icons.fitness_center),
                            label: const Text('Start Workout Now'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // AI Coaching Focus Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Coaching Focus', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () => context.push('/recommendations'),
                        child: const Text('View All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  recsAsync.when(
                    loading: () => const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    error: (e, st) => Card(
                      elevation: 0,
                      color: theme.colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: theme.colorScheme.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: theme.colorScheme.onSurfaceVariant),
                            const SizedBox(width: 12),
                            const Expanded(child: Text('Log sessions to generate AI Coaching Focus.')),
                            TextButton(
                              onPressed: () => ref.invalidate(goalRecommendationsProvider),
                              child: const Text('Refresh'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    data: (recs) {
                      if (recs.overallStatus == 'profile_incomplete') {
                        return _buildFocusCard(
                          theme,
                          'Complete Athlete Profile',
                          'Set a primary target goal to unlock AI recommendations.',
                          Icons.person_outline,
                          theme.colorScheme.primary,
                          () => context.push('/onboarding'),
                        );
                      } else if (recs.overallStatus == 'insufficient_data') {
                        return _buildFocusCard(
                          theme,
                          'Log Workouts',
                          'Need additional workout sessions to compute AI goal focus.',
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
                          'You\'re On Track',
                          'Keep up your current training routine and session volume!',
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
                              'DO: ${topDo.title}',
                              topDo.action,
                              Icons.play_arrow,
                              AppTheme.successEmerald,
                              () => context.push('/recommendations'),
                            ),
                          if (topDo != null && topDont != null) const SizedBox(height: 8),
                          if (topDont != null)
                            _buildFocusCard(
                              theme,
                              'AVOID: ${topDont.title}',
                              topDont.action,
                              Icons.warning_amber,
                              AppTheme.errorRose,
                              () => context.push('/recommendations'),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 32),

                  // Upcoming Schedule Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Upcoming Schedule', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () => context.push('/calendar'),
                        child: const Text('Calendar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 140,
                    child: calendarAsync.when(
                      loading: () => const Center(child: CircularProgressIndicator()),
                      error: (e, st) => Card(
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
                                    Text('No Workouts Scheduled', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Text('Schedule your upcoming training sessions.', style: theme.textTheme.bodySmall),
                                  ],
                                ),
                              ),
                              FilledButton.tonal(
                                onPressed: () => context.push('/calendar'),
                                child: const Text('Schedule'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (events) {
                        if (events.isEmpty) {
                          return Card(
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
                                        Text('No Workouts Scheduled', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 4),
                                        Text('Schedule your upcoming training sessions.', style: theme.textTheme.bodySmall),
                                      ],
                                    ),
                                  ),
                                  FilledButton.tonal(
                                    onPressed: () => context.push('/calendar'),
                                    child: const Text('Schedule'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return ListView.builder(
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
                                            'AI Warmup Ready',
                                            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Weekly Overview Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Weekly Overview', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  historyAsync.when(
                    loading: () => const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    error: (e, st) {
                      final isImperial = profileAsync.valueOrNull?.unitSystem == 'imperial';
                      return Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              title: 'Total Volume',
                              value: '0',
                              unit: isImperial ? 'lbs' : 'kg',
                              icon: Icons.monitor_weight_outlined,
                              color: AppTheme.secondaryAmber,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              title: 'Workouts',
                              value: '0',
                              unit: 'sessions',
                              icon: Icons.calendar_today_outlined,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      );
                    },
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

                      final isImperial = profileAsync.valueOrNull?.unitSystem == 'imperial';
                      final displayVol = isImperial ? totalVol / 0.45359237 : totalVol;
                      final unitLabel = isImperial ? 'lbs' : 'kg';

                      return Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              title: 'Total Volume',
                              value: displayVol >= 1000
                                  ? '${(displayVol / 1000).toStringAsFixed(1)}k'
                                  : displayVol.toStringAsFixed(0),
                              unit: unitLabel,
                              icon: Icons.monitor_weight_outlined,
                              color: AppTheme.secondaryAmber,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              title: 'Workouts',
                              value: workouts.toString(),
                              unit: 'sessions',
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Recent Activity', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                      TextButton(
                        onPressed: () => context.go('/history'),
                        child: const Text('History'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  historyAsync.when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, st) => Card(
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
                              'No Recent Exercises',
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Log your workouts and exercises to view your activity history.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () => context.go('/workout'),
                              child: const Text('Log Workout'),
                            ),
                          ],
                        ),
                      ),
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
                                  'No Recent Exercises',
                                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Log your workouts and exercises to view your activity history.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: () => context.go('/workout'),
                                  child: const Text('Log Workout'),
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
                          final formattedDate = DateFormat('MMM d, yyyy').format(date);
                          final exName = record.entries.isNotEmpty ? record.entries.first.exercise : 'Workout';
                          final isImperial = profileAsync.valueOrNull?.unitSystem == 'imperial';
                          final vol = isImperial ? record.totalVolume / 0.45359237 : record.totalVolume;
                          final unit = isImperial ? 'lbs' : 'kg';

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
                              subtitle: Text('${record.exerciseCount} Exercises • ${vol.toStringAsFixed(0)} $unit Vol'),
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
                Text(
                  value,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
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
