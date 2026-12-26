import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth/auth_repository.dart';
import 'auth/auth_state.dart';
import 'config/app_config.dart';
import 'network/fitness_api.dart';

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return createAuthRepository(ref.watch(appConfigProvider));
});

final fitnessApiProvider = Provider<FitnessApi>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return FitnessApi(
    config: ref.watch(appConfigProvider),
    auth: repo,
    onSessionExpired: () => ref.read(authStateControllerProvider.notifier).expireSession(),
  );
});

final sharedPreferencesProvider = FutureProvider<SharedPreferences>((ref) {
  return SharedPreferences.getInstance();
});

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    ref.listen(sharedPreferencesProvider, (previous, next) {
      next.whenData((prefs) {
        final raw = prefs.getString(_key);
        if (raw == 'dark') {
          state = ThemeMode.dark;
        } else if (raw == 'light') {
          state = ThemeMode.light;
        }
      });
    });
    return ThemeMode.system;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await ref.read(sharedPreferencesProvider.future);
    String modeStr = 'system';
    if (mode == ThemeMode.dark) modeStr = 'dark';
    if (mode == ThemeMode.light) modeStr = 'light';
    await prefs.setString(_key, modeStr);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

