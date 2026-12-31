import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../models/pedido.dart';
import '../models/vendedor.dart';
import '../services/bluetooth_printer_service.dart';
import '../services/rosca_repository.dart';
import '../services/work_list_printer.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/map_launcher.dart';
import '../widgets/common_widgets.dart';
import '../widgets/pedido_foto_view.dart';
import '../widgets/pedido_map_widget.dart';

class SeguimientoScreen extends StatefulWidget {
  const SeguimientoScreen({
    super.key,
    required this.repository,
    required this.refreshVersion,
    required this.onGoToNuevoPedido,
    this.onPedidosChanged,
  });

  final RoscaRepository repository;
  final int refreshVersion;
  final VoidCallback onGoToNuevoPedido;
  final VoidCallback? onPedidosChanged;

  @override
  State<SeguimientoScreen> createState() => _SeguimientoScreenState();
}

class _SeguimientoScreenState extends State<SeguimientoScreen> {
  List<Pedido> _pedidos = [];
  bool _loading = true;
  String? _error;

  EstadoPedido? _filtroEstado;
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SeguimientoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repository.fetchPedidos();
      if (!mounted) return;
      setState(() {
        _pedidos = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar los pedidos: $e';
        _loading = false;
      });
    }
  }

  Future<void> _cambiarEstado(Pedido pedido, EstadoPedido nuevoEstado) async {
    if (nuevoEstado == EstadoPedido.enRuta) {
      await _openSalirARuta(pedido);
      return;
    }
    if (nuevoEstado == EstadoPedido.entregada) {
      await _openEntregarPedido(pedido);
      return;
    }

    try {
      await widget.repository.updateEstadoPedido(pedido.id, nuevoEstado);
      if (mounted) {
        showAppSnackBar(
          context,
          'Pedido ${pedido.folioLabel} marcado como "${nuevoEstado.label}"',
        );
      }
      widget.onPedidosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al actualizar estado: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _openEntregarPedido(Pedido pedido) async {
    final result = await showModalBottomSheet<
        ({
          MetodoPago? metodoPagoEntrega,
          double montoPagoEntrega,
          MetodoPago? metodoPagoAnticipo,
        })>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _EntregarPedidoSheet(pedido: pedido),
    );

    if (result == null) return;

    try {
      await widget.repository.marcarPedidoEntregado(
        pedidoId: pedido.id,
        montoPagoEntrega: result.montoPagoEntrega,
        metodoPagoEntrega: result.metodoPagoEntrega,
        pagado: true,
        metodoPagoAnticipo: result.metodoPagoAnticipo,
      );
      if (mounted) {
        final metodo = result.metodoPagoEntrega ??
            result.metodoPagoAnticipo ??
            pedido.metodoPagoAnticipo;
        showAppSnackBar(
          context,
          metodo != null
              ? 'Pedido ${pedido.folioLabel} entregado (${metodo.shortLabel})'
              : 'Pedido ${pedido.folioLabel} marcado como "Entregada"',
        );
      }
      widget.onPedidosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al registrar entrega: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _openSalirARuta(Pedido pedido) async {
    if (pedido.tipoEntrega != TipoEntrega.domicilio) {
      showAppSnackBar(
        context,
        'Solo los pedidos con envío a domicilio pueden pasar a "En ruta"',
        isError: true,
      );
      return;
    }

    List<Vendedor> vendedores;
    try {
      vendedores = await widget.repository.fetchVendedores(onlyActive: true);
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'No se pudieron cargar los vendedores: $e',
          isError: true,
        );
      }
      return;
    }

    if (!mounted) return;
    if (vendedores.isEmpty) {
      showAppSnackBar(
        context,
        'Primero registra al menos un vendedor activo en la pestaña "Vendedores"',
        isError: true,
      );
      return;
    }

    final result = await showModalBottomSheet<({Vendedor repartidor, double costoEnvio})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _SalirARutaSheet(
        pedido: pedido,
        vendedores: vendedores,
      ),
    );

    if (result == null) return;

    try {
      final nuevoTotal = pedido.subtotalRoscas + result.costoEnvio;
      final nuevoPagado =
          (pedido.pagado && result.costoEnvio <= pedido.costoEnvio) ||
              pedido.anticipo >= nuevoTotal;

      await widget.repository.marcarPedidoEnRuta(
        pedidoId: pedido.id,
        repartidor: result.repartidor,
        costoEnvio: result.costoEnvio,
        nuevoTotal: nuevoTotal,
        pagado: nuevoPagado,
      );
      if (mounted) {
        showAppSnackBar(
          context,
          'Pedido ${pedido.folioLabel} en ruta con ${result.repartidor.nombre} (+${AppFormatters.currency(result.costoEnvio)} comisión)',
        );
      }
      widget.onPedidosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al enviar a ruta: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _actualizarPago(
    Pedido pedido,
    double anticipo,
    bool pagado,
    MetodoPago? metodoPagoAnticipo,
  ) async {
    try {
      final anticipoFinal = pagado
          ? (pedido.total - pedido.montoPagoEntrega).clamp(0, pedido.total).toDouble()
          : anticipo;
      await widget.repository.updatePagoPedido(
        pedidoId: pedido.id,
        anticipo: anticipoFinal,
        pagado: pagado || (anticipoFinal + pedido.montoPagoEntrega) >= pedido.total,
        metodoPagoAnticipo: anticipoFinal > 0 ? metodoPagoAnticipo : null,
      );
      if (mounted) {
        showAppSnackBar(context, 'Pago de ${pedido.folioLabel} actualizado');
      }
      widget.onPedidosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al actualizar pago: $e', isError: true);
      }
    }
  }

  Future<void> _subirFotoPedido(Pedido pedido, ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final url = await widget.repository.uploadFotoReferencia(
        bytes: bytes,
        fileName: picked.name,
      );
      await widget.repository.updateFotoPedido(
        pedidoId: pedido.id,
        fotoReferenciaUrl: url,
      );
      if (mounted) {
        showAppSnackBar(
          context,
          'Foto de referencia guardada en ${pedido.folioLabel}',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al subir la foto: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _quitarFotoPedido(Pedido pedido) async {
    try {
      await widget.repository.updateFotoPedido(
        pedidoId: pedido.id,
        fotoReferenciaUrl: null,
      );
      if (mounted) {
        showAppSnackBar(context, 'Foto eliminada de ${pedido.folioLabel}');
      }
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al quitar la foto: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _eliminarPedido(Pedido pedido) async {
    final confirmed = await showConfirmDeleteDialog(
      context: context,
      title: 'Eliminar pedido ${pedido.folioLabel}',
      message:
          '¿Seguro que deseas eliminar el pedido de ${pedido.clienteNombre}? Esta acción no se puede deshacer.',
    );
    if (!confirmed) return;

    try {
      await widget.repository.deletePedido(pedido.id);
      if (mounted) {
        showAppSnackBar(context, 'Pedido ${pedido.folioLabel} eliminado');
      }
      widget.onPedidosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al eliminar pedido: $e',
          isError: true,
        );
      }
    }
  }

  void _openImprimirListaTrabajo() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _ImprimirListaTrabajoSheet(pedidos: _pedidos),
    );
  }

  Future<bool> _openBluetoothPickerSheet({
    required AnchoPapelTermico paperWidth,
  }) async {
    final connected = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _BluetoothPrinterPickerSheet(paperWidth: paperWidth),
    );
    return connected ?? false;
  }

  Future<void> _imprimirTicketPedido(Pedido pedido) async {
    final tickets = WorkListPrinter.expandToRoscaTickets([pedido]);
    if (tickets.isEmpty) {
      showAppSnackBar(
        context,
        'Este pedido no tiene roscas para imprimir',
        isError: true,
      );
      return;
    }

    try {
      final width = await BluetoothPrinterService.loadPaperWidth();
      var connected = await BluetoothPrinterService.ensureConnected();
      if (!connected && mounted) {
        connected = await _openBluetoothPickerSheet(paperWidth: width);
      }
      if (!connected) return;

      await BluetoothPrinterService.printTickets(tickets, paperWidth: width);
      if (mounted) {
        showAppSnackBar(
          context,
          'Se imprimieron ${tickets.length} ticket(s) de ${pedido.folioLabel} por Bluetooth',
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'No se pudo imprimir por Bluetooth: $e',
          isError: true,
        );
      }
    }
  }

  void _openDetalle(Pedido pedido) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _PedidoDetailSheet(
        pedido: pedido,
        onEstadoChanged: (nuevoEstado) async {
          Navigator.of(ctx).pop();
          await _cambiarEstado(pedido, nuevoEstado);
        },
        onPagoUpdated: (anticipo, pagado, metodoAnticipo) async {
          Navigator.of(ctx).pop();
          await _actualizarPago(pedido, anticipo, pagado, metodoAnticipo);
        },
        onUploadFoto: (source) async {
          Navigator.of(ctx).pop();
          await _subirFotoPedido(pedido, source);
        },
        onRemoveFoto: () async {
          Navigator.of(ctx).pop();
          await _quitarFotoPedido(pedido);
        },
        onPrintTicket: () async {
          Navigator.of(ctx).pop();
          await _imprimirTicketPedido(pedido);
        },
        onDelete: () async {
          Navigator.of(ctx).pop();
          await _eliminarPedido(pedido);
        },
      ),
    );
  }

  List<Pedido> get _filteredPedidos {
    final q = _searchQuery.trim().toLowerCase();
    return _pedidos.where((p) {
      if (_filtroEstado != null && p.estado != _filtroEstado) {
        return false;
      }
      if (q.isEmpty) return true;
      final inClient = p.clienteNombre.toLowerCase().contains(q);
      final inPhone = (p.clienteTelefono ?? '').toLowerCase().contains(q);
      final inFolio = p.folioLabel.toLowerCase().contains(q);
      final inVendedor = (p.vendedorNombre ?? '').toLowerCase().contains(q);
      final inRepartidor = (p.repartidorNombre ?? '').toLowerCase().contains(q);
      final inItems = p.items.any(
        (i) =>
            i.tamanoNombre.toLowerCase().contains(q) ||
            i.rellenoNombre.toLowerCase().contains(q),
      );
      return inClient ||
          inPhone ||
          inFolio ||
          inVendedor ||
          inRepartidor ||
          inItems;
    }).toList();
  }

  int _countByEstado(EstadoPedido estado) =>
      _pedidos.where((p) => p.estado == estado).length;

  double get _saldoTotalPorCobrar => _pedidos
      .where((p) => p.estado != EstadoPedido.entregada || !p.pagado)
      .fold<double>(0, (sum, p) => sum + p.saldoPendiente);

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredPedidos;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Flexible(
              child: Text(
                'Seguimiento',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.repository.isDemoMode) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.softSand,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppTheme.borderWarm),
                ),
                child: const Text(
                  'Demo local',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryGold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Imprimir lista de trabajo',
            onPressed: _openImprimirListaTrabajo,
            icon: const Icon(Icons.print_outlined),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildBody(filtered),
    );
  }

  Widget _buildBody(List<Pedido> filtered) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyStateView(
        icon: Icons.error_outline,
        title: 'Error de conexión',
        subtitle: _error!,
        actionLabel: 'Reintentar',
        onAction: _load,
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          // Resumen de estados
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _KpiTile(
                          label: 'Espera',
                          count: _countByEstado(EstadoPedido.enEspera),
                          bg: AppTheme.statusWaitingBg,
                          fg: AppTheme.statusWaitingFg,
                          selected: _filtroEstado == EstadoPedido.enEspera,
                          onTap: () => setState(() {
                            _filtroEstado =
                                _filtroEstado == EstadoPedido.enEspera
                                    ? null
                                    : EstadoPedido.enEspera;
                          }),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: _KpiTile(
                          label: 'En prep.',
                          count: _countByEstado(EstadoPedido.enPreparacion),
                          bg: AppTheme.statusPreparingBg,
                          fg: AppTheme.statusPreparingFg,
                          selected: _filtroEstado == EstadoPedido.enPreparacion,
                          onTap: () => setState(() {
                            _filtroEstado =
                                _filtroEstado == EstadoPedido.enPreparacion
                                    ? null
                                    : EstadoPedido.enPreparacion;
                          }),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: _KpiTile(
                          label: 'Prepar.',
                          count: _countByEstado(EstadoPedido.preparada),
                          bg: AppTheme.statusReadyBg,
                          fg: AppTheme.statusReadyFg,
                          selected: _filtroEstado == EstadoPedido.preparada,
                          onTap: () => setState(() {
                            _filtroEstado =
                                _filtroEstado == EstadoPedido.preparada
                                    ? null
                                    : EstadoPedido.preparada;
                          }),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: _KpiTile(
                          label: 'En ruta',
                          count: _countByEstado(EstadoPedido.enRuta),
                          bg: AppTheme.statusOnRouteBg,
                          fg: AppTheme.statusOnRouteFg,
                          selected: _filtroEstado == EstadoPedido.enRuta,
                          onTap: () => setState(() {
                            _filtroEstado =
                                _filtroEstado == EstadoPedido.enRuta
                                    ? null
                                    : EstadoPedido.enRuta;
                          }),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: _KpiTile(
                          label: 'Entreg.',
                          count: _countByEstado(EstadoPedido.entregada),
                          bg: AppTheme.statusDeliveredBg,
                          fg: AppTheme.statusDeliveredFg,
                          selected: _filtroEstado == EstadoPedido.entregada,
                          onTap: () => setState(() {
                            _filtroEstado =
                                _filtroEstado == EstadoPedido.entregada
                                    ? null
                                    : EstadoPedido.entregada;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Buscador y saldo por cobrar
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Buscar por cliente, vendedor, folio o tamaño...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(Icons.clear),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          selected: _filtroEstado == null,
                          label: Text('Todos (${_pedidos.length})'),
                          onSelected: (_) =>
                              setState(() => _filtroEstado = null),
                        ),
                        const SizedBox(width: 8),
                        for (final estado in EstadoPedido.values) ...[
                          FilterChip(
                            selected: _filtroEstado == estado,
                            label: Text(
                              '${estado.label} (${_countByEstado(estado)})',
                            ),
                            onSelected: (_) => setState(() {
                              _filtroEstado =
                                  _filtroEstado == estado ? null : estado;
                            }),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  if (_saldoTotalPorCobrar > 0) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.softSand,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 16,
                            color: AppTheme.primaryGold,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Saldo pendiente por cobrar:',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.deepCocoa,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppFormatters.currency(_saldoTotalPorCobrar),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: _pedidos.isEmpty
                    ? 'Aún no hay pedidos registrados'
                    : 'Sin pedidos con ese filtro',
                subtitle: _pedidos.isEmpty
                    ? 'Levanta tu primer pedido de Rosca de Reyes y dale seguimiento desde aquí.'
                    : 'Prueba cambiando el estado seleccionado o el texto de búsqueda.',
                actionLabel: _pedidos.isEmpty ? 'Nuevo pedido' : 'Ver todos',
                onAction: _pedidos.isEmpty
                    ? widget.onGoToNuevoPedido
                    : () {
                        _searchCtrl.clear();
                        setState(() {
                          _filtroEstado = null;
                          _searchQuery = '';
                        });
                      },
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final pedido = filtered[index];
                  final siguienteEstado =
                      pedido.estado.siguientePara(pedido.tipoEntrega);
                  return _PedidoCard(
                    pedido: pedido,
                    onTapDetalle: () => _openDetalle(pedido),
                    onAdvanceEstado: siguienteEstado != null
                        ? () => _cambiarEstado(pedido, siguienteEstado)
                        : null,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.count,
    required this.bg,
    required this.fg,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color bg;
  final Color fg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? fg : Colors.transparent,
            width: 1.8,
          ),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PedidoCard extends StatelessWidget {
  const _PedidoCard({
    required this.pedido,
    required this.onTapDetalle,
    required this.onAdvanceEstado,
  });

  final Pedido pedido;
  final VoidCallback onTapDetalle;
  final VoidCallback? onAdvanceEstado;

  String _buildPagoStatusText(Pedido p) {
    if (p.pagado || p.saldoPendiente == 0) {
      return 'Pagado completo';
    }
    return 'Saldo pendiente: ${AppFormatters.currency(p.saldoPendiente)}';
  }

  String? _buildMetodosPagoResumen(Pedido p) {
    final parts = <String>[];
    if (p.anticipo > 0 && p.metodoPagoAnticipo != null) {
      parts.add(
        p.montoPagoEntrega > 0
            ? 'Ant: ${p.metodoPagoAnticipo!.shortLabel}'
            : (p.pagado
                ? p.metodoPagoAnticipo!.label
                : 'Ant: ${AppFormatters.currency(p.anticipo)} (${p.metodoPagoAnticipo!.shortLabel})'),
      );
    }
    if (p.montoPagoEntrega > 0 && p.metodoPagoEntrega != null) {
      parts.add('Entrega: ${p.metodoPagoEntrega!.shortLabel}');
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTapDetalle,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera: Folio + Cliente + Estado
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              pedido.folioLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryGold,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                pedido.clienteNombre,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppTheme.deepCocoa,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            _InlineMeta(
                              icon: Icons.schedule_outlined,
                              text: AppFormatters.dateTime(pedido.fechaEntrega),
                            ),
                            _InlineMeta(
                              icon: pedido.tipoEntrega == TipoEntrega.domicilio
                                  ? Icons.delivery_dining_outlined
                                  : Icons.storefront_outlined,
                              text: pedido.tipoEntrega.label,
                            ),
                            if (pedido.vendedorNombre != null)
                              _InlineMeta(
                                icon: Icons.badge_outlined,
                                text: pedido.vendedorNombre!,
                              ),
                            if (pedido.repartidorNombre != null)
                              _InlineMeta(
                                icon: Icons.delivery_dining_outlined,
                                text: 'Ruta: ${pedido.repartidorNombre!}',
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  EstadoBadge(estado: pedido.estado, compact: true),
                ],
              ),

              const SizedBox(height: 10),
              // Lista de roscas
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warmCream,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderWarm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < pedido.items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${pedido.items[i].cantidad}× ',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryGold,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${pedido.items[i].tamanoNombre} · ${pedido.items[i].rellenoNombre}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.deepCocoa,
                                  ),
                                ),
                                if (pedido.items[i].notasItem != null)
                                  Text(
                                    pedido.items[i].notasItem!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                      color: Color(0xFF7A6354),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            AppFormatters.currency(pedido.items[i].subtotal),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (pedido.costoEnvio > 0) ...[
                      const Divider(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Costo de envío',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF7A6354),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            AppFormatters.currency(pedido.costoEnvio),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Accesos rápidos de foto de referencia y ubicación en mapa
              if (pedido.fotoReferenciaUrl != null ||
                  (pedido.tipoEntrega == TipoEntrega.domicilio &&
                      pedido.tieneUbicacionParaMapa)) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (pedido.fotoReferenciaUrl != null)
                      ActionChip(
                        avatar: PedidoFotoView(
                          url: pedido.fotoReferenciaUrl!,
                          width: 22,
                          height: 22,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        label: const Text('Ver foto de rosca'),
                        onPressed: () => showPedidoFotoDialog(
                          context,
                          url: pedido.fotoReferenciaUrl!,
                          title:
                              'Referencia ${pedido.folioLabel} · ${pedido.clienteNombre}',
                        ),
                      ),
                    if (pedido.tipoEntrega == TipoEntrega.domicilio &&
                        pedido.tieneUbicacionParaMapa)
                      ActionChip(
                        avatar: const Icon(
                          Icons.navigation_outlined,
                          size: 16,
                          color: AppTheme.primaryGold,
                        ),
                        label: const Text('Abrir mapa'),
                        onPressed: () => MapLauncher.openLocation(
                          context,
                          ubicacionUrl: pedido.ubicacionUrl,
                          direccionEntrega: pedido.direccionEntrega,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],

              // Pago y botón de siguiente estado
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total: ${AppFormatters.currency(pedido.total)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: AppTheme.deepCocoa,
                          ),
                        ),
                        Text(
                          _buildPagoStatusText(pedido),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: pedido.pagado || pedido.saldoPendiente == 0
                                ? AppTheme.statusDeliveredFg
                                : AppTheme.statusPreparingFg,
                          ),
                        ),
                        if (_buildMetodosPagoResumen(pedido) != null)
                          Text(
                            _buildMetodosPagoResumen(pedido)!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF7A6354),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (onAdvanceEstado != null)
                    FilledButton.icon(
                      onPressed: onAdvanceEstado,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      icon: Icon(
                        pedido.estado.siguientePara(pedido.tipoEntrega) ==
                                EstadoPedido.enRuta
                            ? Icons.delivery_dining_outlined
                            : Icons.arrow_forward,
                        size: 17,
                      ),
                      label: Text(
                        pedido.estado
                            .accionSiguienteLabelPara(pedido.tipoEntrega)!,
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: onTapDetalle,
                      icon: const Icon(Icons.visibility_outlined, size: 17),
                      label: const Text('Ver detalle'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineMeta extends StatelessWidget {
  const _InlineMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xFF7A6354)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF7A6354),
            ),
          ),
        ),
      ],
    );
  }
}

class _PedidoDetailSheet extends StatefulWidget {
  const _PedidoDetailSheet({
    required this.pedido,
    required this.onEstadoChanged,
    required this.onPagoUpdated,
    required this.onUploadFoto,
    required this.onRemoveFoto,
    required this.onPrintTicket,
    required this.onDelete,
  });

  final Pedido pedido;
  final Future<void> Function(EstadoPedido nuevoEstado) onEstadoChanged;
  final Future<void> Function(
    double anticipo,
    bool pagado,
    MetodoPago? metodoPagoAnticipo,
  ) onPagoUpdated;
  final Future<void> Function(ImageSource source) onUploadFoto;
  final Future<void> Function() onRemoveFoto;
  final Future<void> Function() onPrintTicket;
  final Future<void> Function() onDelete;

  @override
  State<_PedidoDetailSheet> createState() => _PedidoDetailSheetState();
}

class _PedidoDetailSheetState extends State<_PedidoDetailSheet> {
  late TextEditingController _anticipoCtrl;
  late bool _pagado;
  late MetodoPago _metodoPagoAnticipo;

  @override
  void initState() {
    super.initState();
    _pagado = widget.pedido.pagado;
    _anticipoCtrl = TextEditingController(
      text: widget.pedido.anticipo.toStringAsFixed(2),
    );
    _metodoPagoAnticipo =
        widget.pedido.metodoPagoAnticipo ?? MetodoPago.efectivo;
  }

  @override
  void dispose() {
    _anticipoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pedido;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
      child: SingleChildScrollView(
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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pedido ${p.folioLabel}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryGold,
                        ),
                      ),
                      Text(
                        p.clienteNombre,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.deepCocoa,
                            ),
                      ),
                    ],
                  ),
                ),
                EstadoBadge(estado: p.estado),
              ],
            ),
            const SizedBox(height: 14),

            // Cambiar estado manualmente a cualquiera de los estados
            const Text(
              'Cambiar estado del pedido',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.deepCocoa,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<EstadoPedido>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                ),
                textStyle: WidgetStatePropertyAll(
                  TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              segments: EstadoPedido.estadosPara(p.tipoEntrega).map((estado) {
                final shortLabel = switch (estado) {
                  EstadoPedido.enEspera => 'Espera',
                  EstadoPedido.enPreparacion => 'Prep.',
                  EstadoPedido.preparada => 'Lista',
                  EstadoPedido.enRuta => 'Ruta',
                  EstadoPedido.entregada => 'Entreg.',
                };
                return ButtonSegment(
                  value: estado,
                  label: Text(
                    shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              selected: {p.estado},
              onSelectionChanged: (selection) {
                final next = selection.first;
                if (next != p.estado) {
                  widget.onEstadoChanged(next);
                }
              },
            ),

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),

            // Info cliente y entrega
            _DetailInfoRow(
              icon: Icons.schedule_outlined,
              label: 'Entrega',
              value: AppFormatters.dateTime(p.fechaEntrega),
            ),
            _DetailInfoRow(
              icon: p.tipoEntrega == TipoEntrega.domicilio
                  ? Icons.delivery_dining_outlined
                  : Icons.storefront_outlined,
              label: 'Modalidad',
              value: p.tipoEntrega.label,
            ),
            if (p.clienteTelefono != null)
              _DetailInfoRow(
                icon: Icons.phone_outlined,
                label: 'Teléfono',
                value: p.clienteTelefono!,
              ),
            if (p.direccionEntrega != null)
              _DetailInfoRow(
                icon: Icons.location_on_outlined,
                label: 'Dirección',
                value: p.direccionEntrega!,
              ),
            if (p.ubicacionUrl != null)
              _DetailInfoRow(
                icon: Icons.map_outlined,
                label: 'Ubicación',
                value: p.ubicacionUrl!,
              ),
            if (p.tipoEntrega == TipoEntrega.domicilio &&
                p.tieneUbicacionParaMapa) ...[
              const SizedBox(height: 6),
              PedidoMapWidget(
                selectedPoint: MapLauncher.tryParseCoordinates(p.ubicacionUrl),
                direccion: p.direccionEntrega,
                ubicacionUrl: p.ubicacionUrl,
                interactive: false,
                height: 160,
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => MapLauncher.openLocation(
                  context,
                  ubicacionUrl: p.ubicacionUrl,
                  direccionEntrega: p.direccionEntrega,
                ),
                icon: const Icon(Icons.navigation_outlined, size: 18),
                label: const Text('Abrir en mapa / Cómo llegar'),
              ),
              const SizedBox(height: 10),
            ],
            if (p.vendedorNombre != null)
              _DetailInfoRow(
                icon: Icons.badge_outlined,
                label: 'Vendedor',
                value:
                    '${p.vendedorNombre!} (Comisión: ${AppFormatters.currency(p.comisionTotal)})',
              ),
            if (p.costoEnvio > 0)
              _DetailInfoRow(
                icon: Icons.delivery_dining_outlined,
                label: 'Costo de envío',
                value: AppFormatters.currency(p.costoEnvio),
              ),
            if (p.repartidorNombre != null)
              _DetailInfoRow(
                icon: Icons.local_shipping_outlined,
                label: 'Repartidor (En ruta)',
                value:
                    '${p.repartidorNombre!} (Comisión envío: ${AppFormatters.currency(p.comisionEnvio)})',
              ),
            if (p.notas != null)
              _DetailInfoRow(
                icon: Icons.notes_outlined,
                label: 'Notas',
                value: p.notas!,
              ),

            const SizedBox(height: 12),
            // Foto de referencia de decoración
            const Text(
              'Foto de referencia de decoración',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.deepCocoa,
              ),
            ),
            const SizedBox(height: 6),
            if (p.fotoReferenciaUrl != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GestureDetector(
                        onTap: () => showPedidoFotoDialog(
                          context,
                          url: p.fotoReferenciaUrl!,
                          title: 'Referencia ${p.folioLabel} · ${p.clienteNombre}',
                        ),
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            PedidoFotoView(
                              url: p.fotoReferenciaUrl!,
                              height: 185,
                              width: double.infinity,
                            ),
                            Container(
                              margin: const EdgeInsets.all(8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.zoom_in,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Ampliar',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  widget.onUploadFoto(ImageSource.gallery),
                              icon: const Icon(
                                Icons.photo_library_outlined,
                                size: 17,
                              ),
                              label: const Text('Cambiar'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFDC2626),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                            ),
                            onPressed: widget.onRemoveFoto,
                            icon: const Icon(Icons.delete_outline, size: 17),
                            label: const Text('Quitar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onUploadFoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: const Text('Subir de galería'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onUploadFoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 17),
                      label: const Text('Tomar foto'),
                    ),
                  ),
                ],
              ),

            const SizedBox(height: 12),
            const Text(
              'Detalle de roscas',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.deepCocoa,
              ),
            ),
            const SizedBox(height: 6),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (int i = 0; i < p.items.length; i++) ...[
                      if (i > 0) const Divider(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p.items[i].cantidad}× ',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryGold,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${p.items[i].tamanoNombre} · ${p.items[i].rellenoNombre}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (p.items[i].notasItem != null)
                                  Text(
                                    'Nota: ${p.items[i].notasItem!}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontStyle: FontStyle.italic,
                                      color: Color(0xFF7A6354),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            AppFormatters.currency(p.items[i].subtotal),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                    if (p.costoEnvio > 0) ...[
                      const Divider(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Costo de envío',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF7A6354),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            AppFormatters.currency(p.costoEnvio),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            // Control de pago
            const Text(
              'Control de pago',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.deepCocoa,
              ),
            ),
            const SizedBox(height: 6),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total del pedido'),
                        Text(
                          AppFormatters.currency(p.total),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    if (p.costoTotal > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Costo / Ganancia',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF7A6354),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${AppFormatters.currency(p.costoTotal)} · ${AppFormatters.currency(p.gananciaEstimada)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.gananciaEstimada >= 0
                                  ? AppTheme.statusDeliveredFg
                                  : const Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ],
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Liquidado / Pagado completo'),
                      value: _pagado,
                      onChanged: (v) => setState(() {
                        _pagado = v;
                        if (v) {
                          _anticipoCtrl.text = p.total.toStringAsFixed(2);
                        }
                      }),
                    ),
                    if (!_pagado)
                      TextField(
                        controller: _anticipoCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Anticipo recibido (MXN)',
                          prefixIcon: Icon(Icons.attach_money),
                        ),
                      ),
                    if (_pagado ||
                        (double.tryParse(
                                  _anticipoCtrl.text.trim().replaceAll(',', '.'),
                                ) ??
                                0) >
                            0) ...[
                      const SizedBox(height: 10),
                      Text(
                        _pagado
                            ? 'Método de pago (anticipo / inicial)'
                            : 'Método de pago del anticipo',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SegmentedButton<MetodoPago>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: MetodoPago.efectivo,
                            icon: Icon(Icons.payments_outlined, size: 16),
                            label: Text('Efectivo'),
                          ),
                          ButtonSegment(
                            value: MetodoPago.transferencia,
                            icon: Icon(Icons.account_balance_outlined, size: 16),
                            label: Text('Transferencia'),
                          ),
                        ],
                        selected: {_metodoPagoAnticipo},
                        onSelectionChanged: (set) =>
                            setState(() => _metodoPagoAnticipo = set.first),
                      ),
                    ],
                    if (p.montoPagoEntrega > 0 &&
                        p.metodoPagoEntrega != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.statusDeliveredBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              p.metodoPagoEntrega!.icon,
                              size: 16,
                              color: AppTheme.statusDeliveredFg,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pago en entrega: ${AppFormatters.currency(p.montoPagoEntrega)} (${p.metodoPagoEntrega!.label})',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.statusDeliveredFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        final parsed = double.tryParse(
                              _anticipoCtrl.text.trim().replaceAll(',', '.'),
                            ) ??
                            p.anticipo;
                        final anticipoClamped =
                            parsed.clamp(0, p.total).toDouble();
                        widget.onPagoUpdated(
                          anticipoClamped,
                          _pagado,
                          (_pagado || anticipoClamped > 0)
                              ? _metodoPagoAnticipo
                              : null,
                        );
                      },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Guardar pago'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: widget.onPrintTicket,
              icon: const Icon(Icons.bluetooth_outlined),
              label: const Text('Imprimir ticket(s) Bluetooth'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
                side: const BorderSide(color: Color(0xFFFCA5A5)),
              ),
              onPressed: widget.onDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar pedido'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.primaryGold),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.deepCocoa,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: AppTheme.deepCocoa),
            ),
          ),
        ],
      ),
    );
  }
}

