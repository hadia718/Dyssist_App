import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  // Supabase project URL
  static String get supabaseUrl => dotenv.env['SUPABASE_URL'] ?? '';

  // Supabase anonymous/public API key
  static String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY'] ?? '';

  // OpenAI API Key
  static String get openaiApiKey => dotenv.env['OPENAI_API_KEY'] ?? '';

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
