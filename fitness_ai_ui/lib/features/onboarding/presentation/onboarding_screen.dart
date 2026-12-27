import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/error_log.dart';
import '../../../core/errors/error_messages.dart';
import '../../../core/auth/auth_state.dart';
import '../../../core/auth/session_refresh.dart';
import '../../../core/formatting/units.dart';
import '../../../theme/app_theme.dart';
import '../../profile/application/profile_provider.dart';
import '../../profile/data/profile_dtos.dart';
import '../../profile/data/profile_repository.dart';
import '../../recommendations/application/recommendations_provider.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isLoading = false;
  String? _validationError;
  String? _saveError;
  String? _loadError;

  UserProfile? _initialProfile;
  UserProfile? _draftProfile;

  // Form Controllers
  final _usernameController = TextEditingController();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _heightFtController = TextEditingController();
  final _heightInController = TextEditingController();
  final _weightController = TextEditingController();
  final _avoidExercisesController = TextEditingController();
  final _injuryNotesController = TextEditingController();

  /// What [_populateControllers] last wrote, and the exact stored values behind it.
  /// If the user leaves those fields untouched, the stored cm/kg are kept as-is so
  /// a display round-trip (e.g. 178 cm -> 5 ft 10 in -> 177.8 cm) never drifts them.
  String _populatedHeightText = '';
  String _populatedWeightText = '';
  double? _populatedHeightCm;
  double? _populatedWeightKg;

  static const _sessionLengths = [30, 45, 60, 90, 120];

  static const _trainingStyles = {
    'full_body': 'Full body',
    'upper_lower': 'Upper / lower',
    'push_pull_legs': 'Push / pull / legs',
    'circuit': 'Circuit / HIIT',
    'other': 'Other / custom',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadProfile();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _usernameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _heightFtController.dispose();
    _heightInController.dispose();
    _weightController.dispose();
    _avoidExercisesController.dispose();
    _injuryNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _validationError = null;
      _loadError = null;
    });
    try {
      final repo = ref.read(profileRepositoryProvider);
      final profile = await repo.getProfile();
      _initialProfile = profile;
      _draftProfile = profile;
      _populateControllers(profile);
    } catch (e, st) {
      logError(e, st, context: 'Loading the profile failed');
      // Never edit against invented defaults: saving only sends changed fields,
      // so a fake baseline would silently drop or overwrite real profile data.
      _initialProfile = null;
      _draftProfile = null;
      _loadError = userMessage(e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _populateControllers(UserProfile profile) {
    final user = ref.read(authStateControllerProvider);
    final userMetaName = metadataUsername(user);

    _usernameController.text = profile.username ?? userMetaName ?? '';
    _ageController.text = profile.age?.toString() ?? '';
    _injuryNotesController.text = profile.injuryNotes ?? '';
    _avoidExercisesController.text = profile.avoidExercises.join(', ');

    final units = Units(UnitSystem.parse(profile.unitSystem));
    final heightCm = profile.heightCm;
    final weightKg = profile.bodyweightKg;
    if (units.isImperial) {
      final ftIn = heightCm == null ? null : Units.cmToFeetInches(heightCm);
      _heightFtController.text = ftIn?.feet.toString() ?? '';
      _heightInController.text = ftIn?.inches.toString() ?? '';
      _heightController.clear();
    } else {
      _heightController.text = heightCm == null ? '' : Units.trimNumber(heightCm);
      _heightFtController.clear();
      _heightInController.clear();
    }
    _weightController.text = weightKg == null ? '' : units.weightInput(weightKg);

    _populatedHeightText = _heightText();
    _populatedWeightText = _weightController.text.trim();
    _populatedHeightCm = heightCm;
    _populatedWeightKg = weightKg;
  }

  String _heightText() =>
      '${_heightController.text.trim()}|${_heightFtController.text.trim()}|${_heightInController.text.trim()}';

  void _syncInputsToDraft() {
    if (_draftProfile == null) return;

    final age = int.tryParse(_ageController.text.trim());
    final units = Units(UnitSystem.parse(_draftProfile!.unitSystem));
    double? heightCm;
    double? bodyweightKg;

    if (_heightText() == _populatedHeightText) {
      heightCm = _populatedHeightCm;
    } else if (units.isImperial) {
      final ft = int.tryParse(_heightFtController.text.trim()) ?? 0;
      final inch = double.tryParse(_heightInController.text.trim()) ?? 0;
      if (ft > 0 || inch > 0) heightCm = Units.feetInchesToCm(ft, inch);
    } else {
      final cm = double.tryParse(_heightController.text.trim());
      if (cm != null && cm > 0) heightCm = cm;
    }

    if (_weightController.text.trim() == _populatedWeightText) {
      bodyweightKg = _populatedWeightKg;
    } else {
      final value = double.tryParse(_weightController.text.trim());
      if (value != null && value > 0) bodyweightKg = units.toKg(value);
    }

    final avoidExList = _avoidExercisesController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final injury = _injuryNotesController.text.trim();

    final rawNameText = _usernameController.text.trim();
    final normalizedName = rawNameText.replaceAll(RegExp(r'\s+'), ' ');

    _draftProfile = _draftProfile!.copyWith(
      username: normalizedName.isNotEmpty ? normalizedName : null,
      age: age,
      heightCm: heightCm,
      bodyweightKg: bodyweightKg,
      avoidExercises: avoidExList,
      injuryNotes: injury.isNotEmpty ? injury : null,
    );
  }

  bool _validateStep(int step) {
    _syncInputsToDraft();
    setState(() => _validationError = null);

    if (step == 0) { // Primary Goal & Identity
      final name = _draftProfile?.username;
      if (name != null && (name.length < 2 || name.length > 50)) {
        setState(() => _validationError = 'Username must be 2 to 50 characters.');
        return false;
      }
    }

    if (step == 1) { // Body Metrics
      if (_ageController.text.trim().isNotEmpty) {
        final age = int.tryParse(_ageController.text.trim());
        if (age == null || age < 18 || age > 120) {
          setState(() => _validationError = 'JemawLift is for ages 18 and over.');
          return false;
        }
      }
      if (_draftProfile!.unitSystem == 'imperial') {
        if (_weightController.text.trim().isNotEmpty) {
          final lbs = double.tryParse(_weightController.text.trim());
          if (lbs == null || lbs < 44 || lbs > 660) {
            setState(() => _validationError = 'Enter a bodyweight between 44 and 660 lb.');
            return false;
          }
        }
      } else {
        if (_weightController.text.trim().isNotEmpty) {
          final kg = double.tryParse(_weightController.text.trim());
          if (kg == null || kg < 20 || kg > 300) {
            setState(() => _validationError = 'Enter a bodyweight between 20 and 300 kg.');
            return false;
          }
        }
      }
    }
    return true;
  }

  void _nextPage() {
    FocusScope.of(context).unfocus();
    if (!_validateStep(_currentPage)) return;

    if (_currentPage < 4) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _saveProfile();
    }
  }

  void _prevPage() {
    FocusScope.of(context).unfocus();
    _syncInputsToDraft();
    setState(() => _validationError = null);
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _switchUnitSystem(String newSystem) {
    if (_draftProfile == null || _draftProfile!.unitSystem == newSystem) return;
    _syncInputsToDraft();

    setState(() {
      _draftProfile = _draftProfile!.copyWith(unitSystem: newSystem);
      _populateControllers(_draftProfile!);
    });
  }

  Map<String, dynamic> _computeChanges() {
    if (_initialProfile == null || _draftProfile == null) return {};
    final init = _initialProfile!;
    final curr = _draftProfile!;
    final Map<String, dynamic> changes = {};

    if (curr.username != init.username) changes['username'] = curr.username;
    if (curr.goal != init.goal) changes['goal'] = curr.goal;
    if (curr.weeklyTrainingDays != init.weeklyTrainingDays) {
      changes['weekly_training_days'] = curr.weeklyTrainingDays;
    }
    if (curr.experienceLevel != init.experienceLevel) {
      changes['experience_level'] = curr.experienceLevel;
    }
    if (curr.unitSystem != init.unitSystem) {
      changes['unit_system'] = curr.unitSystem;
    }
    if (curr.age != init.age) changes['age'] = curr.age;
    if (curr.biologicalSex != init.biologicalSex) {
      changes['biological_sex'] = curr.biologicalSex;
    }
    if (curr.heightCm != init.heightCm) changes['height_cm'] = curr.heightCm;
    if (curr.bodyweightKg != init.bodyweightKg) {
      changes['bodyweight_kg'] = curr.bodyweightKg;
    }
    if (curr.trainingStyle != init.trainingStyle) {
      changes['training_style'] = curr.trainingStyle;
    }
    if (curr.sessionDurationMin != init.sessionDurationMin) {
      changes['session_duration_min'] = curr.sessionDurationMin;
    }
    if (curr.injuryNotes != init.injuryNotes) {
      changes['injury_notes'] = curr.injuryNotes;
    }

    if (!_listEquals(curr.availableEquipment, init.availableEquipment)) {
      changes['available_equipment'] = curr.availableEquipment;
    }
    if (!_listEquals(curr.preferredMuscleGroups, init.preferredMuscleGroups)) {
      changes['preferred_muscle_groups'] = curr.preferredMuscleGroups;
    }
    if (!_listEquals(curr.avoidMuscleGroups, init.avoidMuscleGroups)) {
      changes['avoid_muscle_groups'] = curr.avoidMuscleGroups;
    }
    if (!_listEquals(curr.avoidExercises, init.avoidExercises)) {
      changes['avoid_exercises'] = curr.avoidExercises;
    }

    return changes;
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _saveProfile() async {
    if (_draftProfile == null) return;
    _syncInputsToDraft();

    final changes = _computeChanges();
    if (changes.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile is already up to date.')),
        );
        context.go('/recommendations');
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _validationError = null;
      _saveError = null;
    });

    try {
      final repo = ref.read(profileRepositoryProvider);
      await repo.updateProfileChanges(changes);
      if (changes.containsKey('username')) {
        await refreshAuthUser(ref);
      }

      ref.invalidate(profileProvider);
      ref.invalidate(goalRecommendationsProvider);

      // Wait for the new plan so it shows immediately. The profile is already saved,
      // so a failure here belongs to the next screen, which offers its own retry.
      try {
        await ref.read(goalRecommendationsProvider.future);
      } catch (_) {}

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile saved.'),
            backgroundColor: AppTheme.successEmerald,
          ),
        );
        context.go('/recommendations');
      }
    } catch (e, st) {
      logError(e, st, context: 'Saving the profile failed');
      // Shown once, in the banner. The edits stay on screen for another try.
      if (mounted) setState(() => _saveError = userMessage(e, action: 'save your profile'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading && _draftProfile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_draftProfile == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cloud_off, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text('Couldn\'t load your profile.', style: theme.textTheme.titleMedium),
              if (_loadError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
                  child: Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _loadProfile, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final stepTitles = [
      'Goal',
      'Body',
      'Training',
      'Equipment',
      'Review',
    ];

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text(
          'Step ${_currentPage + 1} of 5 · ${stepTitles[_currentPage]}',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: () => context.go('/'),
            child: Text(
              'Skip',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          )
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_currentPage + 1) / 5,
            minHeight: 4,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
          ),
          if (_validationError ?? _saveError case final message?)
            Container(
              width: double.infinity,
              color: theme.colorScheme.errorContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 20, color: theme.colorScheme.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(color: theme.colorScheme.onErrorContainer, fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_validationError == null)
                    TextButton(onPressed: _isLoading ? null : _saveProfile, child: const Text('Retry')),
                ],
              ),
            ),
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (idx) => setState(() {
                _currentPage = idx;
                _validationError = null;
                _saveError = null;
              }),
              children: [
                _buildGoalPage(theme),
                _buildBodyMetricsPage(theme),
                _buildTrainingProfilePage(theme),
                _buildEquipmentPage(theme),
                _buildReviewPage(theme),
              ],
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  if (_currentPage > 0) ...[
                    OutlinedButton(
                      onPressed: _isLoading ? null : _prevPage,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(100, 54),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                      ),
                      child: const Text('Back', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _isLoading ? null : _nextPage,
                      child: _isLoading
                          ? SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.onPrimary,
                              ),
                            )
                          : Text(
                              _currentPage == 4 ? 'Save Profile' : 'Continue',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }

  // --- Step Pages ---

  Widget _buildGoalPage(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Display Name / Username', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _usernameController,
          decoration: const InputDecoration(
            hintText: 'Enter your name or handle',
            prefixIcon: Icon(Icons.person_outline),
          ),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 32),

        Text('What is your primary goal?', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'We will tailor your AI workout recommendations and progress tracking to this objective.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        _GoalCard(
          title: 'Build Muscle (Hypertrophy)',
          subtitle: 'Maximize muscle size, volume, and hypertrophy',
          icon: Icons.fitness_center,
          isSelected: _draftProfile!.goal == 'hypertrophy',
          onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(goal: 'hypertrophy')),
        ),
        const SizedBox(height: 12),
        _GoalCard(
          title: 'Fat Loss & Cutting',
          subtitle: 'Lean out while preserving muscle mass',
          icon: Icons.local_fire_department,
          isSelected: _draftProfile!.goal == 'fat_loss',
          onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(goal: 'fat_loss')),
        ),
        const SizedBox(height: 12),
        _GoalCard(
          title: 'Body Recomposition',
          subtitle: 'Build muscle and lose fat simultaneously',
          icon: Icons.sync,
          isSelected: _draftProfile!.goal == 'recomp',
          onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(goal: 'recomp')),
        ),
        const SizedBox(height: 12),
        _GoalCard(
          title: 'Increase Pure Strength',
          subtitle: 'Focus on maximum power and 1RM progression',
          icon: Icons.monitor_weight,
          isSelected: _draftProfile!.goal == 'strength',
          onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(goal: 'strength')),
        ),
      ],
    );
  }

  Widget _buildBodyMetricsPage(ThemeData theme) {
    final isImperial = _draftProfile!.unitSystem == 'imperial';

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Body & Baseline Metrics', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Used to compute accurate strength ratios, volume targets, and relative progress.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'metric', label: Text('kg · cm')),
              ButtonSegment(value: 'imperial', label: Text('lb · ft/in')),
            ],
            selected: {_draftProfile!.unitSystem},
            showSelectedIcon: false,
            onSelectionChanged: (set) => _switchUnitSystem(set.first),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Used for every weight and height in the app.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 28),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Age', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'e.g. 28'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sex', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: (_draftProfile!.biologicalSex == 'male' || _draftProfile!.biologicalSex == 'female')
                        ? _draftProfile!.biologicalSex
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                    ),
                    hint: const Text('Select', overflow: TextOverflow.ellipsis),
                    items: const [
                      DropdownMenuItem(value: 'male', child: Text('Male', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'female', child: Text('Female', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) => setState(() => _draftProfile = _draftProfile!.copyWith(biologicalSex: val)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        Text('Height', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (isImperial)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _heightFtController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(suffixText: 'ft', hintText: '5'),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: _heightInController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(suffixText: 'in', hintText: '10'),
                ),
              ),
            ],
          )
        else
          TextField(
            controller: _heightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(suffixText: 'cm', hintText: 'e.g. 178'),
          ),

        const SizedBox(height: 24),

        Text('Bodyweight', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _weightController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            suffixText: isImperial ? 'lb' : 'kg',
            hintText: isImperial ? 'e.g. 175' : 'e.g. 80',
          ),
        ),
      ],
    );
  }

  Widget _buildTrainingProfilePage(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Training Schedule & Split', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Fine-tune your training experience and preferred split.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 28),

        Text('Experience Level', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _NoWrapPillSelect(
                label: 'Beginner',
                isSelected: _draftProfile!.experienceLevel == 'beginner',
                onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(experienceLevel: 'beginner')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NoWrapPillSelect(
                label: 'Intermediate',
                isSelected: _draftProfile!.experienceLevel == 'intermediate',
                onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(experienceLevel: 'intermediate')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NoWrapPillSelect(
                label: 'Advanced',
                isSelected: _draftProfile!.experienceLevel == 'advanced',
                onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(experienceLevel: 'advanced')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 32),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Training days per week',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: _draftProfile!.weeklyTrainingDays == null
                    ? theme.colorScheme.surfaceContainerHighest
                    : theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                _draftProfile!.weeklyTrainingDays == null
                    ? 'Not set'
                    : '${_draftProfile!.weeklyTrainingDays} / week',
                style: tabular(theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: _draftProfile!.weeklyTrainingDays == null
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onPrimary,
                )),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: List.generate(7, (index) {
            final day = index + 1;
            final isSelected = _draftProfile!.weeklyTrainingDays == day;
            return InkWell(
              onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(weeklyTrainingDays: day)),
              customBorder: const CircleBorder(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44,
                height: 44,
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: isSelected ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? theme.colorScheme.primary : theme.colorScheme.outline,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$day',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: isSelected ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 32),

        Text('Session length', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          // A stored length outside the presets (e.g. 75) is offered as its own option
          // instead of crashing the dropdown; unset stays unset until chosen.
          initialValue: _draftProfile!.sessionDurationMin,
          isExpanded: true,
          hint: const Text('Not set'),
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          ),
          items: [
            for (final minutes in {
              ..._sessionLengths,
              if (_draftProfile!.sessionDurationMin != null) _draftProfile!.sessionDurationMin!,
            }.toList()
              ..sort())
              DropdownMenuItem(value: minutes, child: Text(minutes >= 120 ? '$minutes+ min' : '$minutes min')),
          ],
          onChanged: (val) => setState(() => _draftProfile = _draftProfile!.copyWith(sessionDurationMin: val)),
        ),
        const SizedBox(height: 24),

        Text('Training split', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          // An unknown stored style would crash the dropdown; show it as unset instead.
          initialValue: _trainingStyles.containsKey(_draftProfile!.trainingStyle) ? _draftProfile!.trainingStyle : null,
          isExpanded: true,
          hint: const Text('Not set'),
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          ),
          items: [
            for (final style in _trainingStyles.entries)
              DropdownMenuItem(
                value: style.key,
                child: Text(style.value, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (val) => setState(() => _draftProfile = _draftProfile!.copyWith(trainingStyle: val)),
        ),
      ],
    );
  }

  Widget _buildEquipmentPage(ThemeData theme) {
    const equipmentList = ['barbell', 'dumbbells', 'cables', 'machines', 'bodyweight', 'kettlebells', 'bands'];
    const muscleList = ['chest', 'back', 'legs', 'shoulders', 'arms', 'core', 'full_body'];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Equipment & Constraints', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Specify your gym setup and muscle or exercise preferences.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 28),

        Text('Available Equipment', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: equipmentList.map((eq) {
            final isSel = _draftProfile!.availableEquipment.contains(eq);
            return FilterChip(
              label: Text(eq.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              selected: isSel,
              onSelected: (selected) {
                setState(() {
                  final list = List<String>.from(_draftProfile!.availableEquipment);
                  if (selected) {
                    list.add(eq);
                  } else {
                    list.remove(eq);
                  }
                  _draftProfile = _draftProfile!.copyWith(availableEquipment: list);
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),

        Text('Preferred Focus Muscle Groups', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: muscleList.map((mg) {
            final isSel = _draftProfile!.preferredMuscleGroups.contains(mg);
            return FilterChip(
              label: Text(mg.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              selected: isSel,
              onSelected: (selected) {
                setState(() {
                  final list = List<String>.from(_draftProfile!.preferredMuscleGroups);
                  if (selected) {
                    list.add(mg);
                  } else {
                    list.remove(mg);
                  }
                  _draftProfile = _draftProfile!.copyWith(preferredMuscleGroups: list);
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),

        Text('Avoid Muscle Groups (Injuries / Rest)', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.error)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: muscleList.map((mg) {
            final isSel = _draftProfile!.avoidMuscleGroups.contains(mg);
            return FilterChip(
              label: Text(mg.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              selectedColor: theme.colorScheme.errorContainer,
              checkmarkColor: theme.colorScheme.error,
              selected: isSel,
              onSelected: (selected) {
                setState(() {
                  final list = List<String>.from(_draftProfile!.avoidMuscleGroups);
                  if (selected) {
                    list.add(mg);
                  } else {
                    list.remove(mg);
                  }
                  _draftProfile = _draftProfile!.copyWith(avoidMuscleGroups: list);
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),

        Text('Avoid Specific Exercises', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _avoidExercisesController,
          decoration: const InputDecoration(
            hintText: 'Comma-separated (e.g. Behind Neck Press, Overhead Squat)',
            prefixIcon: Icon(Icons.block),
          ),
        ),
        const SizedBox(height: 24),

        Text('Injury & Medical Notes', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _injuryNotesController,
          maxLines: 3,
          maxLength: 2000,
          decoration: const InputDecoration(
            hintText: 'Describe lower back, shoulder, or joint limitations...',
          ),
        ),
      ],
    );
  }

  Widget _buildReviewPage(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Review Profile', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Confirm your configuration before saving to sync your personalized AI recommendations.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 28),

        _SummaryCard(
          title: 'Goal & Objective',
          onEdit: () => _pageController.animateToPage(0, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
          children: [
            _SummaryRow('Display Name', _draftProfile!.username ?? 'Not set'),
            _SummaryRow('Primary Goal', _draftProfile!.goal?.toUpperCase() ?? 'Not set'),
          ],
        ),
        const SizedBox(height: 16),
        _SummaryCard(
          title: 'Body Metrics',
          onEdit: () => _pageController.animateToPage(1, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
          children: [
            _SummaryRow('Unit System', _draftProfile!.unitSystem.toUpperCase()),
            _SummaryRow('Age', _draftProfile!.age != null ? '${_draftProfile!.age} yrs' : 'Not set'),
            _SummaryRow('Sex', _draftProfile!.biologicalSex?.toUpperCase() ?? 'Not set'),
            _SummaryRow(
              'Height',
              _draftProfile!.heightCm != null
                  ? (_draftProfile!.unitSystem == 'imperial'
                      ? const Units(UnitSystem.imperial).formatHeight(_draftProfile!.heightCm!)
                      : const Units.metric().formatHeight(_draftProfile!.heightCm!))
                  : 'Not set',
            ),
            _SummaryRow(
              'Bodyweight',
              _draftProfile!.bodyweightKg != null
                  ? (_draftProfile!.unitSystem == 'imperial'
                      ? const Units(UnitSystem.imperial).formatWeight(_draftProfile!.bodyweightKg!)
                      : const Units.metric().formatWeight(_draftProfile!.bodyweightKg!))
                  : 'Not set',
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SummaryCard(
          title: 'Schedule & Split',
          onEdit: () => _pageController.animateToPage(2, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
          children: [
            _SummaryRow('Level', _draftProfile!.experienceLevel?.toUpperCase() ?? 'Not set'),
            _SummaryRow(
              'Days per week',
              _draftProfile!.weeklyTrainingDays == null ? 'Not set' : '${_draftProfile!.weeklyTrainingDays}',
            ),
            _SummaryRow(
              'Session length',
              _draftProfile!.sessionDurationMin == null ? 'Not set' : '${_draftProfile!.sessionDurationMin} min',
            ),
            _SummaryRow('Training Style', _draftProfile!.trainingStyle?.toUpperCase() ?? 'Not set'),
          ],
        ),
        const SizedBox(height: 16),
        _SummaryCard(
          title: 'Equipment & Constraints',
          onEdit: () => _pageController.animateToPage(3, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
          children: [
            _SummaryRow('Equipment', _draftProfile!.availableEquipment.isEmpty ? 'None' : _draftProfile!.availableEquipment.join(', ')),
            _SummaryRow('Focus Muscles', _draftProfile!.preferredMuscleGroups.isEmpty ? 'None' : _draftProfile!.preferredMuscleGroups.join(', ')),
            _SummaryRow('Avoid Muscles', _draftProfile!.avoidMuscleGroups.isEmpty ? 'None' : _draftProfile!.avoidMuscleGroups.join(', ')),
            _SummaryRow('Avoid Exercises', _draftProfile!.avoidExercises.isEmpty ? 'None' : _draftProfile!.avoidExercises.join(', ')),
            _SummaryRow('Injury Notes', _draftProfile!.injuryNotes?.isNotEmpty == true ? 'Notes Included' : 'None'),
          ],
        ),
      ],
    );
  }
}

// Helper Components

class _GoalCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _GoalCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.12)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? theme.colorScheme.primary : theme.colorScheme.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: isSelected ? theme.colorScheme.onPrimary : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}

class _NoWrapPillSelect extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NoWrapPillSelect({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100),
      child: Container(
        height: 48,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: isSelected ? theme.colorScheme.primary : theme.colorScheme.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.fade,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: isSelected ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final VoidCallback onEdit;
  final List<Widget> children;

  const _SummaryCard({
    required this.title,
    required this.onEdit,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: onEdit,
                  child: const Text('Edit', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const Divider(),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
