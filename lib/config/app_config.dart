import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  // Supabase project URL
  static String get supabaseUrl => dotenv.env['SUPABASE_URL'] ?? '';

  // Supabase anonymous/public API key
  static String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY'] ?? '';

  // OpenAI API Key
  static String get openaiApiKey => dotenv.env['OPENAI_API_KEY'] ?? '';

  // Base URL of the Dyssist assessment/recommendation API (ran_api).
  // Serves /analyze-ran, /analyze-writing, /writing-helper, /transcribe and
  // the recommendation endpoints. Lives here rather than in a screen so
  // every caller points at the same deploy.
  //
  // A --dart-define wins over the .env value, so a local backend can be
  // used without editing any file:
  //   flutter run --dart-define=RAN_API_URL=http://10.0.2.2:8000
  static const String _apiBaseUrlOverride =
      String.fromEnvironment('RAN_API_URL');

  static String get apiBaseUrl {
    if (_apiBaseUrlOverride.isNotEmpty) return _apiBaseUrlOverride;
    final fromEnv = dotenv.env['RAN_API_URL'];
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
    return 'https://dyssist-app.onrender.com';
  }

  // Validate that keys were actually injected (call this in main() at startup)
  static void assertConfigured() {
    assert(
      supabaseUrl.isNotEmpty,
      'SUPABASE_URL is not set in .env file.',
    );
    assert(
      supabaseAnonKey.isNotEmpty,
      'SUPABASE_ANON_KEY is not set in .env file.',
    );
    assert(
      openaiApiKey.isNotEmpty,
      'OPENAI_API_KEY is not set in .env file.',
    );
  }
}
