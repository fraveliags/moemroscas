import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_security.dart';
import '../models/compra_inventario.dart';
import '../models/gasto_insumo.dart';
import '../models/tamano_rosca.dart';
import '../models/vendedor.dart';
import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common_widgets.dart';
import 'gastos_insumos_screen.dart';

class InventarioScreen extends StatefulWidget {
  const InventarioScreen({
    super.key,
    required this.repository,
    required this.refreshVersion,
    required this.onInventoryChanged,
    this.isActive = true,
  });

  final RoscaRepository repository;
  final int refreshVersion;
  final VoidCallback onInventoryChanged;
  final bool isActive;

  @override
  State<InventarioScreen> createState() => _InventarioScreenState();
}

class _InventarioScreenState extends State<InventarioScreen>
    with SingleTickerProviderStateMixin {
  ResumenFinanciero? _resumen;
  bool _loading = true;
  String? _error;
  bool _inventarioUnlocked = false;
  bool _obscurePin = true;
  String? _pinError;
  final _pinCtrl = TextEditingController();
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this)
      ..addListener(() {
        if (!_tabController.indexIsChanging && mounted) {
          setState(() {});
        }
      });
    _load();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant InventarioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive && _inventarioUnlocked) {
      setState(_resetInventarioLockState);
    }
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _load();
    }
  }

  void _resetInventarioLockState() {
    _inventarioUnlocked = false;
    _obscurePin = true;
    _pinError = null;
    _pinCtrl.clear();
  }

  void _lockInventario() {
    FocusScope.of(context).unfocus();
    setState(_resetInventarioLockState);
    showAppSnackBar(context, 'Módulo de Inventario bloqueado');
  }

  void _tryUnlockInventario() {
    final entered = _pinCtrl.text.trim();
    if (entered.isEmpty) {
      setState(() => _pinError = 'Ingresa la clave de acceso.');
      return;
    }
    if (AppSecurity.validateInventarioPin(entered)) {
      FocusScope.of(context).unfocus();
      setState(() {
        _inventarioUnlocked = true;
        _pinError = null;
        _pinCtrl.clear();
      });
    } else {
      setState(() => _pinError = 'Clave incorrecta. Intenta de nuevo.');
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resumen = await widget.repository.fetchResumenInventario();
      if (!mounted) return;
      setState(() {
        _resumen = resumen;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar el inventario: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openCompraForm({
    CompraInventario? existing,
    TamanoRosca? preselectedTamano,
    int? initialCantidad,
  }) async {
    final resumen = _resumen;
    if (resumen == null) return;

    final tamanos = resumen.porTamano.map((r) => r.tamano).toList();
    if (tamanos.isEmpty) {
      showAppSnackBar(
        context,
        'Primero da de alta al menos un tamaño en la pestaña "Tamaños"',
        isError: true,
      );
      return;
    }

    final saved = await showModalBottomSheet<CompraInventario>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _CompraFormSheet(
        tamanos: tamanos,
        resumen: resumen,
        existing: existing,
        preselectedTamano: preselectedTamano,
        initialCantidad: initialCantidad,
      ),
    );

    if (saved == null) return;

    try {
      if (existing == null) {
        await widget.repository.createCompra(saved);
        if (mounted) {
          showAppSnackBar(
            context,
            'Compra registrada: +${saved.cantidad} ${saved.tamanoNombre}',
          );
        }
      } else {
        await widget.repository.updateCompra(saved);
        if (mounted) {
          showAppSnackBar(context, 'Compra actualizada');
        }
      }
      widget.onInventoryChanged();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al guardar compra: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _deleteCompra(CompraInventario compra) async {
    final confirmed = await showConfirmDeleteDialog(
      context: context,
      title: 'Eliminar registro de compra',
      message:
          '¿Deseas eliminar la compra de ${compra.cantidad}× ${compra.tamanoNombre} (${AppFormatters.currency(compra.costoTotal)})? Esto descontará esas piezas del inventario.',
    );
    if (!confirmed) return;

    try {
      await widget.repository.deleteCompra(compra.id);
      if (mounted) {
        showAppSnackBar(context, 'Compra eliminada del inventario');
      }
      widget.onInventoryChanged();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al eliminar compra: $e',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_inventarioUnlocked) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Inventario y Ganancias'),
        ),
        body: _buildInventarioLockedView(),
      );
    }

    final showCompraFab = _tabController.index == 0 ||
        _tabController.index == 1 ||
        _tabController.index == 2;
    final backorderTotal = _resumen?.totalRoscasBackorder ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario y Ganancias'),
        actions: [
          IconButton(
            tooltip: 'Bloquear inventario',
            onPressed: _lockInventario,
            icon: const Icon(Icons.lock_outline_rounded),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: false,
          labelColor: AppTheme.primaryGold,
          unselectedLabelColor: const Color(0xFF7A6354),
          indicatorColor: AppTheme.primaryGold,
          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
          labelStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
          tabs: [
            const Tab(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Stock')),
            ),
            Tab(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  backorderTotal > 0
                      ? 'Backorder ($backorderTotal)'
                      : 'Backorder',
                ),
              ),
            ),
            const Tab(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Compras')),
            ),
            const Tab(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Insumos')),
            ),
            const Tab(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Ganancias')),
            ),
          ],
        ),
      ),
      floatingActionButton: showCompraFab
          ? FloatingActionButton.extended(
              heroTag: 'fab_inventario',
              onPressed: () => _openCompraForm(),
              icon: const Icon(Icons.add_box_outlined),
              label: const Text('Cargar compra'),
            )
          : null,
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDataTab((resumen) => _buildStockSlivers(resumen)),
          _buildDataTab((resumen) => _buildBackorderSlivers(resumen)),
          _buildDataTab((resumen) => _buildComprasSlivers(resumen)),
          GastosInsumosScreen(
            repository: widget.repository,
            refreshVersion: widget.refreshVersion,
            embedded: true,
            onGastosChanged: () {
              widget.onInventoryChanged();
              _load();
            },
          ),
          _buildDataTab((resumen) => _buildGananciasSlivers(resumen)),
        ],
      ),
    );
  }

  Widget _buildInventarioLockedView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGold.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        size: 32,
                        color: AppTheme.primaryGold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Acceso restringido',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Ingresa la clave de administrador para consultar y administrar inventario, compras, insumos y ganancias.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF7A6354),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    key: const Key('inventario_pin_field'),
                    controller: _pinCtrl,
                    obscureText: _obscurePin,
                    keyboardType: AppSecurity.isNumericPin
                        ? TextInputType.number
                        : TextInputType.visiblePassword,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_pinError != null) {
                        setState(() => _pinError = null);
                      }
                    },
                    onSubmitted: (_) => _tryUnlockInventario(),
                    decoration: InputDecoration(
                      labelText: 'Clave de acceso',
                      prefixIcon: const Icon(Icons.key_rounded),
                      errorText: _pinError,
                      suffixIcon: IconButton(
                        tooltip: _obscurePin ? 'Mostrar clave' : 'Ocultar clave',
                        onPressed: () {
                          setState(() => _obscurePin = !_obscurePin);
                        },
                        icon: Icon(
                          _obscurePin
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _tryUnlockInventario,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text('Desbloquear Inventario'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDataTab(List<Widget> Function(ResumenFinanciero) sliversBuilder) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyStateView(
        icon: Icons.error_outline,
        title: 'Error cargando inventario',
        subtitle: _error!,
        actionLabel: 'Reintentar',
        onAction: _load,
      );
    }

    final resumen = _resumen!;

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          ...sliversBuilder(resumen),
        ],
      ),
    );
  }

  List<Widget> _buildStockSlivers(ResumenFinanciero resumen) {
    if (resumen.porTamano.isEmpty) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.donut_large_outlined,
            title: 'No hay tamaños registrados',
            subtitle:
                'Registra primero los tamaños de rosca en la pestaña "Tamaños" para poder llevar su inventario.',
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: _SummaryMetricTile(
                  label: 'Disponibles',
                  value: '${resumen.totalRoscasDisponibles}',
                  bg: AppTheme.statusDeliveredBg,
                  fg: AppTheme.statusDeliveredFg,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryMetricTile(
                  label: 'Compradas',
                  value: '${resumen.totalRoscasCompradas}',
                  bg: AppTheme.statusReadyBg,
                  fg: AppTheme.statusReadyFg,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryMetricTile(
                  label: 'Vendidas',
                  value: '${resumen.totalRoscasVendidas}',
                  bg: AppTheme.statusPreparingBg,
                  fg: AppTheme.statusPreparingFg,
                ),
              ),
              if (resumen.tieneBackorder) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _tabController.animateTo(1),
                    child: _SummaryMetricTile(
                      label: 'Backorder',
                      value: '${resumen.totalRoscasBackorder}',
                      bg: const Color(0xFFFEE2E2),
                      fg: const Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      if (resumen.tieneBackorder)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Card(
              color: const Color(0xFFFFF7ED),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFFFDBA74)),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.schedule_rounded,
                  color: Color(0xFFC2410C),
                ),
                title: Text(
                  'Tienes ${resumen.totalRoscasBackorder} rosca(s) en backorder',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: Color(0xFF9A3412),
                  ),
                ),
                subtitle: Text(
                  'En ${resumen.tamanosEnBackorder.length} tamaño(s) · Inversión est.: ${AppFormatters.currency(resumen.inversionEstimadaBackorder)}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: TextButton(
                  onPressed: () => _tabController.animateTo(1),
                  child: const Text('Ver resumen'),
                ),
              ),
            ),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        sliver: SliverList.separated(
          itemCount: resumen.porTamano.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final item = resumen.porTamano[index];
            return _StockTamanoCard(
              item: item,
              onSurtir: () => _openCompraForm(
                preselectedTamano: item.tamano,
                initialCantidad: item.enBackorder ? item.backorder : null,
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildBackorderSlivers(ResumenFinanciero resumen) {
    if (!resumen.tieneBackorder) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.check_circle_outline_rounded,
            title: 'Sin roscas en backorder',
            subtitle:
                'Todas las roscas vendidas están cubiertas por tu inventario actual. Cuando levantes pedidos sin existencia aparecerán aquí.',
          ),
        ),
      ];
    }

    final enBackorder = resumen.tamanosEnBackorder;
    final desgloseRellenos = resumen.desgloseBackorderPorRelleno;

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        sliver: SliverList.list(
          children: [
            Card(
              color: const Color(0xFFFFF7ED),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFFFDBA74)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFED7AA),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.schedule_rounded,
                            color: Color(0xFFC2410C),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Resumen de Backorder',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF9A3412),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${resumen.totalRoscasBackorder} rosca(s) vendidas pendientes de surtir',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.deepCocoa,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryMetricTile(
                            label: 'Por surtir',
                            value: '${resumen.totalRoscasBackorder}',
                            bg: const Color(0xFFFEE2E2),
                            fg: const Color(0xFFDC2626),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryMetricTile(
                            label: 'Tamaños',
                            value: '${enBackorder.length}',
                            bg: AppTheme.statusPreparingBg,
                            fg: AppTheme.statusPreparingFg,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _FinanceRow(
                      label: 'Inversión est. para cubrir backorder',
                      value: AppFormatters.currency(
                        resumen.inversionEstimadaBackorder,
                      ),
                      bold: true,
                      valueColor: const Color(0xFFC2410C),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Al cargar tus compras de ${CompraInventario.defaultProveedor}, el backorder se descontará automáticamente.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF7A6354),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const SectionHeader(
              title: 'Roscas por comprar (por tamaño)',
              icon: Icons.shopping_cart_checkout_rounded,
            ),
            const SizedBox(height: 10),
            for (final item in enBackorder) ...[
              _BackorderTamanoCard(
                item: item,
                onSurtir: () => _openCompraForm(
                  preselectedTamano: item.tamano,
                  initialCantidad: item.backorder,
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (desgloseRellenos.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionHeader(
                title: 'Rellenos pedidos en tamaños con backorder',
                icon: Icons.bakery_dining_outlined,
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    for (int i = 0; i < desgloseRellenos.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: AppTheme.statusPreparingBg,
                          foregroundColor: AppTheme.statusPreparingFg,
                          child: Text(
                            '${desgloseRellenos[i].cantidadVendida}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        title: Text(
                          '${desgloseRellenos[i].tamanoNombre} · ${desgloseRellenos[i].rellenoNombre}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          '${desgloseRellenos[i].pedidosCount} pedido(s) · ${desgloseRellenos[i].cantidadVendida} pieza(s) vendidas',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildComprasSlivers(ResumenFinanciero resumen) {
    if (resumen.compras.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.add_box_outlined,
            title: 'Aún no hay compras cargadas',
            subtitle:
                'Registra las roscas que compraste con su costo unitario para alimentar tu inventario y calcular tus ganancias.',
            actionLabel: 'Cargar primera compra',
            onAction: () => _openCompraForm(),
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.softSand,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderWarm),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_cart_checkout,
                  color: AppTheme.primaryGold,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Inversión total en compras',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF7A6354),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${resumen.compras.length} compras · ${resumen.totalRoscasCompradas} roscas',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  AppFormatters.currency(resumen.inversionTotalCompras),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryGold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        sliver: SliverList.separated(
          itemCount: resumen.compras.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final compra = resumen.compras[index];
            return _CompraCard(
              compra: compra,
              onEdit: () => _openCompraForm(existing: compra),
              onDelete: () => _deleteCompra(compra),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildGananciasSlivers(ResumenFinanciero resumen) {
    final gananciaPositiva = resumen.gananciaPorVentas >= 0;
    final balancePositivo = resumen.gananciaNetaVsInversion >= 0;
    final flujoPositivo = resumen.flujoCajaReal >= 0;

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        sliver: SliverList.list(
          children: [
            // Tarjeta principal: Ganancia sobre roscas vendidas
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: gananciaPositiva
                                ? AppTheme.statusDeliveredBg
                                : const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.trending_up,
                            color: gananciaPositiva
                                ? AppTheme.statusDeliveredFg
                                : const Color(0xFFDC2626),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ganancia real de la venta',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                  color: AppTheme.deepCocoa,
                                ),
                              ),
                              Text(
                                'Ventas menos costo de roscas, comisiones e insumos',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF7A6354),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text(
                            AppFormatters.currency(resumen.gananciaPorVentas),
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: gananciaPositiva
                                  ? AppTheme.statusDeliveredFg
                                  : const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                        if (resumen.ventasTotales > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: gananciaPositiva
                                  ? AppTheme.statusDeliveredBg
                                  : const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${resumen.margenPromedioPorcentaje.toStringAsFixed(1)}% margen',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: gananciaPositiva
                                    ? AppTheme.statusDeliveredFg
                                    : const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    _FinanceRow(
                      label: 'Ventas totales (${resumen.totalRoscasVendidas} roscas)',
                      value: AppFormatters.currency(resumen.ventasTotales),
                      bold: true,
                    ),
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label: 'Costo de compra de lo vendido',
                      value:
                          '-${AppFormatters.currency(resumen.costoRoscasVendidas)}',
                      valueColor: const Color(0xFFB45309),
                    ),
                    if (resumen.comisionesVentas > 0) ...[
                      const SizedBox(height: 6),
                      _FinanceRow(
                        label: 'Comisiones por ventas',
                        value:
                            '-${AppFormatters.currency(resumen.comisionesVentas)}',
                        valueColor: const Color(0xFFB45309),
                      ),
                    ],
                    if (resumen.comisionesEnvios > 0) ...[
                      const SizedBox(height: 6),
                      _FinanceRow(
                        label: 'Comisiones por envíos (en ruta)',
                        value:
                            '-${AppFormatters.currency(resumen.comisionesEnvios)}',
                        valueColor: AppTheme.statusOnRouteFg,
                      ),
                    ],
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label:
                          'Gastos en insumos (${resumen.gastosInsumos.length})',
                      value:
                          '-${AppFormatters.currency(resumen.totalGastosInsumos)}',
                      valueColor: const Color(0xFFDC2626),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Tarjeta 2: Balance contra toda la inversión en inventario e insumos
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeader(
                      title: 'Balance vs inversión total',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                    const SizedBox(height: 12),
                    _FinanceRow(
                      label:
                          'Inversión en roscas (${resumen.totalRoscasCompradas} pzas)',
                      value: AppFormatters.currency(
                        resumen.inversionTotalCompras,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label: 'Gastos en insumos',
                      value: AppFormatters.currency(
                        resumen.totalGastosInsumos,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label: 'Ventas registradas',
                      value: AppFormatters.currency(resumen.ventasTotales),
                    ),
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label: 'Dinero cobrado (anticipos + entregas)',
                      value: AppFormatters.currency(resumen.totalCobrado),
                    ),
                    if (resumen.cobradoEfectivo > 0 ||
                        resumen.cobradoTransferencia > 0) ...[
                      const SizedBox(height: 4),
                      _FinanceRow(
                        label: '   • Cobrado en efectivo',
                        value: AppFormatters.currency(resumen.cobradoEfectivo),
                        valueColor: const Color(0xFF7A6354),
                      ),
                      const SizedBox(height: 2),
                      _FinanceRow(
                        label: '   • Cobrado por transferencia',
                        value: AppFormatters.currency(
                          resumen.cobradoTransferencia,
                        ),
                        valueColor: const Color(0xFF7A6354),
                      ),
                    ],
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label: 'Saldo pendiente por cobrar',
                      value: AppFormatters.currency(resumen.saldoPorCobrar),
                      valueColor: resumen.saldoPorCobrar > 0
                          ? AppTheme.statusPreparingFg
                          : AppTheme.statusDeliveredFg,
                    ),
                    if (resumen.comisionesTotales > 0) ...[
                      const SizedBox(height: 6),
                      _FinanceRow(
                        label: 'Comisiones y envíos a vendedores',
                        value:
                            AppFormatters.currency(resumen.comisionesTotales),
                        valueColor: const Color(0xFFB45309),
                      ),
                      if (resumen.comisionesVentas > 0) ...[
                        const SizedBox(height: 3),
                        _FinanceRow(
                          label: '   • Comisiones por ventas',
                          value:
                              AppFormatters.currency(resumen.comisionesVentas),
                          valueColor: const Color(0xFF7A6354),
                        ),
                      ],
                      if (resumen.comisionesEnvios > 0) ...[
                        const SizedBox(height: 2),
                        _FinanceRow(
                          label: '   • Envíos a repartidores',
                          value:
                              AppFormatters.currency(resumen.comisionesEnvios),
                          valueColor: const Color(0xFF7A6354),
                        ),
                      ],
                    ],
                    const Divider(height: 18),
                    _FinanceRow(
                      label: 'Ganancia neta real (Ventas - Todo)',
                      value: AppFormatters.currency(
                        resumen.gananciaNetaVsInversion,
                      ),
                      bold: true,
                      valueColor: balancePositivo
                          ? AppTheme.statusDeliveredFg
                          : const Color(0xFFDC2626),
                    ),
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label: 'Flujo de caja real (Cobrado - Todo)',
                      value: AppFormatters.currency(resumen.flujoCajaReal),
                      bold: true,
                      valueColor: flujoPositivo
                          ? AppTheme.statusDeliveredFg
                          : AppTheme.statusPreparingFg,
                    ),
                    const SizedBox(height: 6),
                    _FinanceRow(
                      label:
                          'Inventario restante al costo (${resumen.totalRoscasDisponibles} pzas)',
                      value:
                          AppFormatters.currency(resumen.valorInventarioActual),
                      valueColor: AppTheme.statusReadyFg,
                    ),
                  ],
                ),
              ),
            ),

            if (resumen.gastosInsumos.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(
                        title: 'Gastos en insumos por categoría',
                        icon: Icons.shopping_basket_outlined,
                      ),
                      const SizedBox(height: 10),
                      for (final cat in GastoInsumo.categorias) ...[
                        Builder(
                          builder: (context) {
                            final sumCat = resumen.gastosInsumos
                                .where((g) => g.categoria == cat)
                                .fold<double>(0, (s, g) => s + g.monto);
                            if (sumCat <= 0) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _FinanceRow(
                                label: cat,
                                value: AppFormatters.currency(sumCat),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 18),
            const SectionHeader(
              title: 'Rentabilidad por tamaño',
              icon: Icons.donut_large_outlined,
            ),
            const SizedBox(height: 10),

            if (resumen.porTamano.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay tamaños registrados todavía.'),
                ),
              )
            else
              for (final item in resumen.porTamano) ...[
                _GananciaTamanoCard(item: item),
                const SizedBox(height: 10),
              ],

            const SizedBox(height: 18),
            const SectionHeader(
              title: 'Comisiones y envíos por vendedor',
              icon: Icons.badge_outlined,
            ),
            const SizedBox(height: 10),

            if (resumen.porVendedor.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Aún no hay comisiones por ventas ni envíos asignados a vendedores.',
                    style: TextStyle(color: Color(0xFF7A6354)),
                  ),
                ),
              )
            else ...[
              for (final item in resumen.porVendedor) ...[
                _ComisionVendedorCard(item: item),
                const SizedBox(height: 10),
              ],
              Card(
                color: AppTheme.softSand,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FinanceRow(
                        label: 'Total comisiones por ventas',
                        value: AppFormatters.currency(resumen.comisionesVentas),
                      ),
                      const SizedBox(height: 4),
                      _FinanceRow(
                        label: 'Total envíos por vendedor',
                        value: AppFormatters.currency(resumen.comisionesEnvios),
                        valueColor: resumen.comisionesEnvios > 0
                            ? AppTheme.statusOnRouteFg
                            : AppTheme.deepCocoa,
                      ),
                      const Divider(height: 14),
                      _FinanceRow(
                        label: 'Total a pagar a vendedores',
                        value:
                            AppFormatters.currency(resumen.comisionesTotales),
                        bold: true,
                        valueColor: AppTheme.primaryGold,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

class _SummaryMetricTile extends StatelessWidget {
  const _SummaryMetricTile({
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
  });

  final String label;
  final String value;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _StockTamanoCard extends StatelessWidget {
  const _StockTamanoCard({
    required this.item,
    required this.onSurtir,
  });

  final ResumenInventarioTamano item;
  final VoidCallback onSurtir;

  @override
  Widget build(BuildContext context) {
    final Color badgeBg;
    final Color badgeFg;
    final String badgeText;

    if (item.enBackorder) {
      badgeBg = const Color(0xFFFEE2E2);
      badgeFg = const Color(0xFFDC2626);
      badgeText = 'Backorder (${item.backorder})';
    } else if (item.disponibles <= 0) {
      badgeBg = AppTheme.statusPreparingBg;
      badgeFg = AppTheme.statusPreparingFg;
      badgeText = 'Sin stock (0)';
    } else if (item.stockBajo) {
      badgeBg = AppTheme.statusPreparingBg;
      badgeFg = AppTheme.statusPreparingFg;
      badgeText = 'Stock bajo (${item.disponibles})';
    } else {
      badgeBg = AppTheme.statusDeliveredBg;
      badgeFg = AppTheme.statusDeliveredFg;
      badgeText = 'Disponible (${item.disponibles})';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.tamano.nombre,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.warmCream,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderWarm),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      label: 'Compradas',
                      value: '${item.compradas}',
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'Vendidas',
                      value: '${item.vendidas}',
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'Costo compra',
                      value: item.costoPromedioCompra > 0
                          ? AppFormatters.currency(item.costoPromedioCompra)
                          : '—',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Venta base: ${AppFormatters.currency(item.tamano.precioBase)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF7A6354),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.costoPromedioCompra > 0)
                        Text(
                          'Ganancia base/pz: ${AppFormatters.currency(item.margenUnitarioEstimado)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: item.margenUnitarioEstimado >= 0
                                ? AppTheme.statusDeliveredFg
                                : const Color(0xFFDC2626),
                          ),
                        ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: onSurtir,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(
                    item.enBackorder ? 'Surtir (+${item.backorder})' : 'Surtir',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BackorderTamanoCard extends StatelessWidget {
  const _BackorderTamanoCard({
    required this.item,
    required this.onSurtir,
  });

  final ResumenInventarioTamano item;
  final VoidCallback onSurtir;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.tamano.nombre,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Faltan ${item.backorder} pz',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.warmCream,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderWarm),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      label: 'Vendidas',
                      value: '${item.vendidas}',
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'Compradas',
                      value: '${item.compradas}',
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'En backorder',
                      value: '${item.backorder}',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.costoPromedioCompra > 0
                            ? 'Costo compra/pz: ${AppFormatters.currency(item.costoPromedioCompra)}'
                            : 'Sin precio de compra definido',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF7A6354),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.inversionEstimadaBackorder > 0)
                        Text(
                          'Inversión est.: ${AppFormatters.currency(item.inversionEstimadaBackorder)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFC2410C),
                          ),
                        ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: onSurtir,
                  icon: const Icon(Icons.add_box_outlined, size: 18),
                  label: Text('Surtir ${item.backorder} pz'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompraCard extends StatelessWidget {
  const _CompraCard({
    required this.compra,
    required this.onEdit,
    required this.onDelete,
  });

  final CompraInventario compra;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: AppTheme.softSand,
                  foregroundColor: AppTheme.primaryGold,
                  child: Text(
                    '+${compra.cantidad}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        compra.tamanoNombre,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${compra.cantidad} pzas × ${AppFormatters.currency(compra.costoUnitario)} c/u',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF7A6354),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          AppFormatters.shortDate(compra.fechaCompra),
                          if (compra.proveedor != null) compra.proveedor!,
                        ].join(' · '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF7A6354),
                        ),
                      ),
                      if (compra.notas != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          compra.notas!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: AppTheme.deepCocoa,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  AppFormatters.currency(compra.costoTotal),
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryGold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Editar'),
                ),
                IconButton(
                  tooltip: 'Eliminar compra',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GananciaTamanoCard extends StatelessWidget {
  const _GananciaTamanoCard({required this.item});

  final ResumenInventarioTamano item;

  @override
  Widget build(BuildContext context) {
    final positiva = item.gananciaVentas >= 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.tamano.nombre,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                ),
                Text(
                  AppFormatters.currency(item.gananciaVentas),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: positiva
                        ? AppTheme.statusDeliveredFg
                        : const Color(0xFFDC2626),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _FinanceRow(
              label: 'Vendidas / Compradas',
              value: '${item.vendidas} / ${item.compradas} pzas',
            ),
            const SizedBox(height: 4),
            _FinanceRow(
              label: 'Ingresos por ventas',
              value: AppFormatters.currency(item.ingresosVentas),
            ),
            const SizedBox(height: 4),
            _FinanceRow(
              label: 'Costo de compra (vendidas)',
              value: AppFormatters.currency(item.costoVendido),
            ),
            if (item.comisionesVendidas > 0) ...[
              const SizedBox(height: 4),
              _FinanceRow(
                label: 'Comisiones vendedores',
                value: AppFormatters.currency(item.comisionesVendidas),
              ),
            ],
            if (item.ingresosVentas > 0) ...[
              const SizedBox(height: 4),
              _FinanceRow(
                label: 'Margen sobre ventas',
                value: '${item.margenPorcentaje.toStringAsFixed(1)}%',
                bold: true,
                valueColor: positiva
                    ? AppTheme.statusDeliveredFg
                    : const Color(0xFFDC2626),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComisionVendedorCard extends StatelessWidget {
  const _ComisionVendedorCard({required this.item});

  final ResumenVendedor item;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppTheme.softSand,
                  foregroundColor: AppTheme.primaryGold,
                  child: Text(
                    item.vendedor.nombre.isNotEmpty
                        ? item.vendedor.nombre.substring(0, 1).toUpperCase()
                        : 'V',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.vendedor.nombre,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      if (!item.vendedor.activo)
                        const Text(
                          'Inactivo',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF7A6354),
                          ),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      AppFormatters.currency(item.totalComision),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryGold,
                      ),
                    ),
                    const Text(
                      'Total a pagar',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF7A6354),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            _FinanceRow(
              label:
                  'Comisión por ventas (${item.totalPedidos} ped. · ${item.totalRoscas} pzas)',
              value: AppFormatters.currency(item.comisionVentas),
              valueColor: item.comisionVentas > 0
                  ? const Color(0xFFB45309)
                  : const Color(0xFF7A6354),
            ),
            const SizedBox(height: 4),
            _FinanceRow(
              label: 'Envíos a domicilio (${item.totalEnvios})',
              value: AppFormatters.currency(item.comisionEnvios),
              valueColor: item.comisionEnvios > 0
                  ? AppTheme.statusOnRouteFg
                  : const Color(0xFF7A6354),
            ),
            if (item.totalVentas > 0) ...[
              const SizedBox(height: 4),
              _FinanceRow(
                label: 'Ventas generadas',
                value: AppFormatters.currency(item.totalVentas),
                valueColor: const Color(0xFF7A6354),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.deepCocoa,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: Color(0xFF7A6354),
          ),
        ),
      ],
    );
  }
}

class _FinanceRow extends StatelessWidget {
  const _FinanceRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: AppTheme.deepCocoa,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 14.5 : 13.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? AppTheme.deepCocoa,
          ),
        ),
      ],
    );
  }
}

class _CompraFormSheet extends StatefulWidget {
  const _CompraFormSheet({
    required this.tamanos,
    required this.resumen,
    this.existing,
    this.preselectedTamano,
    this.initialCantidad,
  });

  final List<TamanoRosca> tamanos;
  final ResumenFinanciero resumen;
  final CompraInventario? existing;
  final TamanoRosca? preselectedTamano;
  final int? initialCantidad;

  @override
  State<_CompraFormSheet> createState() => _CompraFormSheetState();
}

class _CompraFormSheetState extends State<_CompraFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late TamanoRosca _selectedTamano;
  late final TextEditingController _cantidadCtrl;
  late final TextEditingController _notasCtrl;
  late DateTime _fechaCompra;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _selectedTamano = widget.tamanos.firstWhere(
        (t) => t.id == e.tamanoId,
        orElse: () => widget.tamanos.first,
      );
    } else if (widget.preselectedTamano != null) {
      _selectedTamano = widget.tamanos.firstWhere(
        (t) => t.id == widget.preselectedTamano!.id,
        orElse: () => widget.tamanos.first,
      );
    } else {
      _selectedTamano = widget.tamanos.first;
    }

    _cantidadCtrl = TextEditingController(
      text: e != null
          ? '${e.cantidad}'
          : (widget.initialCantidad != null && widget.initialCantidad! > 0
              ? '${widget.initialCantidad}'
              : ''),
    );
    _notasCtrl = TextEditingController(text: e?.notas ?? '');
    _fechaCompra = e?.fechaCompra ?? DateTime.now();
  }

  @override
  void dispose() {
    _cantidadCtrl.dispose();
    _notasCtrl.dispose();
    super.dispose();
  }

  int get _cantidadValor => int.tryParse(_cantidadCtrl.text.trim()) ?? 0;

  double get _costoUnitarioValor {
    if (_selectedTamano.precioCompra > 0) {
      return _selectedTamano.precioCompra;
    }
    if (widget.existing != null &&
        widget.existing!.tamanoId == _selectedTamano.id) {
      return widget.existing!.costoUnitario;
    }
    return 0;
  }

  double get _totalCompra => _cantidadValor * _costoUnitarioValor;

  double get _gananciaUnitariaBase =>
      _selectedTamano.precioBase - _costoUnitarioValor;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaCompra,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
      helpText: 'Fecha de compra',
    );
    if (picked == null) return;
    setState(() {
      _fechaCompra = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _fechaCompra.hour,
        _fechaCompra.minute,
      );
    });
  }

  void _onTamanoChanged(TamanoRosca tamano) {
    setState(() {
      _selectedTamano = tamano;
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final cantidad = int.parse(_cantidadCtrl.text.trim());
    final costoUnitario = _costoUnitarioValor;

    final result = CompraInventario(
      id: widget.existing?.id ?? '',
      tamanoId: _selectedTamano.id,
      tamanoNombre: _selectedTamano.nombre,
      cantidad: cantidad,
      costoUnitario: costoUnitario,
      costoTotal: cantidad * costoUnitario,
      proveedor: CompraInventario.defaultProveedor,
      fechaCompra: _fechaCompra,
      notas: _notasCtrl.text.trim().isEmpty ? null : _notasCtrl.text.trim(),
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEditing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.borderWarm,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isEditing ? 'Editar compra de roscas' : 'Cargar roscas compradas',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.deepCocoa,
                    ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Panadería: ${CompraInventario.defaultProveedor}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryGold,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Tamaño de rosca *',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.tamanos.map((t) {
                  final disp = widget.resumen.disponiblesParaTamano(t.id);
                  return ChoiceChip(
                    selected: _selectedTamano.id == t.id,
                    label: Text('${t.nombre} ($disp)'),
                    onSelected: (_) => _onTamanoChanged(t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _cantidadCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Cantidad comprada *',
                  hintText: 'Ej. 10',
                  prefixIcon: Icon(Icons.numbers),
                ),
                validator: (v) {
                  final parsed = int.tryParse((v ?? '').trim());
                  if (parsed == null || parsed <= 0) {
                    return 'Ingresa una cantidad válida (mín. 1)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(
                  'Fecha de compra: ${AppFormatters.shortDate(_fechaCompra)}',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.softSand,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _FinanceRow(
                      label: 'Precio de compra (${_selectedTamano.nombre})',
                      value: AppFormatters.currency(_costoUnitarioValor),
                    ),
                    const SizedBox(height: 4),
                    _FinanceRow(
                      label: 'Total de esta compra',
                      value: AppFormatters.currency(_totalCompra),
                      bold: true,
                      valueColor: AppTheme.primaryGold,
                    ),
                    const SizedBox(height: 4),
                    _FinanceRow(
                      label: 'Precio venta base',
                      value: AppFormatters.currency(_selectedTamano.precioBase),
                    ),
                    if (_costoUnitarioValor > 0) ...[
                      const SizedBox(height: 4),
                      _FinanceRow(
                        label: 'Ganancia estimada por rosca',
                        value: AppFormatters.currency(_gananciaUnitariaBase),
                        bold: true,
                        valueColor: _gananciaUnitariaBase >= 0
                            ? AppTheme.statusDeliveredFg
                            : const Color(0xFFDC2626),
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Nota: Este tamaño tiene precio de compra en \$0.00. Puedes configurarlo en la pestaña "Tamaños".',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.statusPreparingFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notasCtrl,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notas (opcional)',
                  hintText: 'Ej. Lote de la mañana, pago en efectivo',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  isEditing ? 'Guardar cambios' : 'Registrar compra',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
