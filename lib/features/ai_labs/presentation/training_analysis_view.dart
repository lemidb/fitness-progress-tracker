import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/formatting/icon_utils.dart';
import '../../../theme/app_theme.dart';
import '../application/training_analysis_provider.dart';
import '../data/training_analysis_dtos.dart';

class TrainingAnalysisView extends ConsumerWidget {
  const TrainingAnalysisView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final asyncAnalysis = ref.watch(trainingAnalysisProvider);
    final days = ref.watch(trainingAnalysisDaysProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(trainingAnalysisProvider);
        await ref.read(trainingAnalysisProvider.future);
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 30, label: Text('30d')),
                        ButtonSegment(value: 90, label: Text('90d')),
                        ButtonSegment(value: 365, label: Text('1yr')),
                      ],
                      selected: {days},
                      onSelectionChanged: (set) =>
                          ref.read(trainingAnalysisDaysProvider.notifier).state = set.first,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGold,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Text(
                      'AI Analytics',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B0D12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          asyncAnalysis.when(
            loading: () => const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, st) => SliverFillRemaining(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.analytics_outlined, size: 56, color: AppTheme.errorRose),
                      const SizedBox(height: 16),
                      Text(
                        'Unable to calculate training analytics',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Ensure you have logged workout sessions in this timeframe.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => ref.invalidate(trainingAnalysisProvider),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry Analysis'),
                      )
                    ],
                  ),
                ),
              ),
            ),
            data: (data) {
              if (data.sessionsAnalyzed == 0) {
                return SliverFillRemaining(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                          side: BorderSide(color: theme.colorScheme.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.query_stats,
                                  size: 48,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                'No Session Data Available',
                                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Log your training sessions to unlock automated volume tracking, 1RM estimations, and AI insights.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 24),
                              FilledButton(
                                onPressed: () => context.go('/workout'),
                                child: const Text('Log First Session'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              return SliverList(
                delegate: SliverChildListDelegate([
                  if (data.truncated)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: theme.colorScheme.secondary.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, size: 20, color: theme.colorScheme.secondary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Displaying top 200 sessions analyzed for performance optimal rendering.',
                              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSecondaryContainer),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Overview Stats
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            title: 'Sessions',
                            value: '${data.sessionsAnalyzed}',
                            icon: Icons.calendar_today,
                            color: AppTheme.infoBlue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (data.totalReps > 0) ...[
                          Expanded(
                            child: _StatCard(
                              title: 'Total Vol',
                              value: '${(data.totalVolumeKgReps / 1000).toStringAsFixed(1)}k',
                              icon: Icons.monitor_weight,
                              color: AppTheme.secondaryAmber,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              title: 'Total Reps',
                              value: '${data.totalReps}',
                              icon: Icons.repeat,
                              color: AppTheme.successEmerald,
                            ),
                          ),
                        ]
                      ],
                    ),
                  ),

                  // General AI Recommendations
                  if (data.generalRecommendations.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: Text(
                        'AI Training Recommendations',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Derived from automated execution analysis across your recent workouts.',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...data.generalRecommendations.map(
                      (rec) => Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: theme.colorScheme.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.check_circle, size: 20, color: theme.colorScheme.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  rec,
                                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Exercise Progress
                  if (data.exerciseProgress.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: Text(
                        'Key Exercise Trends & 1RMs',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    ...data.exerciseProgress.map((ex) => _buildProgressCard(theme, ex)),
                  ],

                  // Sessions Timeline
                  if (data.sessions.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                      child: Text(
                        'Analyzed Workout Sessions',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    ...data.sessions.map((session) => _buildSessionTile(theme, session)),
                    const SizedBox(height: 48),
                  ],
                ]),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProgressCard(ThemeData theme, ExerciseProgressInfo ex) {
    IconData trendIcon = Icons.trending_flat;
    Color trendColor = theme.colorScheme.onSurfaceVariant;
    if (ex.trend == 'up') {
      trendIcon = Icons.trending_up;
      trendColor = AppTheme.successEmerald;
    } else if (ex.trend == 'down') {
      trendIcon = Icons.trending_down;
      trendColor = AppTheme.errorRose;
    }

    final changeStr = ex.estimated1rmChangePercent != null
        ? '${ex.estimated1rmChangePercent! > 0 ? '+' : ''}${ex.estimated1rmChangePercent!.toStringAsFixed(1)}%'
        : 'WIP';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(getIconForExercise(ex.exercise), color: theme.colorScheme.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ex.exercise, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      Text('${ex.workoutCount} sessions analyzed', style: theme.textTheme.labelSmall),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: trendColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(trendIcon, size: 16, color: trendColor),
                      const SizedBox(width: 4),
                      Text(
                        changeStr,
                        style: TextStyle(color: trendColor, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                )
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Latest 1RM', style: theme.textTheme.labelMedium),
                    Text('${ex.latestEstimated1rmKg.toStringAsFixed(1)} kg', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Peak 1RM', style: theme.textTheme.labelMedium),
                    Text('${ex.bestEstimated1rmKg.toStringAsFixed(1)} kg', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Vol Delta', style: theme.textTheme.labelMedium),
                    Text(
                      ex.volumeChangePercent != null
                          ? '${ex.volumeChangePercent! > 0 ? '+' : ''}${ex.volumeChangePercent!.toStringAsFixed(1)}%'
                          : 'WIP',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ],
            ),
            if (ex.recommendation.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  ex.recommendation,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSessionTile(ThemeData theme, TrainingSessionInfo session) {
    if (session.exerciseCount == 0 || session.entries.isEmpty) {
      return const SizedBox.shrink();
    }

    final date = DateTime.tryParse(session.startedAt) ?? DateTime.now();
    final formattedDate = DateFormat('MMM d, yyyy • h:mm a').format(date);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: ExpansionTile(
        leading: Icon(Icons.fitness_center, color: theme.colorScheme.primary),
        title: Text(formattedDate, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(
          '${session.exerciseCount} exercises • ${session.totalReps} reps • ${session.volumeKgReps.toStringAsFixed(0)} kg volume',
          style: theme.textTheme.bodySmall,
        ),
        children: session.entries.map((entry) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.exercise,
                  style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ...entry.sets.map((s) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 50,
                            child: Text(
                              'Set ${s.setNumber}',
                              style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          Expanded(
                            child: Text('${s.weightKg} kg x ${s.reps} reps', style: theme.textTheme.bodySmall),
                          ),
                          if (s.rpe != null)
                            Expanded(
                              child: Text('RPE ${s.rpe}', style: theme.textTheme.bodySmall),
                            ),
                          Expanded(
                            child: Text(
                              '1RM: ${s.estimated1rmKg.toStringAsFixed(1)} kg',
                              style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                    ))
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: color)),
            Text(title, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
