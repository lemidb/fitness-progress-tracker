import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/formatting/units.dart';
import '../../core/models/workout.dart';
import '../exercises/presentation/exercise_picker_sheet.dart';
import '../ai_labs/application/training_analysis_provider.dart';
import '../ai_labs/presentation/exercise_insights_card.dart';
import '../profile/application/profile_provider.dart';
import '../history/application/history_provider.dart';
import '../recommendations/application/recommendations_provider.dart';
import 'application/workout_builder_notifier.dart';
import 'data/workout_repository.dart';
import '../../theme/app_theme.dart';

class LogWorkoutScreen extends ConsumerWidget {
  const LogWorkoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final builderState = ref.watch(workoutBuilderProvider);
    final entries = builderState.entries;
    final metadata = builderState.metadata;
    final units = ref.watch(unitsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Log Workout'),
        actions: [
          if (entries.isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.check),
              label: Text(
                builderState.hasOpenSession ? 'Finish & Save' : 'Save Session',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: () => _saveEntries(context, ref, builderState.entries),
            )
          else if (builderState.hasOpenSession)
            TextButton.icon(
              icon: const Icon(Icons.check),
              label: const Text('Finish', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () {
                ref.read(workoutBuilderProvider.notifier).clearSession();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Session complete.'), backgroundColor: AppTheme.successEmerald),
                );
              },
            ),
        ],
      ),
      body: entries.isEmpty
          ? (builderState.hasOpenSession
              ? Column(
                  children: [
                    _buildOpenSessionBanner(theme, builderState.savedEntryCount),
                    Expanded(child: _buildEmptyState(context, theme)),
                  ],
                )
              : _buildEmptyState(context, theme))
          : ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                if (builderState.hasOpenSession) _buildOpenSessionBanner(theme, builderState.savedEntryCount),
                ...entries.asMap().entries.map((e) => _buildEntryCard(context, ref, theme, units, e.key, e.value)),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: FilledButton.tonalIcon(
                    onPressed: () => showExercisePicker(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Add another exercise'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                ),
                const SizedBox(height: 32),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Text('How do you feel?', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    'Optional. Leave any of these unset if you\'d rather not say.',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                _buildVitalsSlider(context, ref, 'Mood', Icons.sentiment_satisfied, metadata.mood, (val) => ref.read(workoutBuilderProvider.notifier).updateMetadata(mood: val)),
                _buildVitalsSlider(context, ref, 'Energy', Icons.bolt, metadata.energy, (val) => ref.read(workoutBuilderProvider.notifier).updateMetadata(energy: val)),
                _buildVitalsSlider(context, ref, 'Sleep', Icons.bedtime, metadata.sleepQuality, (val) => ref.read(workoutBuilderProvider.notifier).updateMetadata(sleepQuality: val)),
              ],
            ),
      floatingActionButton: entries.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showExercisePicker(context),
              icon: const Icon(Icons.add),
              label: const Text('Exercise'),
            ),
    );
  }

  Widget _buildEntryCard(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
    Units units,
    int entryIndex,
    WorkoutEntry entry,
  ) {
    final notifier = ref.read(workoutBuilderProvider.notifier);
    final headerStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.bold,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.exercise,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Save'),
                  onPressed: () => _saveEntries(context, ref, [entry], single: true),
                ),
                IconButton(
                  tooltip: 'Remove exercise',
                  icon: Icon(Icons.close, color: theme.colorScheme.onSurfaceVariant),
                  onPressed: () => notifier.removeEntry(entryIndex),
                ),
              ],
            ),
            if (entry.exerciseId != null) ...[
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ExerciseInsightsCard(exerciseId: entry.exerciseId!),
              ),
              const SizedBox(height: 12),
            ],
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  SizedBox(width: 32, child: Text('Set', style: headerStyle)),
                  Expanded(child: Center(child: Text(units.weightLabel.toUpperCase(), style: headerStyle))),
                  Expanded(child: Center(child: Text('REPS', style: headerStyle))),
                ],
              ),
            ),
            const SizedBox(height: 4),
            ...entry.sets.asMap().entries.map((setEntry) {
              final setIndex = setEntry.key;
              final workoutSet = setEntry.value;
              final displayWeight = units.fromKg(workoutSet.weightKg);
              return Dismissible(
                key: ValueKey('set-$entryIndex-$setIndex-${entry.sets.length}'),
                direction: entry.sets.length > 1 ? DismissDirection.endToStart : DismissDirection.none,
                onDismissed: (_) => notifier.removeSet(entryIndex, setIndex),
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.delete_outline, color: theme.colorScheme.onErrorContainer),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4, right: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text('${setIndex + 1}', style: tabular(theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold))),
                      ),
                      Expanded(
                        child: _Stepper(
                          value: displayWeight,
                          decimals: 1,
                          semanticLabel: 'Set ${setIndex + 1} weight in ${units.weightLabel}',
                          onDecrement: () => notifier.updateSet(
                            entryIndex, setIndex, workoutSet.reps,
                            (workoutSet.weightKg - units.weightStepKg).clamp(0, 999).toDouble(),
                          ),
                          onIncrement: () => notifier.updateSet(
                            entryIndex, setIndex, workoutSet.reps,
                            (workoutSet.weightKg + units.weightStepKg).clamp(0, 999).toDouble(),
                          ),
                          onChanged: (val) => notifier.updateSet(
                            entryIndex, setIndex, workoutSet.reps,
                            units.toKg(val).clamp(0, 999).toDouble(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Stepper(
                          value: workoutSet.reps.toDouble(),
                          decimals: 0,
                          semanticLabel: 'Set ${setIndex + 1} reps',
                          onDecrement: () => notifier.updateSet(
                            entryIndex, setIndex, (workoutSet.reps - 1).clamp(0, 999), workoutSet.weightKg,
                          ),
                          onIncrement: () => notifier.updateSet(
                            entryIndex, setIndex, (workoutSet.reps + 1).clamp(0, 999), workoutSet.weightKg,
                          ),
                          onChanged: (val) => notifier.updateSet(
                            entryIndex, setIndex, val.round().clamp(0, 999), workoutSet.weightKg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => notifier.addSet(entryIndex),
                  icon: const Icon(Icons.add),
                  label: const Text('Add set'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: entry.sets.length > 1
                      ? Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            'Swipe a set left to remove it',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          InkWell(
            onTap: () => showExercisePicker(context),
            borderRadius: BorderRadius.circular(24),
            child: AppGymImage(
              assetPath: AppAssets.workoutHeader,
              height: 250,
              borderRadius: BorderRadius.circular(24),
              fallbackIcon: Icons.add_task,
              fallbackGradientColors: [
                theme.colorScheme.surfaceContainerHighest,
                theme.colorScheme.surface,
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: theme.colorScheme.primary, width: 2),
                  color: theme.colorScheme.scrim.withValues(alpha: 0.4),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
                      child: Icon(Icons.add_task, size: 36, color: theme.colorScheme.onPrimary),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Start your workout',
                      style: theme.textTheme.headlineSmall?.copyWith(color: AppTheme.darkText, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap to pick your first exercise from the library.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.darkText.withValues(alpha: 0.85)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Saves [entries]. With [single], the entry is added to the open session (created
  /// on first save) and the builder stays open; otherwise the whole session is finished.
  Future<void> _saveEntries(
    BuildContext context,
    WidgetRef ref,
    List<WorkoutEntry> entries, {
    bool single = false,
  }) async {
    final notifier = ref.read(workoutBuilderProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final response = await ref.read(workoutRepositoryProvider).logWorkout(notifier.payloadFor(entries));
      if (single) {
        notifier.markEntrySaved(entries.single, response.sessionId);
      } else {
        notifier.clearSession();
      }
      refreshAfterWorkoutSaved(ref);

      final prs = response.insights.where((insight) => insight.isPr).map((insight) => insight.exercise).toList();
      final base = single ? 'Exercise added to this session.' : 'Session saved.';
      messenger.showSnackBar(
        SnackBar(
          content: Text(prs.isEmpty ? base : '$base New PR: ${prs.join(', ')}'),
          backgroundColor: AppTheme.successEmerald,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Couldn\'t save. $e'), backgroundColor: AppTheme.errorRose),
      );
    }
  }

  Widget _buildOpenSessionBanner(ThemeData theme, int savedCount) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Session in progress: $savedCount ${savedCount == 1 ? 'exercise' : 'exercises'} saved. '
              'New exercises are added to this session.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVitalsSlider(BuildContext context, WidgetRef ref, String title, IconData icon, int? value, Function(int) onChanged) {
    final theme = Theme.of(context);
    final recorded = value != null;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(title, style: theme.textTheme.titleSmall),
              const Spacer(),
              Text(
                recorded ? '$value / 10' : 'Not set',
                style: tabular(theme.textTheme.labelLarge).copyWith(
                  fontWeight: FontWeight.bold,
                  color: recorded ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Slider(
            value: (value ?? 5).toDouble(),
            label: '${value ?? 5}',
            min: 1,
            max: 10,
            divisions: 9,
            activeColor: recorded ? theme.colorScheme.primary : theme.colorScheme.outline,
            onChanged: (val) => onChanged(val.toInt()),
          ),
        ],
      ),
    );
  }
}

/// Refreshes every screen that shows workout-derived data after a save.
void refreshAfterWorkoutSaved(WidgetRef ref) {
  ref.invalidate(trainingAnalysisProvider);
  ref.invalidate(workoutHistoryProvider);
  ref.invalidate(goalRecommendationsProvider);
}

/// A number with -/+ buttons (48dp tall) and an editable value in the middle.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.decimals,
    required this.semanticLabel,
    required this.onDecrement,
    required this.onIncrement,
    required this.onChanged,
  });

  final double value;
  final int decimals;
  final String semanticLabel;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const buttonConstraints = BoxConstraints(minWidth: 36, minHeight: 48);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Decrease',
            icon: const Icon(Icons.remove, size: 18),
            padding: EdgeInsets.zero,
            constraints: buttonConstraints,
            onPressed: onDecrement,
          ),
          Expanded(
            child: Semantics(
              label: semanticLabel,
              child: _NumberInputField(value: value, decimals: decimals, onChanged: onChanged),
            ),
          ),
          IconButton(
            tooltip: 'Increase',
            icon: const Icon(Icons.add, size: 18),
            padding: EdgeInsets.zero,
            constraints: buttonConstraints,
            onPressed: onIncrement,
          ),
        ],
      ),
    );
  }
}

