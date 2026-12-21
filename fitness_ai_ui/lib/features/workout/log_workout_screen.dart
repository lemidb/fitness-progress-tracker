import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/workout.dart';
import '../exercises/presentation/exercise_picker_sheet.dart';
import '../ai_labs/application/training_analysis_provider.dart';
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
                ...entries.asMap().entries.map((e) => _buildEntryCard(context, ref, theme, e.key, e.value)),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: FilledButton.tonalIcon(
                    onPressed: () => showExercisePicker(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Another Exercise'),
                    style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                  ),
                ),
                const SizedBox(height: 32),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Text('Session Check-in', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 16),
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

  Widget _buildEntryCard(BuildContext context, WidgetRef ref, ThemeData theme, int entryIndex, WorkoutEntry entry) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.exercise,
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.save, size: 18),
                  label: const Text('Save'),
                  onPressed: () => _saveEntries(context, ref, [entry], single: true),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppTheme.errorRose),
                  onPressed: () => ref.read(workoutBuilderProvider.notifier).removeEntry(entryIndex),
                )
              ],
            ),
            const SizedBox(height: 16),
            // Sets Table Header
            Row(
              children: [
                const SizedBox(width: 32, child: Text('Set', style: TextStyle(fontWeight: FontWeight.bold))),
                const Expanded(child: Center(child: Text('KG', style: TextStyle(fontWeight: FontWeight.bold)))),
                const Expanded(child: Center(child: Text('Reps', style: TextStyle(fontWeight: FontWeight.bold)))),
                const SizedBox(width: 36), // For delete icon
              ],
            ),
            const Divider(),
            // Sets Rows
            ...entry.sets.asMap().entries.map((setEntry) {
              final setIndex = setEntry.key;
              final workoutSet = setEntry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  children: [
                    SizedBox(width: 32, child: Text('${setIndex + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
                    // Weight
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove, size: 16),
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                              onPressed: () => ref.read(workoutBuilderProvider.notifier).updateSet(entryIndex, setIndex, workoutSet.reps, (workoutSet.weightKg - 2.5).clamp(0, 999)),
                            ),
                            Expanded(
                              child: _NumberInputField(
                                initialValue: workoutSet.weightKg,
                                isDecimal: true,
                                onChanged: (val) => ref.read(workoutBuilderProvider.notifier).updateSet(entryIndex, setIndex, workoutSet.reps, val.clamp(0, 999)),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add, size: 16),
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                              onPressed: () => ref.read(workoutBuilderProvider.notifier).updateSet(entryIndex, setIndex, workoutSet.reps, workoutSet.weightKg + 2.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Reps
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove, size: 16),
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                              onPressed: () => ref.read(workoutBuilderProvider.notifier).updateSet(entryIndex, setIndex, (workoutSet.reps - 1).clamp(0, 999), workoutSet.weightKg),
                            ),
                            Expanded(
                              child: _NumberInputField(
                                initialValue: workoutSet.reps.toDouble(),
                                isDecimal: false,
                                onChanged: (val) => ref.read(workoutBuilderProvider.notifier).updateSet(entryIndex, setIndex, val.toInt().clamp(0, 999), workoutSet.weightKg),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add, size: 16),
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                              onPressed: () => ref.read(workoutBuilderProvider.notifier).updateSet(entryIndex, setIndex, workoutSet.reps + 1, workoutSet.weightKg),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => ref.read(workoutBuilderProvider.notifier).removeSet(entryIndex, setIndex),
                      ),
                    )
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => ref.read(workoutBuilderProvider.notifier).addSet(entryIndex),
              icon: const Icon(Icons.add),
              label: const Text('Add Set'),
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
                  color: Colors.black.withValues(alpha: 0.35),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
                      child: const Icon(Icons.add_task, size: 36, color: Color(0xFF0B0D12)),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Start Your Workout',
                      style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap to search the library and add your first exercise.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.8)),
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
        SnackBar(content: Text('Could not save: $e'), backgroundColor: AppTheme.errorRose),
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
                recorded ? '$value / 10' : 'Not recorded',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: recorded ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Slider(
            value: (value ?? 5).toDouble(),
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

class _NumberInputField extends StatefulWidget {
  final double initialValue;
  final ValueChanged<double> onChanged;
  final bool isDecimal;

  const _NumberInputField({
    required this.initialValue,
    required this.onChanged,
    this.isDecimal = false,
  });

  @override
  State<_NumberInputField> createState() => _NumberInputFieldState();
}

class _NumberInputFieldState extends State<_NumberInputField> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.isDecimal 
        ? widget.initialValue.toString() 
        : widget.initialValue.toInt().toString(),
    );
  }

  @override
  void didUpdateWidget(covariant _NumberInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      final newText = widget.isDecimal 
        ? widget.initialValue.toString() 
        : widget.initialValue.toInt().toString();
      if (_controller.text != newText) {
        _controller.text = newText;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.bold),
      decoration: const InputDecoration(
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 0),
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
      ],
      onSubmitted: (val) {
        final number = double.tryParse(val) ?? 0;
        widget.onChanged(number);
      },
      onTapOutside: (_) {
        final number = double.tryParse(_controller.text) ?? 0;
        widget.onChanged(number);
        FocusManager.instance.primaryFocus?.unfocus();
      },
    );
  }
}

