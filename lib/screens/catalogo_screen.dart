import 'package:flutter/material.dart';

import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_pin_lock_view.dart';
import '../widgets/common_widgets.dart';
import 'rellenos_screen.dart';
import 'tamanos_screen.dart';

class CatalogoScreen extends StatefulWidget {
  const CatalogoScreen({
    super.key,
    required this.repository,
    required this.onCatalogChanged,
    this.isActive = true,
  });

  final RoscaRepository repository;
  final VoidCallback onCatalogChanged;
  final bool isActive;

  @override
  State<CatalogoScreen> createState() => _CatalogoScreenState();
}

class _CatalogoScreenState extends State<CatalogoScreen> {
  bool _unlocked = false;

  @override
  void didUpdateWidget(covariant CatalogoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive && _unlocked) {
      setState(() => _unlocked = false);
    }
  }

  void _lock() {
    FocusScope.of(context).unfocus();
    setState(() => _unlocked = false);
    showAppSnackBar(context, 'Módulo de Catálogo bloqueado');
  }

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Catálogo'),
        ),
        body: AdminPinLockView(
          fieldKey: const Key('catalogo_pin_field'),
          subtitle:
              'Ingresa la clave de administrador para administrar tamaños, precios de compra, comisiones y rellenos.',
          buttonLabel: 'Desbloquear Catálogo',
          onUnlocked: () => setState(() => _unlocked = true),
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Catálogo'),
          actions: [
            IconButton(
              tooltip: 'Bloquear catálogo',
              onPressed: _lock,
              icon: const Icon(Icons.lock_outline_rounded),
            ),
          ],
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
              repository: widget.repository,
              onCatalogChanged: widget.onCatalogChanged,
              embedded: true,
            ),
            RellenosScreen(
              repository: widget.repository,
              onCatalogChanged: widget.onCatalogChanged,
              embedded: true,
            ),
          ],
        ),
      ),
    );
  }
}
