import 'package:flutter/material.dart';

import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import 'rellenos_screen.dart';
import 'tamanos_screen.dart';

class CatalogoScreen extends StatelessWidget {
  const CatalogoScreen({
    super.key,
    required this.repository,
    required this.onCatalogChanged,
  });

  final RoscaRepository repository;
  final VoidCallback onCatalogChanged;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Catálogo'),
          bottom: const TabBar(
            labelColor: AppTheme.primaryGold,
            unselectedLabelColor: Color(0xFF7A6354),
            indicatorColor: AppTheme.primaryGold,
            tabs: [
              Tab(
                icon: Icon(Icons.donut_large_outlined, size: 19),
                text: 'Tamaños',
              ),
              Tab(
                icon: Icon(Icons.icecream_outlined, size: 19),
                text: 'Rellenos',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            TamanosScreen(
              repository: repository,
              onCatalogChanged: onCatalogChanged,
              embedded: true,
            ),
            RellenosScreen(
              repository: repository,
              onCatalogChanged: onCatalogChanged,
              embedded: true,
            ),
          ],
        ),
      ),
    );
  }
}
