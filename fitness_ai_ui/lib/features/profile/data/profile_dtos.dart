class UserProfile {
  final String userId;
  final String? username;
  final String? email;
  final String? goal;
  final int? weeklyTrainingDays;
  final String? experienceLevel;
  final List<String> availableEquipment;
  final List<String> preferredMuscleGroups;
  final List<String> avoidMuscleGroups;
  final List<String> avoidExercises;
  final double? bodyweightKg;
  final String unitSystem;
  final int? age;
  final String? biologicalSex;
  final double? heightCm;
  final String? trainingStyle;
  final int? sessionDurationMin;
  final String? injuryNotes;

  UserProfile({
    required this.userId,
    this.username,
    this.email,
    this.goal,
    this.weeklyTrainingDays,
    this.experienceLevel,
    required this.availableEquipment,
    required this.preferredMuscleGroups,
    required this.avoidMuscleGroups,
    required this.avoidExercises,
    this.bodyweightKg,
    required this.unitSystem,
    this.age,
    this.biologicalSex,
    this.heightCm,
    this.trainingStyle,
    this.sessionDurationMin,
    this.injuryNotes,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: json['user_id']?.toString() ?? json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? json['display_name']?.toString() ?? json['name']?.toString(),
      email: json['email']?.toString(),
      goal: json['goal']?.toString(),
      weeklyTrainingDays: (json['weekly_training_days'] as num?)?.toInt() ?? (json['training_days'] as num?)?.toInt(),
      experienceLevel: json['experience_level']?.toString() ?? json['level']?.toString(),
      availableEquipment: (json['available_equipment'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      preferredMuscleGroups: (json['preferred_muscle_groups'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      avoidMuscleGroups: (json['avoid_muscle_groups'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      avoidExercises: (json['avoid_exercises'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      bodyweightKg: (json['bodyweight_kg'] as num?)?.toDouble() ?? (json['weight_kg'] as num?)?.toDouble(),
      unitSystem: json['unit_system']?.toString() ?? 'metric',
      age: (json['age'] as num?)?.toInt(),
      biologicalSex: json['biological_sex']?.toString() ?? json['sex']?.toString() ?? json['gender']?.toString(),
      heightCm: (json['height_cm'] as num?)?.toDouble() ?? (json['height'] as num?)?.toDouble(),
      trainingStyle: json['training_style']?.toString() ?? json['split']?.toString(),
      sessionDurationMin: (json['session_duration_min'] as num?)?.toInt() ?? (json['duration_min'] as num?)?.toInt(),
      injuryNotes: json['injury_notes']?.toString() ?? json['injuries']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'goal': goal,
      'weekly_training_days': weeklyTrainingDays,
      'experience_level': experienceLevel,
      'available_equipment': availableEquipment,
      'preferred_muscle_groups': preferredMuscleGroups,
      'avoid_muscle_groups': avoidMuscleGroups,
      'avoid_exercises': avoidExercises,
      'bodyweight_kg': bodyweightKg,
      'unit_system': unitSystem,
      'age': age,
      'biological_sex': biologicalSex,
      'height_cm': heightCm,
      'training_style': trainingStyle,
      'session_duration_min': sessionDurationMin,
      'injury_notes': injuryNotes,
    };
  }

  UserProfile copyWith({
    String? username,
    bool clearUsername = false,
    String? goal,
    int? weeklyTrainingDays,
    String? experienceLevel,
    List<String>? availableEquipment,
    List<String>? preferredMuscleGroups,
    List<String>? avoidMuscleGroups,
    List<String>? avoidExercises,
    double? bodyweightKg,
    String? unitSystem,
    int? age,
    String? biologicalSex,
    double? heightCm,
    String? trainingStyle,
    int? sessionDurationMin,
    String? injuryNotes,
  }) {
    return UserProfile(
      userId: userId,
      username: clearUsername ? null : (username ?? this.username),
      email: email,
      goal: goal ?? this.goal,
      weeklyTrainingDays: weeklyTrainingDays ?? this.weeklyTrainingDays,
      experienceLevel: experienceLevel ?? this.experienceLevel,
      availableEquipment: availableEquipment ?? this.availableEquipment,
      preferredMuscleGroups: preferredMuscleGroups ?? this.preferredMuscleGroups,
      avoidMuscleGroups: avoidMuscleGroups ?? this.avoidMuscleGroups,
      avoidExercises: avoidExercises ?? this.avoidExercises,
      bodyweightKg: bodyweightKg ?? this.bodyweightKg,
      unitSystem: unitSystem ?? this.unitSystem,
      age: age ?? this.age,
      biologicalSex: biologicalSex ?? this.biologicalSex,
      heightCm: heightCm ?? this.heightCm,
      trainingStyle: trainingStyle ?? this.trainingStyle,
      sessionDurationMin: sessionDurationMin ?? this.sessionDurationMin,
      injuryNotes: injuryNotes ?? this.injuryNotes,
    );
  }
}
