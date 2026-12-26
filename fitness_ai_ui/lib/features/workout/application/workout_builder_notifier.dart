import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/exercise.dart';
import '../../../core/models/workout.dart';

class WorkoutBuilderState {
  final List<WorkoutEntry> entries;
  final SessionMetadata metadata;

  /// When the user started this workout (first exercise added). Null when idle.
  final DateTime? startedAt;

  /// Server id of the session once any exercise has been saved; later saves append to it.
  final String? openSessionId;

  /// Exercises already saved into [openSessionId].
  final int savedEntryCount;

  /// A save is in flight; entries must not change until it finishes.
  final bool isSaving;

  const WorkoutBuilderState({
    required this.entries,
    required this.metadata,
    this.startedAt,
    this.openSessionId,
    this.savedEntryCount = 0,
    this.isSaving = false,
  });

  bool get hasOpenSession => openSessionId != null;

  WorkoutBuilderState copyWith({
    List<WorkoutEntry>? entries,
    SessionMetadata? metadata,
    DateTime? startedAt,
    String? openSessionId,
    int? savedEntryCount,
    bool? isSaving,
  }) {
    return WorkoutBuilderState(
      entries: entries ?? this.entries,
      metadata: metadata ?? this.metadata,
      startedAt: startedAt ?? this.startedAt,
      openSessionId: openSessionId ?? this.openSessionId,
      savedEntryCount: savedEntryCount ?? this.savedEntryCount,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

final workoutBuilderProvider = NotifierProvider<WorkoutBuilderNotifier, WorkoutBuilderState>(
  WorkoutBuilderNotifier.new,
);

class WorkoutBuilderNotifier extends Notifier<WorkoutBuilderState> {
  @override
  WorkoutBuilderState build() {
    return const WorkoutBuilderState(entries: [], metadata: SessionMetadata());
  }

  void addExercise(Exercise exercise) {
    final newEntry = WorkoutEntry(
      exercise: exercise.name,
      exerciseId: exercise.id,
      exerciseType: exercise.exerciseType,
      muscleGroup: exercise.muscleGroup,
      sets: List.generate(
        exercise.defaultSets,
        (index) => WorkoutSet(reps: exercise.defaultReps, weightKg: exercise.defaultWeightKg),
      ),
    );
    state = state.copyWith(
      entries: [...state.entries, newEntry],
      startedAt: state.startedAt ?? DateTime.now(),
    );
  }

  /// Builds the request for [entries], appending to the open session if one exists.
  WorkoutPayload payloadFor(List<WorkoutEntry> entries) {
    return WorkoutPayload(
      startedAt: state.startedAt ?? DateTime.now(),
      entries: entries,
      sessionMetadata: state.metadata,
      sessionId: state.openSessionId,
    );
  }

  /// Claims the save slot. Returns false while another save is running, so a
  /// double tap cannot log the same sets twice.
  bool beginSave() {
    if (state.isSaving) return false;
    state = state.copyWith(isSaving: true);
    return true;
  }

  void endSave() => state = state.copyWith(isSaving: false);

  /// Records that [entry] was saved into [sessionId].
  void markEntrySaved(WorkoutEntry entry, String sessionId) {
    final newEntries = state.entries.where((item) => !identical(item, entry)).toList();
    state = state.copyWith(
      entries: newEntries,
      openSessionId: sessionId,
      savedEntryCount: state.savedEntryCount + 1,
    );
  }

  void removeEntry(int entryIndex) {
    final newEntries = [...state.entries]..removeAt(entryIndex);
    if (newEntries.isEmpty && !state.hasOpenSession) {
      // Nothing left to log: a later workout must not inherit this start time.
      clearSession();
      return;
    }
    state = state.copyWith(entries: newEntries);
  }

  void addSet(int entryIndex) {
    final entry = state.entries[entryIndex];
    // Copy the last set's weight/reps if available, else default
    final lastSet = entry.sets.isNotEmpty ? entry.sets.last : WorkoutSet(reps: 10, weightKg: 0);
    final newSets = [...entry.sets, WorkoutSet(reps: lastSet.reps, weightKg: lastSet.weightKg)];
    
    final newEntries = [...state.entries];
    newEntries[entryIndex] = entry.copyWith(sets: newSets);
    state = state.copyWith(entries: newEntries);
  }

  void removeSet(int entryIndex, int setIndex) {
    final entry = state.entries[entryIndex];
    if (entry.sets.length <= 1) return; // Prevent removing last set entirely
    final newSets = [...entry.sets]..removeAt(setIndex);
    
    final newEntries = [...state.entries];
    newEntries[entryIndex] = entry.copyWith(sets: newSets);
    state = state.copyWith(entries: newEntries);
  }

  void updateSet(int entryIndex, int setIndex, int newReps, double newWeight) {
    final entry = state.entries[entryIndex];
    final newSets = [...entry.sets];
    newSets[setIndex] = WorkoutSet(reps: newReps, weightKg: newWeight, rpe: newSets[setIndex].rpe);
    
    final newEntries = [...state.entries];
    newEntries[entryIndex] = entry.copyWith(sets: newSets);
    state = state.copyWith(entries: newEntries);
  }

  void updateMetadata({int? mood, int? energy, int? sleepQuality, String? notes}) {
    state = state.copyWith(
      metadata: state.metadata.copyWith(
        mood: mood,
        energy: energy,
        sleepQuality: sleepQuality,
        notes: notes,
      ),
    );
  }

  void clearSession() {
    state = const WorkoutBuilderState(entries: [], metadata: SessionMetadata());
  }
}
