import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/rosca_repository.dart';
import 'catalogo_screen.dart';
import 'inventario_screen.dart';
import 'nuevo_pedido_screen.dart';
import 'seguimiento_screen.dart';
import 'vendedores_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.repository,
    this.enableRealtime = false,
  });

  final RoscaRepository repository;
  final bool enableRealtime;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  int _catalogVersion = 0;
  int _pedidosVersion = 0;
  int _inventoryVersion = 0;
  int _vendedoresVersion = 0;
  RealtimeChannel? _pedidosChannel;
  RealtimeChannel? _comprasChannel;
  RealtimeChannel? _vendedoresChannel;
  RealtimeChannel? _gastosChannel;

  @override
  void initState() {
    super.initState();
    if (widget.enableRealtime && !widget.repository.isDemoMode) {
      _subscribePedidosRealtime();
    }
  }

  void _subscribePedidosRealtime() {
    try {
      _pedidosChannel = Supabase.instance.client
          .channel('public:pedidos_changes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'pedidos',
            callback: (_) {
              if (mounted) {
                setState(() {
                  _pedidosVersion++;
                  _inventoryVersion++;
                  _vendedoresVersion++;
                });
              }
            },
          )
          .subscribe();

      _comprasChannel = Supabase.instance.client
          .channel('public:compras_inventario_changes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'compras_inventario',
            callback: (_) {
              if (mounted) {
                setState(() => _inventoryVersion++);
              }
            },
          )
          .subscribe();

      _vendedoresChannel = Supabase.instance.client
          .channel('public:vendedores_changes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'vendedores',
            callback: (_) {
              if (mounted) {
                setState(() {
                  _vendedoresVersion++;
                  _catalogVersion++;
                });
              }
            },
          )
          .subscribe();

      _gastosChannel = Supabase.instance.client
          .channel('public:gastos_insumos_changes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'gastos_insumos',
            callback: (_) {
              if (mounted) {
                setState(() => _inventoryVersion++);
              }
            },
          )
          .subscribe();
    } catch (_) {
      // Si Realtime no está habilitado en el proyecto, el refresh manual sigue funcionando.
    }
  }

  @override
  void dispose() {
    final channel = _pedidosChannel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    final comprasChannel = _comprasChannel;
    if (comprasChannel != null) {
      Supabase.instance.client.removeChannel(comprasChannel);
    }
    final vendedoresChannel = _vendedoresChannel;
    if (vendedoresChannel != null) {
      Supabase.instance.client.removeChannel(vendedoresChannel);
    }
    final gastosChannel = _gastosChannel;
    if (gastosChannel != null) {
      Supabase.instance.client.removeChannel(gastosChannel);
    }
    super.dispose();
  }

  void _handleCatalogChanged() {
    setState(() {
      _catalogVersion++;
      _inventoryVersion++;
    });
  }

  void _handleInventoryChanged() {
    setState(() {
      _inventoryVersion++;
      _vendedoresVersion++;
    });
  }

  void _handleVendedoresChanged() {
    setState(() {
      _vendedoresVersion++;
      _catalogVersion++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          SeguimientoScreen(
            repository: widget.repository,
            refreshVersion: _pedidosVersion,
            onGoToNuevoPedido: () => setState(() => _selectedIndex = 1),
            onPedidosChanged: _handleInventoryChanged,
          ),
          NuevoPedidoScreen(
            repository: widget.repository,
            catalogVersion: _catalogVersion,
            inventoryVersion: _inventoryVersion,
            onGoToInventario: () => setState(() => _selectedIndex = 2),
            onPedidoCreated: (_) {
              setState(() {
                _pedidosVersion++;
                _inventoryVersion++;
                _vendedoresVersion++;
                _selectedIndex = 0;
              });
            },
          ),
          InventarioScreen(
            repository: widget.repository,
            refreshVersion: _inventoryVersion,
            isActive: _selectedIndex == 2,
            onInventoryChanged: _handleInventoryChanged,
          ),
          VendedoresScreen(
            repository: widget.repository,
            refreshVersion: _vendedoresVersion,
            isActive: _selectedIndex == 3,
            onVendedoresChanged: _handleVendedoresChanged,
          ),
          CatalogoScreen(
            repository: widget.repository,
            isActive: _selectedIndex == 4,
            onCatalogChanged: _handleCatalogChanged,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.track_changes_outlined),
            selectedIcon: Icon(Icons.track_changes),
            label: 'Seguimiento',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_shopping_cart_outlined),
            selectedIcon: Icon(Icons.add_shopping_cart),
            label: 'Pedido',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Inventario',
          ),
          NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon: Icon(Icons.badge),
            label: 'Vendedores',
          ),
          NavigationDestination(
            icon: Icon(Icons.category_outlined),
            selectedIcon: Icon(Icons.category),
            label: 'Catálogo',
          ),
        ],
      ),
    );
  }
}
