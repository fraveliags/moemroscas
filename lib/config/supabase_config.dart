import 'package:flutter_dotenv/flutter_dotenv.dart';

class SupabaseConfig {
  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _envPublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static String get url {
    if (_envUrl.isNotEmpty) return _envUrl.trim();
    return (dotenv.maybeGet('SUPABASE_URL') ?? '').trim();
  }

  static String get publishableKey {
    if (_envPublishableKey.isNotEmpty) return _envPublishableKey.trim();
    if (_envAnonKey.isNotEmpty) return _envAnonKey.trim();
    final fromPublishable = (dotenv.maybeGet('SUPABASE_PUBLISHABLE_KEY') ?? '').trim();
    if (fromPublishable.isNotEmpty) return fromPublishable;
    return (dotenv.maybeGet('SUPABASE_ANON_KEY') ?? '').trim();
  }

  static bool get isConfigured {
    final currentUrl = url;
    final currentKey = publishableKey;
    if (currentUrl.isEmpty || currentKey.isEmpty) return false;
    if (currentUrl.contains('tu-proyecto.supabase.co')) return false;
    if (currentKey.contains('tu-anon-key-aqui')) return false;
    return currentUrl.startsWith('https://') || currentUrl.startsWith('http://');
  }
}
