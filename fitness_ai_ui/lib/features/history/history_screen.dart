import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/errors/error_log.dart';
import '../../core/errors/error_messages.dart';
import '../../core/errors/error_snack_bar.dart';
import '../../core/formatting/icon_utils.dart';
import '../../core/formatting/units.dart';
import '../profile/application/profile_provider.dart';
import '../workout/application/workout_refresh.dart';
import 'application/history_provider.dart';
import 'data/history_dtos.dart';
import 'data/history_repository.dart';
import 'presentation/export_workout_sheet.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  Timer? _debounce;
  late final TextEditingController _searchController =
      TextEditingController(text: ref.read(historyFilterExerciseProvider) ?? '');

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {}); // Shows or hides the clear button.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final trimmed = value.trim();
      ref.read(historyFilterExerciseProvider.notifier).state = trimmed.isEmpty ? null : trimmed;
    });
  }

  Future<void> _deleteSession(WorkoutSession session) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this session?'),
        content: const Text('Every exercise and set in it will be permanently removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(64, 48),
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(historyRepositoryProvider).deleteSession(session.id);
      if (mounted) refreshWorkoutData(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Session deleted.')));
    } catch (e, st) {
      logError(e, st, context: 'Deleting a session failed');
      showErrorSnackBar(messenger, userMessage(e, action: 'delete this session'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final historyAsync = ref.watch(workoutHistoryProvider);
    final filter = ref.watch(historyFilterExerciseProvider);
    final days = ref.watch(historyFilterDaysProvider);
    final units = ref.watch(unitsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Export workouts',
            onPressed: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: theme.colorScheme.surface,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              builder: (ctx) => const ExportWorkoutSheet(),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(workoutHistoryProvider);
          try {
            await ref.read(workoutHistoryProvider.future);
          } catch (_) {
            // The error state renders from the provider.
          }
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Filter by exercise',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          ),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  (historyAsync.valueOrNull?.records.length ?? 0) >= historyPageSize
                      ? 'Latest $historyPageSize sessions in the last $days days'
                      : 'Last $days days',
                  style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
            historyAsync.when(
              skipLoadingOnRefresh: true,
              loading: () => const SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
              error: (e, st) => SliverFillRemaining(
                hasScrollBody: false,
                child: _StateMessage(
                  icon: Icons.cloud_off,
                  title: 'Couldn\'t load your history',
                  body: userMessage(e),
                  actionLabel: 'Retry',
                  onAction: () => ref.invalidate(workoutHistoryProvider),
                ),
              ),
              data: (response) {
                if (response.records.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: filter != null
                        ? _StateMessage(
                            icon: Icons.search_off,
                            title: 'No matches',
                            body: 'No sessions with "$filter" in the last $days days.',
                            actionLabel: 'Clear filter',
                            onAction: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          )
                        : _StateMessage(
                            icon: Icons.history,
                            title: 'No workouts yet',
                            body: 'Sessions you log will show up here.',
                            actionLabel: 'Log a workout',
                            onAction: () => context.go('/workout'),
                          ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.only(bottom: 24),
                  sliver: SliverList.builder(
                    itemCount: response.records.length,
                    itemBuilder: (context, index) => _SessionCard(
                      session: response.records[index],
                      units: units,
                      onDelete: () => _deleteSession(response.records[index]),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session, required this.units, required this.onDelete});

  final WorkoutSession session;
  final Units units;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final formattedDate = DateFormat('EEE, MMM d • h:mm a').format(session.startedAt.toLocal());
    final exerciseLabel = session.exerciseCount == 1 ? 'exercise' : 'exercises';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    getIconForExercise(session.entries.isNotEmpty ? session.entries.first.exercise : 'Workout'),
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formattedDate, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(
                        '${session.exerciseCount} $exerciseLabel • ${units.formatVolume(session.totalVolume)}',
                        style: tabular(theme.textTheme.bodySmall?.copyWith(color: muted)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete session',
                  icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          ...session.entries.map((entry) => ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(entry.exercise, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${entry.setsCount} sets • ${entry.totalReps} reps • ${units.formatVolume(entry.volume)}',
                  style: tabular(theme.textTheme.labelSmall?.copyWith(color: muted)),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: entry.sets
                    .map((set) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 56,
                                child: Text(
                                  'Set ${set.setNumber}',
                                  style: tabular(theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  )),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  units.formatWeight(set.weightKg),
                                  textAlign: TextAlign.center,
                                  style: tabular(theme.textTheme.bodyMedium),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  '${set.reps} reps',
                                  textAlign: TextAlign.center,
                                  style: tabular(theme.textTheme.bodyMedium),
                                ),
                              ),
                              if (set.rpe != null)
                                Expanded(
                                  child: Text(
                                    'RPE ${Units.trimNumber(set.rpe!)}',
                                    textAlign: TextAlign.end,
                                    style: tabular(theme.textTheme.bodySmall?.copyWith(color: muted)),
                                  ),
                                ),
                            ],
                          ),
                        ))
                    .toList(),
              )),
        ],
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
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
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, shape: BoxShape.circle),
            child: Icon(icon, size: 40, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 20),
          Text(title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 20),
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
