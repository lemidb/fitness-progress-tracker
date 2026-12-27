import 'dart:io';

import 'package:flutter/material.dart' hide Clip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/error_log.dart';
import '../../../core/errors/error_messages.dart';
import '../../../core/errors/error_snack_bar.dart';
import '../../../core/errors/inline_error.dart';
import '../../../core/models/exercise.dart';
import '../../../theme/app_theme.dart';
import '../../exercises/presentation/exercise_picker_sheet.dart';
import '../data/ai_labs_repository.dart';
import '../data/form_check.dart';
import 'analyzing_card.dart';
import 'clip_player.dart';
import 'form_result_view.dart';
import 'training_analysis_view.dart';

final selectedAiExerciseProvider = StateProvider<Exercise?>((ref) => null);

class AiLabsScreen extends ConsumerStatefulWidget {
  const AiLabsScreen({super.key});

  @override
  ConsumerState<AiLabsScreen> createState() => _AiLabsScreenState();
}

class _AiLabsScreenState extends ConsumerState<AiLabsScreen> with SingleTickerProviderStateMixin {
  late final _tabController = TabController(length: 2, vsync: this);
  final _urlController = TextEditingController();
  final _clipController = ClipController();
  final _uploadProgress = ValueNotifier<double?>(null);
  final _retrying = ValueNotifier(false);
  final _imagePicker = ImagePicker();

  FileClip? _file;
  YouTubeClip? _youTube;
  bool _useUrl = false;
  bool _isLoading = false;
  FormCheckResult? _result;
  String? _error;

  Clip? get _clip => _useUrl ? _youTube : _file;

  @override
  void dispose() {
    _tabController.dispose();
    _urlController.dispose();
    _uploadProgress.dispose();
    _retrying.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    try {
      final video = await _imagePicker.pickVideo(source: ImageSource.gallery);
      if (video == null) return;
      final size = await File(video.path).length();
      if (!mounted) return;
      setState(() {
        _error = size > 100 * 1024 * 1024 ? apiErrorCopy['video_too_large'] : null;
        if (_error == null) _file = FileClip(path: video.path, name: video.name);
      });
    } catch (e, st) {
      logError(e, st, context: 'Choosing a video failed');
      if (mounted) showErrorSnackBar(ScaffoldMessenger.of(context), userMessage(e, action: 'open that video'));
    }
  }

