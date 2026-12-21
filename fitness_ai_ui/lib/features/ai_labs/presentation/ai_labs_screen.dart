import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/formatting/icon_utils.dart';
import '../../../core/models/exercise.dart';
import '../../../theme/app_theme.dart';
import '../../exercises/presentation/exercise_picker_sheet.dart';
import '../data/ai_labs_repository.dart';
import 'training_analysis_view.dart';

final selectedAiExerciseProvider = StateProvider<Exercise?>((ref) => null);

final aiInsightsProvider = FutureProvider.autoDispose.family<dynamic, String>((ref, exerciseId) async {
  final repo = ref.watch(aiLabsRepositoryProvider);
  return repo.getInsights(exerciseId);
});

class AiLabsScreen extends ConsumerStatefulWidget {
  const AiLabsScreen({super.key});

  @override
  ConsumerState<AiLabsScreen> createState() => _AiLabsScreenState();
}

class _AiLabsScreenState extends ConsumerState<AiLabsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _videoUrlController = TextEditingController();
  final _imagePicker = ImagePicker();

  XFile? _selectedVideo;
  bool _isLoading = false;
  Map<String, dynamic>? _analysisResult;
  String? _errorFeedback;
  bool _useUrl = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _videoUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    try {
      final XFile? video = await _imagePicker.pickVideo(source: ImageSource.gallery);
      if (video != null) {
        final File file = File(video.path);
        final int sizeInBytes = await file.length();
        if (sizeInBytes > 100 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Video exceeds 100 MB limit. Please select a smaller video file.'),
                backgroundColor: AppTheme.errorRose,
              ),
            );
          }
          return;
        }
        setState(() {
          _selectedVideo = video;
          _useUrl = false;
          _analysisResult = null;
          _errorFeedback = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to select video: $e'),
            backgroundColor: AppTheme.errorRose,
          ),
        );
      }
    }
  }

  Future<void> _analyzeForm() async {
    final ex = ref.read(selectedAiExerciseProvider);
    if (ex == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an exercise to analyze.'),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    if (_useUrl && _videoUrlController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid YouTube video URL.'),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    if (!_useUrl && _selectedVideo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please upload or record a video file first.'),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _errorFeedback = null;
      _analysisResult = null;
    });

    try {
      final repo = ref.read(aiLabsRepositoryProvider);
      final result = await repo.analyzeForm(
        ex.name,
        videoUrl: _useUrl ? _videoUrlController.text.trim() : null,
        filePath: !_useUrl ? _selectedVideo!.path : null,
      );

      setState(() {
        if (result is Map<String, dynamic>) {
          _analysisResult = result;
        } else if (result is String) {
          _errorFeedback = result;
        } else {
          _errorFeedback = 'Analysis complete. Unable to parse structured feedback.';
        }
      });
    } catch (e) {
      final errorStr = e.toString();
      setState(() {
        if (errorStr.contains('413')) {
          _errorFeedback = 'Selected video exceeds the 100 MB upload limit. Please compress or crop video.';
        } else if (errorStr.contains('415')) {
          _errorFeedback = 'Unsupported video format. Please upload MP4, MOV, or AVI video format.';
        } else if (errorStr.contains('422')) {
          _errorFeedback = 'Invalid or private video URL. For unlisted videos, please use local file upload.';
        } else if (errorStr.contains('503')) {
          _errorFeedback = 'Computer Vision Form Analysis API key is not configured on the backend server.';
        } else {
          _errorFeedback = 'Form analysis failed. Please try again or check network connectivity.';
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedEx = ref.watch(selectedAiExerciseProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Intelligence Labs'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Form Kinematics'),
            Tab(text: 'Training Analytics'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFormAnalysisTab(theme, selectedEx),
          const TrainingAnalysisView(),
        ],
      ),
    );
  }

  Widget _buildFormAnalysisTab(ThemeData theme, Exercise? selectedEx) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner Slot
          AppGymImage(
            assetPath: AppAssets.aiLabsHeader,
            height: 150,
            borderRadius: BorderRadius.circular(20),
            fallbackIcon: Icons.psychology,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: Colors.black.withValues(alpha: 0.40),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.psychology, size: 28, color: AppTheme.primaryGold),
                      const SizedBox(width: 8),
                      Text(
                        'Computer Vision Kinematics',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Upload a movement clip or URL for instant AI biomechanical feedback.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Step 1: Select Exercise
          Text('1. Target Exercise', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: InkWell(
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: theme.colorScheme.surface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  builder: (ctx) => _AiExercisePicker(),
                );
              },
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        selectedEx != null ? getIconForExercise(selectedEx.name) : Icons.fitness_center,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selectedEx?.name ?? 'Choose Exercise to Analyze',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: selectedEx != null ? FontWeight.bold : FontWeight.normal,
                              color: selectedEx != null ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (selectedEx != null)
                            Text(
                              selectedEx.muscleGroup.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Step 2: Select Video Source
          Text('2. Video Input Source', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('Local Video File'),
                icon: Icon(Icons.file_upload),
              ),
              ButtonSegment(
                value: true,
                label: Text('YouTube URL'),
                icon: Icon(Icons.link),
              ),
            ],
            selected: {_useUrl},
            onSelectionChanged: (set) => setState(() => _useUrl = set.first),
          ),
          const SizedBox(height: 16),

          if (_useUrl) ...[
            TextField(
              controller: _videoUrlController,
              decoration: const InputDecoration(
                labelText: 'Public YouTube Video URL',
                hintText: 'https://youtube.com/shorts/...',
                prefixIcon: Icon(Icons.ondemand_video),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8.0, left: 4.0),
              child: Text(
                'Note: YouTube video must be public or unlisted with embedding allowed.',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ] else ...[
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: InkWell(
                onTap: _pickVideo,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                  child: Column(
                    children: [
                      Icon(
                        _selectedVideo != null ? Icons.check_circle : Icons.cloud_upload_outlined,
                        size: 44,
                        color: _selectedVideo != null ? AppTheme.successEmerald : theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _selectedVideo != null ? 'Video File Ready' : 'Tap to Upload Workout Video',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (_selectedVideo != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _selectedVideo!.name,
                          style: theme.textTheme.bodySmall,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _isLoading ? null : _analyzeForm,
            icon: _isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: theme.colorScheme.onPrimary,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.analytics),
            label: Text(_isLoading ? 'Analyzing Kinematics...' : 'Analyze Form'),
          ),
          const SizedBox(height: 24),

          // Error Card
          if (_errorFeedback != null) ...[
            Card(
              elevation: 0,
              color: theme.colorScheme.errorContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.5)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: theme.colorScheme.error),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _errorFeedback!,
                        style: TextStyle(color: theme.colorScheme.onErrorContainer, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Clean Post-Analysis Results
          if (_analysisResult != null) ...[
            Text('Analysis Results', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            _buildCleanAnalysisCard(theme, _analysisResult!),
            const SizedBox(height: 32),
          ]
        ],
      ),
    );
  }

  Widget _buildCleanAnalysisCard(ThemeData theme, Map<String, dynamic> data) {
    num? scoreNum;
    if (data['form_score'] is num) {
      scoreNum = data['form_score'] as num;
    } else if (data['score'] is num) {
      scoreNum = data['score'] as num;
    }

    final scoreStr = scoreNum != null ? scoreNum.toStringAsFixed(1) : null;

    final romRaw = data['range_of_motion'] ?? data['rom'];
    final feedbackRaw = data['feedback'] ?? data['coaching_feedback'] ?? data['coaching_tips'] ?? data['tips'];

    List<String> feedbackBullets = [];
    if (feedbackRaw is List) {
      feedbackBullets = feedbackRaw.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
    } else if (feedbackRaw is String && feedbackRaw.trim().isNotEmpty) {
      feedbackBullets = feedbackRaw
          .split(RegExp(r'[\n\r]+|\. '))
          .map((s) => s.trim().replaceAll(RegExp(r'^\d+[\.\)]\s*|^[•\-\*]\s*'), ''))
          .where((s) => s.length > 3)
          .toList();
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (scoreStr != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Kinematic Form Score', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      Text('Evaluated across joint angles & execution', style: theme.textTheme.bodySmall),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGold,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$scoreStr / 10',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0B0D12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: (scoreNum ?? 0) / 10,
                  minHeight: 8,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primaryGold),
                ),
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 16),
            ],

            if (romRaw != null) ...[
              Row(
                children: [
                  Icon(Icons.accessibility_new, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text('Range of Motion (ROM)', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  romRaw.toString(),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 16),
            ],

            Row(
              children: [
                Icon(Icons.tips_and_updates, size: 20, color: AppTheme.secondaryAmber),
                const SizedBox(width: 8),
                Text('Coaching Feedback & Corrections', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            if (feedbackBullets.isNotEmpty)
              ...feedbackBullets.map(
                (tip) => Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_outline, size: 18, color: theme.colorScheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tip,
                          style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Text(
                'Good lift kinematics observed. Maintain core bracing and control posture.',
                style: theme.textTheme.bodyMedium,
              ),
          ],
        ),
      ),
    );
  }
}

class _AiExercisePicker extends ConsumerStatefulWidget {
  @override
  ConsumerState<_AiExercisePicker> createState() => _AiExercisePickerState();
}

class _AiExercisePickerState extends ConsumerState<_AiExercisePicker> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exercisesAsync = ref.watch(exerciseListProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Select Exercise for Kinematics', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: TextField(
            onChanged: (val) {
              if (_debounce?.isActive ?? false) _debounce!.cancel();
              _debounce = Timer(const Duration(milliseconds: 500), () {
                ref.read(exerciseSearchProvider.notifier).state = val;
              });
            },
            decoration: InputDecoration(
              hintText: 'Search exercise library...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        const Divider(),
        Expanded(
          child: exercisesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Unable to load exercises'),
                  TextButton(
                    onPressed: () => ref.invalidate(exerciseListProvider),
                    child: const Text('Retry'),
                  )
                ],
              ),
            ),
            data: (exercises) => ListView.builder(
              itemCount: exercises.length,
              itemBuilder: (ctx, i) {
                final ex = exercises[i];
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(getIconForExercise(ex.name), color: theme.colorScheme.primary, size: 20),
                  ),
                  title: Text(ex.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(ex.muscleGroup.toUpperCase(), style: theme.textTheme.labelSmall),
                  onTap: () {
                    ref.read(selectedAiExerciseProvider.notifier).state = ex;
                    Navigator.pop(ctx);
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