class _NumberInputField extends StatefulWidget {
  const _NumberInputField({required this.value, required this.decimals, required this.onChanged});

  final double value;
  final int decimals;
  final ValueChanged<double> onChanged;

  @override
  State<_NumberInputField> createState() => _NumberInputFieldState();
}

class _NumberInputFieldState extends State<_NumberInputField> {
  late final TextEditingController _controller = TextEditingController(text: _format(widget.value));

  String _format(double value) => Units.trimNumber(value, decimals: widget.decimals);

  @override
  void didUpdateWidget(covariant _NumberInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final text = _format(widget.value);
    if (oldWidget.value != widget.value && _controller.text != text) {
      _controller.text = text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final number = double.tryParse(_controller.text);
    if (number == null) {
      _controller.text = _format(widget.value);
      return;
    }
    widget.onChanged(number);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextField(
      controller: _controller,
      keyboardType: TextInputType.numberWithOptions(decimal: widget.decimals > 0),
      textAlign: TextAlign.center,
      style: tabular(theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
      decoration: const InputDecoration(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(vertical: 12),
      ),
      inputFormatters: [
        widget.decimals > 0
            ? FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
            : FilteringTextInputFormatter.digitsOnly,
      ],
      onSubmitted: (_) => _commit(),
      onTapOutside: (_) {
        _commit();
        FocusManager.instance.primaryFocus?.unfocus();
      },
    );
  }
}
