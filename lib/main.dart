import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'screens/home_shell.dart';
import 'screens/setup_supabase_screen.dart';
import 'services/rosca_repository.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // Si no existe .env o se pasan variables con --dart-define, continuamos.
  }

  RoscaRepository? repository;
  String? initError;

  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
      );
      repository = SupabaseRoscaRepository(Supabase.instance.client);
    } catch (e) {
      initError = 'No se pudo inicializar Supabase: $e';
    }
  }

  runApp(
    MoemRoscasApp(
      repository: repository,
      initError: initError,
      enableRealtime: repository != null,
    ),
  );
}

class MoemRoscasApp extends StatelessWidget {
  const MoemRoscasApp({
    super.key,
    this.repository,
    this.initError,
    this.enableRealtime = false,
  });

  final RoscaRepository? repository;
  final String? initError;
  final bool enableRealtime;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moem Roscas',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: repository != null
          ? HomeShell(
              repository: repository!,
              enableRealtime: enableRealtime,
            )
          : SetupSupabaseScreen(initError: initError),
    );
  }
}
