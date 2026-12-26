import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/error_messages.dart';
import '../../../theme/app_theme.dart';
import '../application/recommendations_provider.dart';
import '../data/recommendation_dtos.dart';

class GoalRecommendationsScreen extends ConsumerStatefulWidget {
  const GoalRecommendationsScreen({super.key});

  @override
  ConsumerState<GoalRecommendationsScreen> createState() => _GoalRecommendationsScreenState();
}

class _GoalRecommendationsScreenState extends ConsumerState<GoalRecommendationsScreen> {
  int _selectedDayIndex = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = ref.watch(recommendationDaysProvider);
    final asyncRecs = ref.watch(goalRecommendationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Training Plan & Recommendations'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(goalRecommendationsProvider);
            },
            tooltip: 'Refresh Plan',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(goalRecommendationsProvider);
          await ref.read(goalRecommendationsProvider.future);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'History Calibration Window',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 30, label: Text('30d')),
                        ButtonSegment(value: 56, label: Text('8w')),
                        ButtonSegment(value: 90, label: Text('90d')),
                      ],
                      selected: {days},
                      onSelectionChanged: (set) {
                        setState(() => _selectedDayIndex = 0);
                        ref.read(recommendationDaysProvider.notifier).state = set.first;
                      },
                    ),
                  ],
                ),
              ),
            ),

            asyncRecs.when(
              loading: () => const SliverFillRemaining(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Generating personalized AI plan & recommendations...'),
                    ],
                  ),
                ),
              ),
              error: (e, st) => SliverFillRemaining(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
                      const SizedBox(height: 16),
                      Text(
                        'Couldn\'t load your recommendations',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          userMessage(e),
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: () => ref.invalidate(goalRecommendationsProvider),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      )
                    ],
                  ),
                ),
              ),
              data: (data) {
                if (data.overallStatus == 'profile_incomplete') {
                  return SliverFillRemaining(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.assignment_ind_outlined, size: 64, color: theme.colorScheme.primary),
                            const SizedBox(height: 16),
                            Text(
                              'Profile Setup Incomplete',
                              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Please select your target physique goal and body metrics so AI can generate your tailored training plan.',
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 28),
                            FilledButton.icon(
                              onPressed: () => context.push('/onboarding'),
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Update Physique Goal'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return SliverList(
                  delegate: SliverChildListDelegate([
                    // Calibration Status Banner
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              data.overallStatus == 'insufficient_data'
                                  ? Icons.info_outline
                                  : Icons.check_circle_outline,
                              color: data.overallStatus == 'insufficient_data'
                                  ? theme.colorScheme.primary
                                  : AppTheme.successEmerald,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                data.overallStatus == 'insufficient_data'
                                    ? 'Starter plan ready (${data.sessionsAnalyzed} sessions / ${data.setsAnalyzed} sets analyzed). Log more workouts for continuous AI calibration.'
                                    : 'Calibrated from ${data.sessionsAnalyzed} sessions and ${data.setsAnalyzed} sets over the last ${data.lookbackDays} days.',
                                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Section 1: AI Training Plan (Primary Result)
                    if (data.plan != null && data.plan!.schedule.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Text(
                          'YOUR TAILORED AI PLAN',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      _buildPlanCard(theme, data.plan!),
                    ],

                    // Section 2: Actionable Recommendations (TO DO & AVOID)
                    if (data.doRecommendations.isNotEmpty || data.dontRecommendations.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                        child: Text(
                          'COACHING FOCUS & RULES',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (data.doRecommendations.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: Text(
                            'DO RECOMMENDATIONS',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.successEmerald,
                            ),
                          ),
                        ),
                        ...data.doRecommendations.map((r) => _buildRecCard(theme, r, AppTheme.successEmerald)),
                      ],
                      if (data.dontRecommendations.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Text(
                            'AVOID / CAUTION',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.errorRose,
                            ),
                          ),
                        ),
                        ...data.dontRecommendations.map((r) => _buildRecCard(theme, r, AppTheme.errorRose)),
                      ],
                    ],
                    const SizedBox(height: 40),
                  ]),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlanCard(ThemeData theme, AiPlan plan) {
    final schedule = plan.schedule;
    if (_selectedDayIndex >= schedule.length) {
      _selectedDayIndex = 0;
    }
    final activeDay = schedule[_selectedDayIndex];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Plan Title & Duration Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.title,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (plan.progressionRule.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Progression: ${plan.progressionRule}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    '${plan.durationWeeks} Wks',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),

            // Segmented Day Selector
            Text(
              'Select Training Day',
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(schedule.length, (idx) {
                  final day = schedule[idx];
                  final isSelected = idx == _selectedDayIndex;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ChoiceChip(
                      label: Text(day.label),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) setState(() => _selectedDayIndex = idx);
                      },
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),

            // Active Day Focus & Duration Header
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.fitness_center, size: 18, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Focus: ${activeDay.focus}',
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Icon(Icons.timer_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        '${activeDay.durationMinutes} min',
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Exercises List for Selected Day
            Text(
              'Prescribed Exercises (${activeDay.exercises.length})',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (activeDay.exercises.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No specific exercises prescribed for this day.'),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: activeDay.exercises.length,
                separatorBuilder: (ctx, i) => const Divider(height: 16),
                itemBuilder: (ctx, idx) {
                  final ex = activeDay.exercises[idx];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              ex.name,
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              ex.muscleGroup.toUpperCase(),
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          _MetricPill('Sets', '${ex.sets}'),
                          _MetricPill('Reps', ex.repRange),
                          _MetricPill('Rest', '${ex.restSeconds}s'),
                          _MetricPill('RPE', ex.rpe),
                        ],
                      ),
                      if (ex.progression.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Note: ${ex.progression}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),

            const SizedBox(height: 20),

            // Coaching Notes Card
            if (plan.coachingNotes.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline, size: 16, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          'Coaching Rules & Strategy',
                          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...plan.coachingNotes.map((note) => Padding(
                          padding: const EdgeInsets.only(bottom: 4.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('• ', style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.primary)),
                              Expanded(
                                child: Text(
                                  note,
                                  style: theme.textTheme.bodySmall?.copyWith(height: 1.3),
                                ),
                              ),
                            ],
                          ),
                        )),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Action Button: Start/Log Workout
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => context.go('/workout'),
                icon: const Icon(Icons.play_arrow),
                label: Text('Log ${activeDay.label} Workout'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecCard(ThemeData theme, RecommendationItem item, Color color) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.5)),
      ),
      child: ExpansionTile(
        leading: Icon(
          item.status == 'actionable'
              ? Icons.play_arrow
              : (item.status == 'clear' ? Icons.check_circle : Icons.warning_amber),
          color: color,
        ),
        title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(item.action, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reasoning', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(item.reason, style: theme.textTheme.bodyMedium),
                if (item.exercise != null || item.muscleGroup != null) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (item.exercise != null) _buildBadge(theme, Icons.fitness_center, item.exercise!),
                      if (item.muscleGroup != null) _buildBadge(theme, Icons.accessibility_new, item.muscleGroup!),
                    ],
                  ),
                ]
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildBadge(ThemeData theme, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(text, style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  const _MetricPill(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontSize: 11)),
        Text(value, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold, fontSize: 11)),
      ],
    );
  }
}