  void _onUrlChanged(String text) {
    final clip = YouTubeClip.tryParse(text);
    // Make room for the player once a link is complete.
    if (clip != null && clip != _youTube) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _youTube = clip;
      _error = null;
    });
  }

  Future<void> _analyze() async {
    final exercise = ref.read(selectedAiExerciseProvider);
    final clip = _clip;
    if (exercise == null || clip == null || _isLoading) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _uploadProgress.value = clip is FileClip ? 0 : null;
    _retrying.value = false;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await ref.read(aiLabsRepositoryProvider).analyzeForm(
        exercise.name,
        clip,
        onUpload: (sent) {
          if (mounted) _uploadProgress.value = sent < 1 ? sent : null;
        },
        onRetrying: () {
          if (mounted) _retrying.value = true;
        },
        isCancelled: () => !mounted,
      );
      if (mounted) setState(() => _result = result);
    } catch (e, st) {
      if (!mounted) return;
      logError(e, st, context: 'Form analysis failed');
      setState(() => _error = userMessage(e, action: 'analyze this video'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Back to the start, keeping the exercise.
  void _checkAnother() {
    _urlController.clear();
    setState(() {
      _result = null;
      _file = null;
      _youTube = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Labs'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Form Check'),
            Tab(text: 'Training Analytics'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        // A sideways drag on the video scrubs it instead of changing tab.
        physics: _clip == null ? null : const NeverScrollableScrollPhysics(),
        children: [
          LayoutBuilder(builder: (context, constraints) => _buildFormCheck(context, constraints.maxHeight)),
          const TrainingAnalysisView(),
        ],
      ),
    );
  }

  /// The clip stays in place at the top, so feedback can be read while it plays.
  Widget _buildFormCheck(BuildContext context, double height) {
    final exercise = ref.watch(selectedAiExerciseProvider);
    final clip = _clip;
    final result = _result;
    return Column(
      children: [
        if (clip != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height * 0.42),
              child: ClipPlayer(clip: clip, controller: _clipController),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            // Each stage starts at its own top.
            key: ValueKey((_isLoading, result != null)),
            padding: const EdgeInsets.all(16),
            child: _isLoading
                ? AnalyzingCard(
                    exerciseName: exercise?.name ?? '',
                    uploadProgress: _uploadProgress,
                    retrying: _retrying,
                  )
                : result != null
                    ? FormResultView(result: result, onSeek: _clipController.playFrom)
                    : _buildSetup(context, exercise, clip),
          ),
        ),
        if (!_isLoading)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: result != null
                  ? OutlinedButton.icon(
                      onPressed: _checkAnother,
                      icon: const Icon(Icons.video_library_outlined),
                      label: const Text('Check another clip'),
                    )
                  : FilledButton.icon(
                      onPressed: exercise == null || clip == null ? null : _analyze,
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        exercise == null
                            ? 'Choose an exercise first'
                            : clip == null
                                ? 'Add a video first'
                                : 'Analyze form',
                      ),
                    ),
            ),
          ),
      ],
    );
  }

  Widget _buildSetup(BuildContext context, Exercise? exercise, Clip? clip) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error case final message?) InlineError(message),
        if (clip == null) ...[
          Text(
            'Get AI feedback on your form from a short clip. It is sent to Google Gemini for analysis.',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
        ],
        Text('Exercise', style: heading),
        const SizedBox(height: 8),
        _PickerTile(
          icon: Icons.fitness_center,
          title: exercise?.name ?? 'Choose an exercise',
          subtitle: exercise?.muscleGroup.toUpperCase(),
          trailing: Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
          onTap: () => showExercisePicker(
            context,
            onSelected: (picked) => ref.read(selectedAiExerciseProvider.notifier).state = picked,
          ),
        ),
        const SizedBox(height: 20),
        Text('Video', style: heading),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Upload', maxLines: 1)),
            ButtonSegment(value: true, label: Text('YouTube', maxLines: 1)),
          ],
          selected: {_useUrl},
          onSelectionChanged: (selection) => setState(() {
            _useUrl = selection.first;
            _error = null;
          }),
        ),
        const SizedBox(height: 12),
        if (_useUrl)
          TextField(
            controller: _urlController,
            onChanged: _onUrlChanged,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'YouTube link',
              hintText: 'https://youtube.com/shorts/…',
              helperText: 'The video must be public.',
              errorText: _urlController.text.trim().isEmpty || clip != null
                  ? null
                  : 'Paste a full link to a YouTube video.',
              prefixIcon: const Icon(Icons.link),
              suffixIcon: clip == null ? null : const Icon(Icons.check_circle, color: AppTheme.successEmerald),
            ),
          )
        else if (_file case final file?)
          _PickerTile(
            icon: Icons.check_circle,
            iconColor: AppTheme.successEmerald,
            title: 'Video ready',
            subtitle: file.name,
            trailing: Text(
              'Change',
              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onPrimaryContainer),
            ),
            onTap: _pickVideo,
          )
        else
          Card(
            child: InkWell(
              onTap: _pickVideo,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                child: Column(
                  children: [
                    Icon(Icons.cloud_upload_outlined, size: 40, color: theme.colorScheme.primary),
                    const SizedBox(height: 12),
                    Text('Tap to choose a video', style: heading),
                    const SizedBox(height: 4),
                    Text(
                      'Up to 100 MB. Show your whole body for the best feedback.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.onTap,
    this.iconColor,
    this.subtitle,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 28, color: iconColor ?? theme.colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (subtitle case final text?)
                      Text(text, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}
