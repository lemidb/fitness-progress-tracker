import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_state.dart';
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
    } catch (e) {
      // Never edit against invented defaults: saving only sends changed fields,
      // so a fake baseline would silently drop or overwrite real profile data.
      _initialProfile = null;
      _draftProfile = null;
      _loadError = e.toString().replaceAll('Exception: ', '');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _populateControllers(UserProfile profile) {
    final user = ref.read(authStateControllerProvider);
    final userMetaName = user?.userMetadata?['username'] as String?;

    _usernameController.text = profile.username ?? userMetaName ?? '';
    _ageController.text = profile.age?.toString() ?? '';
    _injuryNotesController.text = profile.injuryNotes ?? '';
    _avoidExercisesController.text = profile.avoidExercises.join(', ');

    if (profile.unitSystem == 'imperial') {
      if (profile.heightCm != null) {
        final totalInches = profile.heightCm! / 2.54;
        _heightFtController.text = (totalInches / 12).floor().toString();
        _heightInController.text = (totalInches % 12).round().toString();
      } else {
        _heightFtController.clear();
        _heightInController.clear();
      }
      if (profile.bodyweightKg != null) {
        final lbs = profile.bodyweightKg! / 0.45359237;
        _weightController.text = lbs.toStringAsFixed(1);
      } else {
        _weightController.clear();
      }
      _heightController.clear();
    } else {
      _heightController.text = profile.heightCm?.toStringAsFixed(1) ?? '';
      _weightController.text = profile.bodyweightKg?.toStringAsFixed(1) ?? '';
      _heightFtController.clear();
      _heightInController.clear();
    }
  }

  void _syncInputsToDraft() {
    if (_draftProfile == null) return;

    final nameText = _usernameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    double? heightCm;
    double? bodyweightKg;

    if (_draftProfile!.unitSystem == 'imperial') {
      final ft = double.tryParse(_heightFtController.text.trim()) ?? 0;
      final inch = double.tryParse(_heightInController.text.trim()) ?? 0;
      if (ft > 0 || inch > 0) {
        heightCm = (ft * 12 + inch) * 2.54;
      }
      final lbs = double.tryParse(_weightController.text.trim());
      if (lbs != null && lbs > 0) {
        bodyweightKg = lbs * 0.45359237;
      }
    } else {
      final cm = double.tryParse(_heightController.text.trim());
      if (cm != null && cm > 0) {
        heightCm = cm;
      }
      final kg = double.tryParse(_weightController.text.trim());
      if (kg != null && kg > 0) {
        bodyweightKg = kg;
      }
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
        setState(() => _validationError = 'Display Name / Username must be between 2 and 50 characters.');
        return false;
      }
    }

    if (step == 1) { // Body Metrics
      if (_ageController.text.trim().isNotEmpty) {
        final age = int.tryParse(_ageController.text.trim());
        if (age == null || age < 13 || age > 120) {
          setState(() => _validationError = 'Please enter a valid age (13 - 120).');
          return false;
        }
      }
      if (_draftProfile!.unitSystem == 'imperial') {
        if (_weightController.text.trim().isNotEmpty) {
          final lbs = double.tryParse(_weightController.text.trim());
          if (lbs == null || lbs < 44 || lbs > 660) {
            setState(() => _validationError = 'Please enter a valid weight in lbs (44 - 660).');
            return false;
          }
        }
      } else {
        if (_weightController.text.trim().isNotEmpty) {
          final kg = double.tryParse(_weightController.text.trim());
          if (kg == null || kg < 20 || kg > 300) {
            setState(() => _validationError = 'Please enter a valid weight in kg (20 - 300).');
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
    });

    try {
      final repo = ref.read(profileRepositoryProvider);
      await repo.updateProfileChanges(changes);

      ref.invalidate(profileProvider);
      ref.invalidate(goalRecommendationsProvider);

      // Await refreshed goal recommendations response so new plan renders immediately
      await ref.read(goalRecommendationsProvider.future);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile & AI Training Plan Updated!'),
            backgroundColor: AppTheme.successEmerald,
          ),
        );
        context.go('/recommendations');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _validationError = e.toString().replaceAll('Exception: ', ''));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save profile: $e'),
            backgroundColor: AppTheme.errorRose,
          ),
        );
      }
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
      'Primary Goal & Identity',
      'Body Metrics',
      'Training Profile',
      'Equipment & Constraints',
      'Review & Confirm',
    ];

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text(
          'Step ${_currentPage + 1} of 5: ${stepTitles[_currentPage]}',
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
          if (_validationError != null)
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
                      _validationError!,
                      style: TextStyle(color: theme.colorScheme.onErrorContainer, fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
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

        Center(
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'metric',
                label: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Metric (kg / cm)'),
                ),
              ),
              ButtonSegment(
                value: 'imperial',
                label: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Imperial (lbs / in)'),
                ),
              ),
            ],
            selected: {_draftProfile!.unitSystem},
            onSelectionChanged: (set) => _switchUnitSystem(set.first),
          ),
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
                    value: (_draftProfile!.biologicalSex == 'male' || _draftProfile!.biologicalSex == 'female')
                        ? _draftProfile!.biologicalSex
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                    ),
                    hint: const Text('Select Sex', overflow: TextOverflow.ellipsis),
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
            decoration: const InputDecoration(suffixText: 'cm', hintText: 'e.g. 178.0'),
          ),

        const SizedBox(height: 24),

        Text('Bodyweight', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _weightController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            suffixText: isImperial ? 'lbs' : 'kg',
            hintText: isImperial ? 'e.g. 175.0' : 'e.g. 80.0',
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
            Text('Weekly Training Days', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                '${_draftProfile!.weeklyTrainingDays ?? 3} Days / Week',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0B0D12)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(7, (index) {
            final day = index + 1;
            final isSelected = (_draftProfile!.weeklyTrainingDays ?? 3) == day;
            return InkWell(
              onTap: () => setState(() => _draftProfile = _draftProfile!.copyWith(weeklyTrainingDays: day)),
              borderRadius: BorderRadius.circular(100),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 42,
                height: 42,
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
                    color: isSelected ? const Color(0xFF0B0D12) : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 32),

        Text('Session Duration', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          value: _draftProfile!.sessionDurationMin ?? 60,
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          ),
          items: const [
            DropdownMenuItem(value: 30, child: Text('30 Minutes (Express)')),
            DropdownMenuItem(value: 45, child: Text('45 Minutes')),
            DropdownMenuItem(value: 60, child: Text('60 Minutes (Standard)')),
            DropdownMenuItem(value: 90, child: Text('90 Minutes')),
            DropdownMenuItem(value: 120, child: Text('120+ Minutes')),
          ],
          onChanged: (val) => setState(() => _draftProfile = _draftProfile!.copyWith(sessionDurationMin: val)),
        ),
        const SizedBox(height: 24),

        Text('Preferred Split / Style', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _draftProfile!.trainingStyle,
          hint: const Text('Select training style'),
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          ),
          items: const [
            DropdownMenuItem(value: 'full_body', child: Text('Full Body')),
            DropdownMenuItem(value: 'upper_lower', child: Text('Upper / Lower Split')),
            DropdownMenuItem(value: 'push_pull_legs', child: Text('Push / Pull / Legs (PPL)')),
            DropdownMenuItem(value: 'circuit', child: Text('Circuit / HIIT')),
            DropdownMenuItem(value: 'other', child: Text('Other / Customized')),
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
                  if (selected) list.add(eq); else list.remove(eq);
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
                  if (selected) list.add(mg); else list.remove(mg);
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
                  if (selected) list.add(mg); else list.remove(mg);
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
            _SummaryRow('Display Name', _draftProfile!.username ?? 'Not Set'),
            _SummaryRow('Primary Goal', _draftProfile!.goal?.toUpperCase() ?? 'Not Set'),
          ],
        ),
        const SizedBox(height: 16),
        _SummaryCard(
          title: 'Body Metrics',
          onEdit: () => _pageController.animateToPage(1, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
          children: [
            _SummaryRow('Unit System', _draftProfile!.unitSystem.toUpperCase()),
            _SummaryRow('Age', _draftProfile!.age != null ? '${_draftProfile!.age} yrs' : 'Not Set'),
            _SummaryRow('Sex', _draftProfile!.biologicalSex?.toUpperCase() ?? 'Not Set'),
            _SummaryRow(
              'Height',
              _draftProfile!.heightCm != null
                  ? (_draftProfile!.unitSystem == 'imperial'
                      ? '${((_draftProfile!.heightCm! / 2.54) / 12).floor()}\' ${((_draftProfile!.heightCm! / 2.54) % 12).round()}" (${_draftProfile!.heightCm!.toStringAsFixed(1)} cm)'
                      : '${_draftProfile!.heightCm!.toStringAsFixed(1)} cm')
                  : 'Not Set',
            ),
            _SummaryRow(
              'Bodyweight',
              _draftProfile!.bodyweightKg != null
                  ? (_draftProfile!.unitSystem == 'imperial'
                      ? '${(_draftProfile!.bodyweightKg! / 0.45359237).toStringAsFixed(1)} lbs (${_draftProfile!.bodyweightKg!.toStringAsFixed(1)} kg)'
                      : '${_draftProfile!.bodyweightKg!.toStringAsFixed(1)} kg')
                  : 'Not Set',
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SummaryCard(
          title: 'Schedule & Split',
          onEdit: () => _pageController.animateToPage(2, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
          children: [
            _SummaryRow('Level', _draftProfile!.experienceLevel?.toUpperCase() ?? 'Not Set'),
            _SummaryRow('Days / Week', '${_draftProfile!.weeklyTrainingDays ?? 3} Days'),
            _SummaryRow('Duration', '${_draftProfile!.sessionDurationMin ?? 60} Minutes'),
            _SummaryRow('Training Style', _draftProfile!.trainingStyle?.toUpperCase() ?? 'Not Set'),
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
                color: isSelected ? const Color(0xFF0B0D12) : theme.colorScheme.onSurfaceVariant,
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
            color: isSelected ? const Color(0xFF0B0D12) : theme.colorScheme.onSurface,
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
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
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
