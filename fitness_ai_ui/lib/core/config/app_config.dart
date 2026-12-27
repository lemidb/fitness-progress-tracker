import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Public contact address. Keep in step with support_email in the backend's config.py.
const supportEmail = 'lemimelkamu@gmail.com';

/// Hosted apart from the API so it stays up when the server sleeps. Play Console links to it too.
const privacyPolicyUrl = 'https://jemawlift-privacy.pages.dev/';

class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    required this.apiBaseUrl,
  });

  final String supabaseUrl;
  final String supabasePublishableKey;
  final String apiBaseUrl;

  factory AppConfig.fromEnvironment() {
    return AppConfig(
      supabaseUrl: const String.fromEnvironment('SUPABASE_URL').isNotEmpty 
          ? const String.fromEnvironment('SUPABASE_URL') 
          : dotenv.env['SUPABASE_URL'] ?? '',
      supabasePublishableKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY').isNotEmpty
          ? const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY')
          : dotenv.env['SUPABASE_PUBLISHABLE_KEY'] ?? '',
      apiBaseUrl: const String.fromEnvironment('API_BASE_URL').isNotEmpty
          ? const String.fromEnvironment('API_BASE_URL')
          : dotenv.env['API_BASE_URL'] ?? 'http://127.0.0.1:8000',
    );
  }

  /// Why this configuration must not be used, for developers, or null if it is
  /// fine. Never includes a configured value.
  String? problem({required bool release}) {
    if (_isServerKey(supabasePublishableKey)) {
      return 'SUPABASE_PUBLISHABLE_KEY holds a server-only key';
    }
    if (!release) return null;
    if (supabasePublishableKey.isEmpty) return 'SUPABASE_PUBLISHABLE_KEY is missing';
    if (!_isPublicHttps(supabaseUrl)) return 'SUPABASE_URL must be a public https address';
    if (!_isPublicHttps(apiBaseUrl)) return 'API_BASE_URL must be a public https address';
    return null;
  }

  static bool _isPublicHttps(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    return !const {'localhost', '::1', '10.0.2.2'}.contains(uri.host) && !uri.host.startsWith('127.');
  }

  /// Whether [key] is Supabase's secret or service-role key, which bypasses all
  /// row security and must never ship in an app.
  static bool _isServerKey(String key) {
    if (key.startsWith('sb_secret_')) return true;
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      return claims is Map && claims['role'] == 'service_role';
    } on FormatException {
      return false;
    }
  }

  bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  bool get isApiConfigured => apiBaseUrl.isNotEmpty;
}
