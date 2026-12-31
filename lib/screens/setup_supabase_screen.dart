import 'package:flutter/material.dart';

import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import 'home_shell.dart';

class SetupSupabaseScreen extends StatelessWidget {
  const SetupSupabaseScreen({super.key, this.initError});

  final String? initError;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(
                        color: AppTheme.softSand,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.bakery_dining,
                        size: 48,
                        color: AppTheme.primaryGold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Moem Roscas',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.deepCocoa,
                        ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Conecta tu proyecto de Supabase para guardar tamaños, rellenos y pedidos en la nube.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF7A6354), fontSize: 14.5),
                  ),
                  if (initError != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        initError!,
                        style: const TextStyle(
                          color: Color(0xFF991B1B),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Pasos rápidos para conectar Supabase',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                          SizedBox(height: 12),
                          _StepItem(
                            number: '1',
                            text:
                                'Abre tu proyecto en Supabase y ejecuta el archivo supabase/schema.sql en el SQL Editor (opcionalmente también supabase/seed.sql).',
                          ),
                          SizedBox(height: 10),
                          _StepItem(
                            number: '2',
                            text:
                                'Copia tu Project URL y tu Anon Key desde Project Settings > API y pégalas en el archivo .env de este proyecto.',
                          ),
                          SizedBox(height: 10),
                          _StepItem(
                            number: '3',
                            text:
                                'Reinicia la app y todos los módulos quedarán conectados directamente a tu base de datos.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => HomeShell(
                            repository: InMemoryRoscaRepository(),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Probar ahora en modo demo local'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  const _StepItem({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: AppTheme.primaryGold,
          foregroundColor: Colors.white,
          child: Text(
            number,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppTheme.deepCocoa,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
