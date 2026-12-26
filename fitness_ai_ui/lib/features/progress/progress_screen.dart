import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/errors/error_messages.dart';
import '../../core/errors/app_exception.dart';
import '../../core/formatting/icon_utils.dart';
import '../../core/formatting/units.dart';
import '../../core/models/progress.dart';
import '../ai_labs/presentation/exercise_insights_card.dart';
import '../exercises/presentation/exercise_picker_sheet.dart';
import '../profile/application/profile_provider.dart';
import 'application/progress_provider.dart';

/// Per-exercise strength trend from `GET /api/v1/workout/progress/{exercise}`.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  void _pickExercise(BuildContext context, WidgetRef ref) {
    showExercisePicker(
      context,
      onSelected: (exercise) => ref.read(selectedProgressExerciseProvider.notifier).state = exercise,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedProgressExerciseProvider);
    final days = ref.watch(progressDaysFilterProvider);
    final progressAsync = ref.watch(exerciseProgressProvider);
    final units = ref.watch(unitsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Progress'),
        actions: [
          IconButton(
            tooltip: 'AI Labs',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => context.push('/ai-labs'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (selected == null) return;
          ref.invalidate(exerciseProgressProvider);
          try {
            await ref.read(exerciseProgressProvider.future);
          } catch (_) {
            // The error state renders from the provider.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _ExerciseSelector(
              name: selected?.name,
              muscleGroup: selected?.muscleGroup,
              onTap: () => _pickExercise(context, ref),
            ),
            const SizedBox(height: 12),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 30, label: Text('30 days')),
                ButtonSegment(value: 90, label: Text('90 days')),
                ButtonSegment(value: 365, label: Text('1 year')),
              ],
              selected: {days},
              showSelectedIcon: false,
              onSelectionChanged: (set) => ref.read(progressDaysFilterProvider.notifier).state = set.first,
            ),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: selected == null
                  ? _Message(
                      key: const ValueKey('pick'),
                      icon: Icons.show_chart,
                      title: 'Pick an exercise',
                      body: 'See your best weight, volume and personal records over time.',
                      actionLabel: 'Choose exercise',
                      onAction: () => _pickExercise(context, ref),
                    )
                  : progressAsync.when(
                      skipLoadingOnRefresh: true,
                      loading: () => const Padding(
                        key: ValueKey('loading'),
                        padding: EdgeInsets.symmetric(vertical: 64),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) {
                        if (e is AppException && e.statusCode == 404) {
                          return _Message(
                            key: const ValueKey('empty'),
                            icon: Icons.event_busy,
                            title: 'No sessions in this range',
                            body: 'Log ${selected.name} or widen the date range to see a trend.',
                            actionLabel: 'Log a workout',
                            onAction: () => context.go('/workout'),
                          );
                        }
                        return _Message(
                          key: const ValueKey('error'),
                          icon: Icons.cloud_off,
                          title: 'Couldn\'t load progress',
                          body: userMessage(e),
                          actionLabel: 'Retry',
                          onAction: () => ref.invalidate(exerciseProgressProvider),
                        );
                      },
                      data: (data) => data == null
                          ? const SizedBox.shrink()
                          : _ProgressBody(key: ValueKey(data.exercise), data: data, units: units),
                    ),
            ),
            if (selected?.id != null) ...[
              const SizedBox(height: 16),
              ExerciseInsightsCard(exerciseId: selected!.id!, initiallyExpanded: true),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExerciseSelector extends StatelessWidget {
  const _ExerciseSelector({required this.name, required this.muscleGroup, required this.onTap});

  final String? name;
  final String? muscleGroup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        minVerticalPadding: 12,
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(
            name == null ? Icons.search : getIconForExercise(name!, muscleGroup: muscleGroup),
            color: theme.colorScheme.primary,
          ),
        ),
        title: Text(
          name ?? 'Select an exercise',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(name == null ? 'Tap to browse the library' : 'Tap to change'),
        trailing: const Icon(Icons.unfold_more),
      ),
    );
  }
}

