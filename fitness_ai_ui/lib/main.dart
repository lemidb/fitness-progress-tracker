import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/account_scope.dart';
import 'app/app.dart';
import 'core/auth/google_sign_in.dart';
import 'core/config/app_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load env variables
  await dotenv.load(fileName: ".env");

  final config = AppConfig.fromEnvironment();

  // Initialize Supabase. It listens for the OAuth callback link and exchanges
  // the PKCE code in it for a session.
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      detectSessionInUriPredicate: kIsWeb ? null : isAuthCallbackUri,
    ),
  );

  runApp(
    AccountScope(
      auth: Supabase.instance.client.auth,
      child: const FitnessAiApp(),
    ),
  );
}