class _SalirARutaSheet extends StatefulWidget {
  const _SalirARutaSheet({
    required this.pedido,
    required this.vendedores,
  });

  final Pedido pedido;
  final List<Vendedor> vendedores;

  @override
  State<_SalirARutaSheet> createState() => _SalirARutaSheetState();
}

class _SalirARutaSheetState extends State<_SalirARutaSheet> {
  final _formKey = GlobalKey<FormState>();
  late Vendedor _selectedRepartidor;
  late final TextEditingController _costoEnvioCtrl;

  @override
  void initState() {
    super.initState();
    final preferredId = widget.pedido.repartidorId ?? widget.pedido.vendedorId;
    _selectedRepartidor = widget.vendedores.firstWhere(
      (v) => v.id == preferredId,
      orElse: () => widget.vendedores.first,
    );
    _costoEnvioCtrl = TextEditingController(
      text: widget.pedido.costoEnvio.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _costoEnvioCtrl.dispose();
    super.dispose();
  }

  double get _costoEnvioActual =>
      double.tryParse(_costoEnvioCtrl.text.trim().replaceAll(',', '.')) ?? 0;

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final costo =
        double.tryParse(_costoEnvioCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    Navigator.of(context).pop((
      repartidor: _selectedRepartidor,
      costoEnvio: costo,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final p = widget.pedido;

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
                'Salir a ruta · ${p.folioLabel}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepCocoa,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                '${p.clienteNombre}${p.direccionEntrega != null ? ' · ${p.direccionEntrega}' : ''}',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF7A6354),
                ),
              ),
              if (p.tieneUbicacionParaMapa) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => MapLauncher.openLocation(
                      context,
                      ubicacionUrl: p.ubicacionUrl,
                      direccionEntrega: p.direccionEntrega,
                    ),
                    icon: const Icon(Icons.navigation_outlined, size: 17),
                    label: const Text('Abrir ubicación en mapa'),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Vendedor que lleva el pedido *',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.vendedores.map((v) {
                  return ChoiceChip(
                    selected: _selectedRepartidor.id == v.id,
                    avatar: const Icon(Icons.delivery_dining_outlined, size: 16),
                    label: Text(v.nombre),
                    onSelected: (_) =>
                        setState(() => _selectedRepartidor = v),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _costoEnvioCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Costo de envío (MXN) *',
                  hintText: 'Ej. 50.00',
                  prefixIcon: Icon(Icons.delivery_dining_outlined),
                ),
                validator: (v) {
                  final parsed = double.tryParse(
                    (v ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed < 0) {
                    return 'Ingresa un costo de envío válido (0 o mayor)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.statusOnRouteBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.payments_outlined,
                      size: 18,
                      color: AppTheme.statusOnRouteFg,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Se sumarán ${AppFormatters.currency(_costoEnvioActual)} completos a la comisión de ${_selectedRepartidor.nombre}.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.statusOnRouteFg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.delivery_dining_outlined),
                label: const Text('Confirmar salida a ruta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntregarPedidoSheet extends StatefulWidget {
  const _EntregarPedidoSheet({required this.pedido});

  final Pedido pedido;

  @override
  State<_EntregarPedidoSheet> createState() => _EntregarPedidoSheetState();
}

class _EntregarPedidoSheetState extends State<_EntregarPedidoSheet> {
  late MetodoPago _metodoSeleccionado;

  bool get _tieneSaldoPendiente => widget.pedido.saldoPendiente > 0;
  bool get _faltaMetodoPagoInicial =>
      !_tieneSaldoPendiente &&
      widget.pedido.metodoPagoAnticipo == null &&
      widget.pedido.metodoPagoEntrega == null;

  @override
  void initState() {
    super.initState();
    _metodoSeleccionado = widget.pedido.metodoPagoEntrega ??
        widget.pedido.metodoPagoAnticipo ??
        MetodoPago.efectivo;
  }

  void _confirm() {
    final p = widget.pedido;
    if (_tieneSaldoPendiente) {
      Navigator.of(context).pop((
        metodoPagoEntrega: _metodoSeleccionado,
        montoPagoEntrega: p.saldoPendiente,
        metodoPagoAnticipo: p.metodoPagoAnticipo,
      ));
    } else {
      Navigator.of(context).pop((
        metodoPagoEntrega: p.metodoPagoEntrega,
        montoPagoEntrega: p.montoPagoEntrega,
        metodoPagoAnticipo:
            _faltaMetodoPagoInicial ? _metodoSeleccionado : p.metodoPagoAnticipo,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final p = widget.pedido;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
      child: SingleChildScrollView(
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
              'Entregar pedido ${p.folioLabel}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.deepCocoa,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              p.clienteNombre,
              style: const TextStyle(
                fontSize: 13.5,
                color: Color(0xFF7A6354),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.softSand,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total del pedido'),
                      Text(
                        AppFormatters.currency(p.total),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  if (p.anticipo > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.metodoPagoAnticipo != null
                                ? 'Anticipo (${p.metodoPagoAnticipo!.shortLabel})'
                                : 'Anticipo previo',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          AppFormatters.currency(p.anticipo),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _tieneSaldoPendiente
                              ? 'Saldo a cobrar en entrega'
                              : 'Estado de pago',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        _tieneSaldoPendiente
                            ? AppFormatters.currency(p.saldoPendiente)
                            : 'Liquidado',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: _tieneSaldoPendiente
                              ? AppTheme.statusPreparingFg
                              : AppTheme.statusDeliveredFg,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_tieneSaldoPendiente || _faltaMetodoPagoInicial) ...[
              Text(
                _tieneSaldoPendiente
                    ? '¿Cómo pagó el cliente al recibir? *'
                    : 'Define cómo se realizó el pago *',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<MetodoPago>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: MetodoPago.efectivo,
                    icon: Icon(Icons.payments_outlined, size: 18),
                    label: Text('Efectivo'),
                  ),
                  ButtonSegment(
                    value: MetodoPago.transferencia,
                    icon: Icon(Icons.account_balance_outlined, size: 18),
                    label: Text('Transferencia'),
                  ),
                ],
                selected: {_metodoSeleccionado},
                onSelectionChanged: (set) =>
                    setState(() => _metodoSeleccionado = set.first),
              ),
              const SizedBox(height: 16),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.statusDeliveredBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      (p.metodoPagoAnticipo ?? MetodoPago.efectivo).icon,
                      size: 18,
                      color: AppTheme.statusDeliveredFg,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Pagado previamente con ${(p.metodoPagoAnticipo ?? MetodoPago.efectivo).label}.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.statusDeliveredFg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            FilledButton.icon(
              onPressed: _confirm,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(
                _tieneSaldoPendiente
                    ? 'Confirmar entrega (${_metodoSeleccionado.shortLabel})'
                    : 'Confirmar entrega',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImprimirListaTrabajoSheet extends StatefulWidget {
  const _ImprimirListaTrabajoSheet({required this.pedidos});

  final List<Pedido> pedidos;

  @override
  State<_ImprimirListaTrabajoSheet> createState() =>
      _ImprimirListaTrabajoSheetState();
}

class _ImprimirListaTrabajoSheetState
    extends State<_ImprimirListaTrabajoSheet> {
  DateTime? _fechaFiltro;
  TimeOfDay _horaInicio = const TimeOfDay(hour: 0, minute: 0);
  TimeOfDay _horaFin = const TimeOfDay(hour: 23, minute: 59);
  bool _soloPendientes = true;
  AnchoPapelTermico _anchoPapel = AnchoPapelTermico.mm58;
  SavedBluetoothPrinter? _savedPrinter;
  bool _btConnected = false;
  bool _printing = false;
  final Set<String> _deselectedTicketKeys = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final hasToday = widget.pedidos.any((p) {
      final d = p.fechaEntrega.toLocal();
      return d.year == today.year &&
          d.month == today.month &&
          d.day == today.day;
    });
    _fechaFiltro = hasToday ? today : null;
    _loadPrinterState();
  }

  Future<void> _loadPrinterState() async {
    try {
      final saved = await BluetoothPrinterService.loadSavedPrinter();
      final connected = await BluetoothPrinterService.isConnected();
      if (!mounted) return;
      setState(() {
        _savedPrinter = saved;
        if (saved != null) {
          _anchoPapel = saved.paperWidth;
        }
        _btConnected = connected;
      });
    } catch (_) {
      // En entornos sin plugin Bluetooth (p. ej. pruebas), continuar sin bloquear
    }
  }

  Future<bool> _openPrinterPicker() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _BluetoothPrinterPickerSheet(paperWidth: _anchoPapel),
    );
    await _loadPrinterState();
    return result ?? false;
  }

  List<Pedido> get _filteredPedidos => WorkListPrinter.filterPedidos(
        pedidos: widget.pedidos,
        fechaEntrega: _fechaFiltro,
        horaInicio: _horaInicio,
        horaFin: _horaFin,
        soloPendientes: _soloPendientes,
      );

  List<RoscaTrabajoTicket> get _tickets =>
      WorkListPrinter.expandToRoscaTickets(_filteredPedidos);

  List<RoscaTrabajoTicket> get _selectedTickets => _tickets
      .where((t) => !_deselectedTicketKeys.contains(t.ticketKey))
      .toList();

  void _toggleTicketSelection(RoscaTrabajoTicket ticket) {
    setState(() {
      if (_deselectedTicketKeys.contains(ticket.ticketKey)) {
        _deselectedTicketKeys.remove(ticket.ticketKey);
      } else {
        _deselectedTicketKeys.add(ticket.ticketKey);
      }
    });
  }

  void _selectAllVisible(List<RoscaTrabajoTicket> visible) {
    setState(() {
      for (final t in visible) {
        _deselectedTicketKeys.remove(t.ticketKey);
      }
    });
  }

  void _deselectAllVisible(List<RoscaTrabajoTicket> visible) {
    setState(() {
      for (final t in visible) {
        _deselectedTicketKeys.add(t.ticketKey);
      }
    });
  }

  Future<void> _pickFecha() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaFiltro ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      helpText: 'Día de entrega a imprimir',
    );
    if (picked == null) return;
    setState(() {
      _fechaFiltro = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _pickHoraInicio() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _horaInicio,
      helpText: 'Hora inicial de entrega',
    );
    if (picked == null) return;
    setState(() => _horaInicio = picked);
  }

  Future<void> _pickHoraFin() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _horaFin,
      helpText: 'Hora final de entrega',
    );
    if (picked == null) return;
    setState(() => _horaFin = picked);
  }

  Future<void> _executeBluetoothPrint() async {
    final tickets = _selectedTickets;
    if (tickets.isEmpty) {
      showAppSnackBar(
        context,
        'Selecciona al menos una rosca para imprimir',
        isError: true,
      );
      return;
    }

    setState(() => _printing = true);
    try {
      var connected = await BluetoothPrinterService.ensureConnected();
      if (!connected && mounted) {
        setState(() => _printing = false);
        connected = await _openPrinterPicker();
        if (!connected || !mounted) return;
        setState(() => _printing = true);
      }

      await BluetoothPrinterService.printTickets(
        tickets,
        paperWidth: _anchoPapel,
      );
      if (mounted) {
        setState(() => _btConnected = true);
        showAppSnackBar(
          context,
          'Se enviaron ${tickets.length} ticket(s) a la impresora Bluetooth',
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al imprimir por Bluetooth: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _executeSharePdf() async {
    final tickets = _selectedTickets;
    if (tickets.isEmpty) {
      showAppSnackBar(
        context,
        'Selecciona al menos una rosca para generar el PDF',
        isError: true,
      );
      return;
    }

    setState(() => _printing = true);
    try {
      await WorkListPrinter.shareTickets(
        tickets: tickets,
        formato: FormatoImpresion.ticket80mm,
        horaInicio: _horaInicio,
        horaFin: _horaFin,
        fechaFiltro: _fechaFiltro,
      );
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al generar PDF: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  bool _isSameDay(DateTime? a, DateTime b) {
    if (a == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    final tickets = _tickets;
    final selectedTickets = _selectedTickets;
    final selectedPedidoCount =
        selectedTickets.map((t) => t.pedidoId).toSet().length;
    final allSelected =
        tickets.isNotEmpty && selectedTickets.length == tickets.length;
    final countsByTamano = WorkListPrinter.countByTamano(selectedTickets);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: SingleChildScrollView(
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
                'Imprimir lista de trabajo',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.deepCocoa,
                    ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Imprime en tu impresora térmica Bluetooth un ticket por cada rosca en el horario elegido.',
                style: TextStyle(fontSize: 13, color: Color(0xFF7A6354)),
              ),
              const SizedBox(height: 12),

              // 0. Tarjeta de conexión Bluetooth
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _btConnected
                      ? AppTheme.statusDeliveredBg
                      : AppTheme.softSand,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _btConnected
                        ? AppTheme.statusDeliveredFg
                        : AppTheme.borderWarm,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _btConnected
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth,
                      color: _btConnected
                          ? AppTheme.statusDeliveredFg
                          : AppTheme.primaryGold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _savedPrinter?.name ?? 'Impresora Bluetooth',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                          Text(
                            _btConnected
                                ? 'Conectada (${_anchoPapel.label})'
                                : (_savedPrinter != null
                                    ? 'Guardada · se conectará al imprimir'
                                    : 'Sin impresora seleccionada'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _btConnected
                                  ? AppTheme.statusDeliveredFg
                                  : const Color(0xFF7A6354),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: _printing ? null : _openPrinterPicker,
                      child: Text(
                        _savedPrinter != null ? 'Cambiar' : 'Conectar',
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Ancho del papel térmico (58 mm / 80 mm)
              const Text(
                'Ancho de papel térmico',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<AnchoPapelTermico>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: AnchoPapelTermico.mm58,
                    icon: Icon(Icons.receipt_outlined, size: 17),
                    label: Text('58 mm'),
                  ),
                  ButtonSegment(
                    value: AnchoPapelTermico.mm80,
                    icon: Icon(Icons.receipt_long_outlined, size: 17),
                    label: Text('80 mm'),
                  ),
                ],
                selected: {_anchoPapel},
                onSelectionChanged: (set) {
                  final next = set.first;
                  setState(() => _anchoPapel = next);
                  BluetoothPrinterService.savePaperWidth(next);
                },
              ),

              const SizedBox(height: 14),

              // 1. Día de entrega
              const Text(
                'Día de entrega',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    selected: _isSameDay(_fechaFiltro, today),
                    label: const Text('Hoy'),
                    onSelected: (_) => setState(() => _fechaFiltro = today),
                  ),
                  ChoiceChip(
                    selected: _isSameDay(_fechaFiltro, tomorrow),
                    label: const Text('Mañana'),
                    onSelected: (_) => setState(() => _fechaFiltro = tomorrow),
                  ),
                  ChoiceChip(
                    selected: _fechaFiltro == null,
                    label: const Text('Todos los días'),
                    onSelected: (_) => setState(() => _fechaFiltro = null),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_today_outlined, size: 15),
                    label: Text(
                      _fechaFiltro != null
                          ? AppFormatters.shortDate(_fechaFiltro!)
                          : 'Elegir día',
                    ),
                    onPressed: _pickFecha,
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // 2. Rango de horario de entrega (Hora inicial - Hora final)
              const Text(
                'Rango de horario de entrega',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickHoraInicio,
                      icon: const Icon(Icons.schedule_outlined, size: 17),
                      label: Text(
                        'Inicio: ${WorkListPrinter.formatTimeOfDay(_horaInicio)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickHoraFin,
                      icon: const Icon(Icons.schedule, size: 17),
                      label: Text(
                        'Fin: ${WorkListPrinter.formatTimeOfDay(_horaFin)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('Todo el día'),
                    onPressed: () => setState(() {
                      _horaInicio = const TimeOfDay(hour: 0, minute: 0);
                      _horaFin = const TimeOfDay(hour: 23, minute: 59);
                    }),
                  ),
                  ActionChip(
                    label: const Text('8:00 AM - 2:00 PM'),
                    onPressed: () => setState(() {
                      _horaInicio = const TimeOfDay(hour: 8, minute: 0);
                      _horaFin = const TimeOfDay(hour: 14, minute: 0);
                    }),
                  ),
                  ActionChip(
                    label: const Text('2:00 PM - 9:00 PM'),
                    onPressed: () => setState(() {
                      _horaInicio = const TimeOfDay(hour: 14, minute: 0);
                      _horaFin = const TimeOfDay(hour: 21, minute: 0);
                    }),
                  ),
                ],
              ),

              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Solo pendientes (excluir entregadas)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                value: _soloPendientes,
                onChanged: (v) => setState(() => _soloPendientes = v),
              ),

              const SizedBox(height: 10),
              // Resumen en vivo y selección con checkbox de roscas a imprimir
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.softSand,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderWarm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.bakery_dining_outlined,
                          size: 18,
                          color: AppTheme.primaryGold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$selectedPedidoCount pedido(s) · ${selectedTickets.length} rosca(s) a imprimir',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                        ),
                        if (tickets.isNotEmpty)
                          TextButton(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => allSelected
                                ? _deselectAllVisible(tickets)
                                : _selectAllVisible(tickets),
                            child: Text(
                              allSelected ? 'Ninguno' : 'Todos',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (countsByTamano.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        countsByTamano.entries
                            .map((e) => '${e.key}: ${e.value}')
                            .join('  ·  '),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryGold,
                        ),
                      ),
                    ],
                    if (tickets.isNotEmpty) ...[
                      const Divider(height: 14),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 230),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: tickets.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            color: AppTheme.borderWarm,
                          ),
                          itemBuilder: (context, index) {
                            final t = tickets[index];
                            final checked = !_deselectedTicketKeys
                                .contains(t.ticketKey);
                            final hasQr = t.googleMapsQrUrl != null;
                            return InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _toggleTicketSelection(t),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Checkbox(
                                      value: checked,
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      activeColor: AppTheme.primaryGold,
                                      onChanged: (_) =>
                                          _toggleTicketSelection(t),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${t.folioLabel} (${t.indiceEnPedido}/${t.totalEnPedido}) · ${t.tamanoNombre} ${t.rellenoNombre}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: checked
                                                  ? AppTheme.deepCocoa
                                                  : const Color(0xFF9C897B),
                                              decoration: checked
                                                  ? null
                                                  : TextDecoration.lineThrough,
                                            ),
                                          ),
                                          Text(
                                            '${AppFormatters.time12h(t.fechaEntrega)} · ${t.clienteNombre}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: checked
                                                  ? const Color(0xFF7A6354)
                                                  : const Color(0xFFB5A497),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (hasQr)
                                      Tooltip(
                                        message: 'Incluye QR de Google Maps',
                                        child: Container(
                                          margin: const EdgeInsets.only(
                                            left: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: AppTheme.borderWarm,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.qr_code_2,
                                                size: 13,
                                                color: AppTheme.primaryGold,
                                              ),
                                              SizedBox(width: 2),
                                              Text(
                                                'QR',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.deepCocoa,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _printing || selectedTickets.isEmpty
                          ? null
                          : _executeSharePdf,
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('PDF'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _printing || selectedTickets.isEmpty
                          ? null
                          : _executeBluetoothPrint,
                      icon: _printing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.print_outlined, size: 18),
                      label: Text('Imprimir (${selectedTickets.length})'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BluetoothPrinterPickerSheet extends StatefulWidget {
  const _BluetoothPrinterPickerSheet({required this.paperWidth});

  final AnchoPapelTermico paperWidth;

  @override
  State<_BluetoothPrinterPickerSheet> createState() =>
      _BluetoothPrinterPickerSheetState();
}

class _BluetoothPrinterPickerSheetState
    extends State<_BluetoothPrinterPickerSheet> {
  List<BluetoothInfo> _devices = [];
  SavedBluetoothPrinter? _saved;
  bool _loading = true;
  bool _busy = false;
  bool _connected = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scanDevices();
  }

  Future<void> _scanDevices() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saved = await BluetoothPrinterService.loadSavedPrinter();
      final connected = await BluetoothPrinterService.isConnected();
      final devices = await BluetoothPrinterService.getPairedDevices();
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _connected = connected;
        _devices = devices;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Bad state: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _connectTo(BluetoothInfo device) async {
    setState(() => _busy = true);
    try {
      final ok = await BluetoothPrinterService.connect(
        macAddress: device.macAdress,
        name: device.name.isEmpty ? 'Impresora Bluetooth' : device.name,
        paperWidth: widget.paperWidth,
      );
      if (!mounted) return;
      if (ok) {
        final saved = await BluetoothPrinterService.loadSavedPrinter();
        if (!mounted) return;
        setState(() {
          _saved = saved;
          _connected = true;
          _busy = false;
        });
        showAppSnackBar(
          context,
          'Conectada a ${device.name.isEmpty ? device.macAdress : device.name}',
        );
      } else {
        setState(() => _busy = false);
        showAppSnackBar(
          context,
          'No se pudo conectar. Verifica que la impresora esté encendida.',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppSnackBar(
        context,
        'Error al conectar: $e',
        isError: true,
      );
    }
  }

  Future<void> _disconnect() async {
    setState(() => _busy = true);
    await BluetoothPrinterService.disconnect();
    if (!mounted) return;
    setState(() {
      _connected = false;
      _busy = false;
    });
  }

  Future<void> _printTest() async {
    setState(() => _busy = true);
    try {
      await BluetoothPrinterService.printTest(paperWidth: widget.paperWidth);
      if (mounted) {
        showAppSnackBar(context, 'Ticket de prueba enviado a la impresora');
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al imprimir prueba: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Impresora Bluetooth',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.deepCocoa,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: 'Buscar de nuevo',
                  onPressed: _loading || _busy ? null : _scanDevices,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const Text(
              'Vincula primero tu impresora térmica en Ajustes > Bluetooth del teléfono y selecciónala aquí.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF7A6354)),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _scanDevices,
                      icon: const Icon(Icons.refresh, size: 17),
                      label: const Text('Reintentar'),
                    ),
                  ],
                ),
              )
            else if (_devices.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No se encontraron dispositivos Bluetooth vinculados.\nVe a Ajustes > Bluetooth de tu dispositivo y vincula tu impresora térmica.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF7A6354), fontSize: 13),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _devices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final d = _devices[index];
                    final isCurrent =
                        _connected && _saved?.macAddress == d.macAdress;
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isCurrent
                              ? AppTheme.statusDeliveredBg
                              : AppTheme.softSand,
                          foregroundColor: isCurrent
                              ? AppTheme.statusDeliveredFg
                              : AppTheme.primaryGold,
                          child: Icon(
                            isCurrent
                                ? Icons.bluetooth_connected
                                : Icons.print_outlined,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          d.name.isEmpty ? 'Dispositivo sin nombre' : d.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          d.macAdress,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: isCurrent
                            ? TextButton(
                                onPressed: _busy ? null : _disconnect,
                                child: const Text('Desconectar'),
                              )
                            : FilledButton.tonal(
                                onPressed: _busy ? null : () => _connectTo(d),
                                child: const Text('Conectar'),
                              ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            if (_connected) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _printTest,
                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                      label: const Text('Probar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed:
                          _busy ? null : () => Navigator.of(context).pop(true),
                      icon: const Icon(Icons.check),
                      label: const Text('Usar esta impresora'),
                    ),
                  ),
                ],
              ),
            ] else
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cerrar'),
              ),
          ],
        ),
      ),
    );
  }
}