class _ProgressBody extends StatelessWidget {
  const _ProgressBody({super.key, required this.data, required this.units});

  final ProgressData data;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = data.trend;
    final hasTrend = data.points.length >= 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Overview', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
            _TrendChip(direction: trend.direction),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.9,
          children: [
            _StatTile(label: 'Best weight', value: units.formatWeight(data.maxWeight)),
            _StatTile(label: 'Average weight', value: units.formatWeight(data.avgWeight)),
            _StatTile(label: 'Best session volume', value: units.formatVolume(data.maxVolume)),
            _StatTile(label: 'Sessions', value: '${data.totalWorkouts}'),
          ],
        ),
        const SizedBox(height: 24),
        Text('Best weight per session', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Container(
          height: 220,
          padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: hasTrend
              ? _WeightChart(points: data.points, units: units)
              : Center(
                  child: Text(
                    'Needs 2+ sessions to draw a trend.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
        ),
        if (trend.projectedWeight != null) ...[
          const SizedBox(height: 8),
          Text(
            'If this trend holds: about ${units.formatWeight(trend.projectedWeight!)} six sessions from now.',
            style: tabular(theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
        ],
        if (data.prs.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Personal records', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...data.prs.map((pr) => _PrTile(pr: pr, units: units)),
        ],
      ],
    );
  }
}

class _WeightChart extends StatelessWidget {
  const _WeightChart({required this.points, required this.units});

  final List<ProgressPoint> points;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spots = [
      for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), units.fromKg(points[i].maxWeight)),
    ];
    final labelStyle = tabular(theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant));
    final dates = points.map((p) => DateTime.tryParse(p.date)).toList();

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: theme.colorScheme.outlineVariant, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(Units.trimNumber(value, decimals: 0), style: labelStyle),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: (points.length / 4).ceilToDouble().clamp(1, double.infinity),
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= dates.length || dates[i] == null || value != i.toDouble()) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(DateFormat('MMM d').format(dates[i]!.toLocal()), style: labelStyle),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => theme.colorScheme.inverseSurface,
            getTooltipItems: (touched) => touched
                .map((s) => LineTooltipItem(
                      '${Units.trimNumber(s.y)} ${units.weightLabel}',
                      tabular(theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onInverseSurface)),
                    ))
                .toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            preventCurveOverShooting: true,
            color: theme.colorScheme.primary,
            barWidth: 3,
            dotData: FlDotData(show: points.length <= 12),
            belowBarData: BarAreaData(show: true, color: theme.colorScheme.primary.withValues(alpha: 0.12)),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: tabular(theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold))),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _TrendChip extends StatelessWidget {
  const _TrendChip({required this.direction});

  final String direction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (label, icon, color) = switch (direction) {
      'improving' => ('Improving', Icons.trending_up, scheme.primary),
      'declining' => ('Declining', Icons.trending_down, scheme.error),
      'maintaining' => ('Holding steady', Icons.trending_flat, scheme.onSurfaceVariant),
      _ => ('Needs 3+ sessions', Icons.hourglass_empty, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(100)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(label, style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _PrTile extends StatelessWidget {
  const _PrTile({required this.pr, required this.units});

  final ProgressPR pr;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, value) = switch (pr.type) {
      'weight_pr' => ('Heaviest set', units.formatWeight(pr.value)),
      'volume_pr' => ('Most session volume', units.formatVolume(pr.value)),
      '1rm_pr' => ('Best estimated 1RM', units.formatWeight(pr.value)),
      _ => ('Record', Units.trimNumber(pr.value)),
    };
    final date = DateTime.tryParse(pr.date);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.primaryContainer,
        child: Icon(Icons.emoji_events_outlined, color: theme.colorScheme.primary),
      ),
      title: Text(label),
      subtitle: date == null ? null : Text(DateFormat('MMM d, yyyy').format(date.toLocal())),
      trailing: Text(value, style: tabular(theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold))),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, shape: BoxShape.circle),
            child: Icon(icon, size: 36, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
