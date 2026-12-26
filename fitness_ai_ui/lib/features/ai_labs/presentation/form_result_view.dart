import 'package:flutter/material.dart';

import '../../../core/formatting/units.dart';
import '../data/form_check.dart';

/// The analysis, laid out to be read next to the player. Observations with a time
/// jump the player there.
class FormResultView extends StatelessWidget {
  const FormResultView({super.key, required this.result, required this.onSeek});

  final FormCheckResult result;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMoments = result.observations.any((o) => o.at != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Metric(
                  label: 'Form score',
                  value: '${result.score.toStringAsFixed(1)} / 10',
                  fraction: result.score / 10,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Metric(
                  label: 'Range of motion',
                  value: '${result.rangeOfMotion.toStringAsFixed(0)}%',
                  fraction: result.rangeOfMotion / 100,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text('AI estimates from this clip, not measurements.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),
        Text('Feedback', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        if (hasMoments) ...[
          const SizedBox(height: 2),
          Text('Tap a time to see that moment in the video.', style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 8),
        if (result.observations.isEmpty)
          Text('No specific notes for this clip.', style: theme.textTheme.bodyMedium)
        else
          for (final observation in result.observations)
            _Observation(observation, alignWithTimes: hasMoments, onSeek: onSeek),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.fraction});

  final String label;
  final String value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: tabular(theme.textTheme.displaySmall)),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: fraction.clamp(0, 1),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
          ],
        ),
      ),
    );
  }
}

class _Observation extends StatelessWidget {
  const _Observation(this.observation, {required this.alignWithTimes, required this.onSeek});

  final FormObservation observation;

  /// Leaves room for the times other observations have.
  final bool alignWithTimes;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = observation.at;
    return InkWell(
      onTap: at == null ? null : () => onSeek(at),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              constraints: BoxConstraints(minWidth: alignWithTimes ? 60 : 0),
              padding: EdgeInsets.symmetric(horizontal: alignWithTimes ? 8 : 0, vertical: 4),
              decoration: BoxDecoration(
                color: at == null ? null : theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: at == null
                  ? Icon(Icons.notes, size: 18, color: theme.colorScheme.onSurfaceVariant)
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_arrow_rounded, size: 16, color: theme.colorScheme.onPrimaryContainer),
                        const SizedBox(width: 2),
                        Text(
                          formatClipTime(at),
                          style: tabular(
                            theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(observation.text, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
