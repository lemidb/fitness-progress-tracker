import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/formatting/units.dart';
import '../../profile/application/profile_provider.dart';
import '../application/exercise_insights_provider.dart';
import '../data/exercise_insights_dtos.dart';

/// Compact coaching notes for one exercise: strength estimate, next-session
/// target, readiness and warm-up. Shows only what the server actually returned
/// for the exercise's `history_status`; nothing is filled in on the client.
class ExerciseInsightsCard extends ConsumerStatefulWidget {
  const ExerciseInsightsCard({
    super.key,
    required this.exerciseId,
    this.initiallyExpanded = false,
    this.margin = EdgeInsets.zero,
  });

  final String exerciseId;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry margin;

  @override
  ConsumerState<ExerciseInsightsCard> createState() => _ExerciseInsightsCardState();
}

class _ExerciseInsightsCardState extends ConsumerState<ExerciseInsightsCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(exerciseInsightsProvider(widget.exerciseId));
    final units = ref.watch(unitsProvider);

    // An exercise the server doesn't know (404) has nothing to coach on.
    if (async.error is AppException && (async.error as AppException).statusCode == 404) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: widget.margin,
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: async.when(
          skipLoadingOnRefresh: false,
          loading: () => _Header(
            title: 'Coaching notes',
            summary: 'Loading…',
            trailing: const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (e, _) => _Header(
            title: 'Coaching notes',
            summary: 'Couldn\'t load coaching notes.',
            trailing: TextButton(
              onPressed: () => ref.invalidate(exerciseInsightsProvider(widget.exerciseId)),
              child: const Text('Retry'),
            ),
          ),
          data: (insights) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                child: _Header(
                  title: 'Coaching notes',
                  summary: _summary(insights, units),
                  trailing: AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more, color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              if (_expanded) _Details(insights: insights, units: units),
            ],
          ),
        ),
      ),
    );
  }

  /// One line that is always true for the status: never a number the server didn't send.
  String _summary(ExerciseInsights insights, Units units) {
    final next = insights.nextSession;
    switch (insights.historyStatus) {
      case InsightHistoryStatus.noHistory:
        return 'No history yet. Log a session to set a baseline.';
      case InsightHistoryStatus.noLoadHistory:
        return 'No loaded sets yet. Add weight to get a target.';
      case InsightHistoryStatus.limitedHistory:
      case InsightHistoryStatus.ok:
        if (next != null) {
          return 'Next: ${next.targetSets} x ${next.targetReps} @ ${units.formatWeight(next.targetWeightKg)}';
        }
        final e1rm = insights.estimated1rmKg;
        return e1rm != null ? 'Est. 1RM ${units.formatWeight(e1rm)}' : 'Log a loaded set to get a target.';
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.summary, required this.trailing});

  final String title;
  final String summary;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            Icon(Icons.insights, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    summary,
                    style: tabular(theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(width: 48, height: 48, child: Center(child: trailing)),
          ],
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.insights, required this.units});

  final ExerciseInsights insights;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = insights.nextSession;
    final e1rm = insights.estimated1rmKg;
    final recovery = insights.recovery;
    final warmUp = insights.warmUp;
    final hasLoad = insights.historyStatus == InsightHistoryStatus.ok ||
        insights.historyStatus == InsightHistoryStatus.limitedHistory;

    final metrics = <Widget>[
      if (e1rm != null) _Metric(label: 'Est. 1RM', value: units.formatWeight(e1rm)),
      if (next?.projected1rmKg != null) _Metric(label: 'Projected 1RM', value: units.formatWeight(next!.projected1rmKg!)),
      _Metric(label: 'Logged', value: '${insights.historicalWorkouts}'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          const SizedBox(height: 12),
          Wrap(spacing: 24, runSpacing: 8, children: metrics),
          if (hasLoad && next?.projected1rmKg == null) ...[
            const SizedBox(height: 8),
            Text(
              'Projection needs 3+ loaded sessions.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
          if (recovery.isKnown || recovery.recommendation.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Readiness', style: theme.textTheme.labelLarge),
                const SizedBox(width: 8),
                if (recovery.isKnown) _ReadinessChip(readiness: recovery.readiness),
              ],
            ),
            if (recovery.recommendation.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(recovery.recommendation, style: theme.textTheme.bodySmall?.copyWith(height: 1.4)),
            ],
          ],
          if (warmUp.drills.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              warmUp.durationMin > 0 ? 'Warm-up · ${warmUp.durationMin} min' : 'Warm-up',
              style: tabular(theme.textTheme.labelLarge),
            ),
            const SizedBox(height: 4),
            ...warmUp.drills.map(
              (drill) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(drill.name, style: theme.textTheme.bodySmall)),
                    Text(
                      drill.dose,
                      style: tabular(theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (insights.rationale.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('How this is worked out'),
                    content: Text(insights.rationale),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it'))],
                  ),
                ),
                icon: const Icon(Icons.info_outline, size: 18),
                label: const Text('How this is worked out'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        Text(value, style: tabular(theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
      ],
    );
  }
}

class _ReadinessChip extends StatelessWidget {
  const _ReadinessChip({required this.readiness});

  final String readiness;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (readiness) {
      'ready' => ('Ready', scheme.primary),
      'recovery' => ('Take it easy', scheme.error),
      _ => ('Moderate', scheme.tertiary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.bold)),
    );
  }
}
