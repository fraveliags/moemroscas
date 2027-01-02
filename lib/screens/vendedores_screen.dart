import 'package:flutter/material.dart';

import '../models/pedido.dart';
import '../models/vendedor.dart';
import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/admin_pin_lock_view.dart';
import '../widgets/common_widgets.dart';

class VendedoresScreen extends StatefulWidget {
  const VendedoresScreen({
    super.key,
    required this.repository,
    required this.refreshVersion,
    required this.onVendedoresChanged,
    this.isActive = true,
  });

  final RoscaRepository repository;
  final int refreshVersion;
  final VoidCallback onVendedoresChanged;
  final bool isActive;

  @override
  State<VendedoresScreen> createState() => _VendedoresScreenState();
}

class _VendedoresScreenState extends State<VendedoresScreen> {
  List<ResumenVendedor> _resumenes = [];
  bool _loading = true;
  String? _error;
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant VendedoresScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive && _unlocked) {
      setState(() => _unlocked = false);
    }
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _load();
    }
  }

  void _lock() {
    FocusScope.of(context).unfocus();
    setState(() => _unlocked = false);
    showAppSnackBar(context, 'Módulo de Vendedores bloqueado');
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.repository.fetchVendedores(),
        widget.repository.fetchPedidos(),
      ]);
      if (!mounted) return;
      final vendedores = results[0] as List<Vendedor>;
      final pedidos = results[1] as List<Pedido>;
      setState(() {
        _resumenes = ResumenVendedor.calcular(
          vendedores: vendedores,
          pedidos: pedidos,
        );
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar los vendedores: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openForm([Vendedor? existing]) async {
    final saved = await showModalBottomSheet<Vendedor>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _VendedorFormSheet(existing: existing),
    );

    if (saved == null) return;

    try {
      if (existing == null) {
        await widget.repository.createVendedor(saved);
        if (mounted) {
          showAppSnackBar(context, 'Vendedor "${saved.nombre}" registrado');
        }
      } else {
        await widget.repository.updateVendedor(saved);
        if (mounted) {
          showAppSnackBar(context, 'Vendedor "${saved.nombre}" actualizado');
        }
      }
      widget.onVendedoresChanged();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al guardar vendedor: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _toggleActivo(Vendedor item, bool value) async {
    try {
      await widget.repository.updateVendedor(item.copyWith(activo: value));
      widget.onVendedoresChanged();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'No se pudo actualizar el estado: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _delete(Vendedor item) async {
    final confirmed = await showConfirmDeleteDialog(
      context: context,
      title: 'Eliminar vendedor',
      message:
          '¿Seguro que deseas eliminar a "${item.nombre}"? Los pedidos registrados conservarán su nombre y comisión histórica.',
    );
    if (!confirmed) return;

    try {
      await widget.repository.deleteVendedor(item.id);
      if (mounted) {
        showAppSnackBar(context, 'Vendedor "${item.nombre}" eliminado');
      }
      widget.onVendedoresChanged();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al eliminar: $e', isError: true);
      }
    }
  }

  void _openVentasVendedor(ResumenVendedor resumen) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _VendedorVentasSheet(resumen: resumen),
    );
  }

  double get _totalComisiones =>
      _resumenes.fold<double>(0, (sum, r) => sum + r.totalComision);

  double get _totalVentasVendedores =>
      _resumenes.fold<double>(0, (sum, r) => sum + r.totalVentas);

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Vendedores'),
        ),
        body: AdminPinLockView(
          fieldKey: const Key('vendedores_pin_field'),
          subtitle:
              'Ingresa la clave de administrador para consultar y administrar vendedores, ventas y comisiones.',
          buttonLabel: 'Desbloquear Vendedores',
          onUnlocked: () => setState(() => _unlocked = true),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vendedores'),
        actions: [
          IconButton(
            tooltip: 'Bloquear vendedores',
            onPressed: _lock,
            icon: const Icon(Icons.lock_outline_rounded),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_vendedores',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Nuevo vendedor'),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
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
    if (_resumenes.isEmpty) {
      return EmptyStateView(
        icon: Icons.badge_outlined,
        title: 'Aún no hay vendedores registrados',
        subtitle:
            'Da de alta a tus vendedores para asignarles automáticamente sus ventas y comisiones al levantar pedidos.',
        actionLabel: 'Agregar vendedor',
        onAction: () => _openForm(),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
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
                      Icons.payments_outlined,
                      color: AppTheme.primaryGold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Comisiones acumuladas',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF7A6354),
                            ),
                          ),
                          Text(
                            '${_resumenes.length} vendedores · Ventas: ${AppFormatters.currency(_totalVentasVendedores)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppFormatters.currency(_totalComisiones),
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
              itemCount: _resumenes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final resumen = _resumenes[index];
                final item = resumen.vendedor;
                return Opacity(
                  opacity: item.activo ? 1 : 0.62,
                  child: Card(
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
                                  item.nombre.isNotEmpty
                                      ? item.nombre[0].toUpperCase()
                                      : 'V',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.nombre,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.deepCocoa,
                                      ),
                                    ),
                                    if (item.telefono != null) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        item.telefono!,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF7A6354),
                                        ),
                                      ),
                                    ],
                                    if (item.notas != null) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        item.notas!,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontStyle: FontStyle.italic,
                                          color: Color(0xFF7A6354),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.statusDeliveredBg,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  AppFormatters.currency(resumen.totalComision),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.statusDeliveredFg,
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
                                  child: _VendedorStat(
                                    label: 'Pedidos',
                                    value: '${resumen.totalPedidos}',
                                  ),
                                ),
                                Expanded(
                                  child: _VendedorStat(
                                    label: 'Envíos',
                                    value: '${resumen.totalEnvios}',
                                  ),
                                ),
                                Expanded(
                                  child: _VendedorStat(
                                    label: 'Ventas',
                                    value: AppFormatters.currency(
                                      resumen.totalVentas,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (resumen.comisionEnvios > 0 ||
                              resumen.comisionVentas > 0) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Com. ventas: ${AppFormatters.currency(resumen.comisionVentas)} · Com. envíos: ${AppFormatters.currency(resumen.comisionEnvios)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF7A6354),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          const Divider(height: 1),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Switch.adaptive(
                                value: item.activo,
                                onChanged: (v) => _toggleActivo(item, v),
                              ),
                              Expanded(
                                child: Text(
                                  item.activo ? 'Activo' : 'Pausado',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => _openVentasVendedor(resumen),
                                child: const Text('Ver ventas'),
                              ),
                              IconButton(
                                tooltip: 'Editar',
                                onPressed: () => _openForm(item),
                                icon: const Icon(Icons.edit_outlined, size: 20),
                              ),
                              IconButton(
                                tooltip: 'Eliminar',
                                onPressed: () => _delete(item),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Color(0xFFDC2626),
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _VendedorStat extends StatelessWidget {
  const _VendedorStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppTheme.deepCocoa,
            ),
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

class _VendedorFormSheet extends StatefulWidget {
  const _VendedorFormSheet({this.existing});

  final Vendedor? existing;

  @override
  State<_VendedorFormSheet> createState() => _VendedorFormSheetState();
}

class _VendedorFormSheetState extends State<_VendedorFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombreCtrl;
  late final TextEditingController _telefonoCtrl;
  late final TextEditingController _notasCtrl;
  late bool _activo;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nombreCtrl = TextEditingController(text: e?.nombre ?? '');
    _telefonoCtrl = TextEditingController(text: e?.telefono ?? '');
    _notasCtrl = TextEditingController(text: e?.notas ?? '');
    _activo = e?.activo ?? true;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _telefonoCtrl.dispose();
    _notasCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final result = Vendedor(
      id: widget.existing?.id ?? '',
      nombre: _nombreCtrl.text.trim(),
      telefono: _telefonoCtrl.text.trim(),
      notas: _notasCtrl.text.trim(),
      activo: _activo,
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
                isEditing ? 'Editar vendedor' : 'Nuevo vendedor',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.deepCocoa,
                    ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nombreCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del vendedor *',
                  hintText: 'Ej. Ana López',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Ingresa un nombre' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _telefonoCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Teléfono / WhatsApp (opcional)',
                  hintText: 'Ej. 55 1234 5678',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notasCtrl,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notas (opcional)',
                  hintText: 'Ej. Zona, turno o referencias',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activo para asignar ventas'),
                value: _activo,
                onChanged: (v) => setState(() => _activo = v),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(isEditing ? 'Guardar cambios' : 'Crear vendedor'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VendedorVentasSheet extends StatelessWidget {
  const _VendedorVentasSheet({required this.resumen});

  final ResumenVendedor resumen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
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
            Text(
              'Ventas de ${resumen.vendedor.nombre}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.deepCocoa,
                  ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.softSand,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _VendedorStat(
                      label: 'Com. ventas',
                      value: AppFormatters.currency(resumen.comisionVentas),
                    ),
                  ),
                  Expanded(
                    child: _VendedorStat(
                      label: 'Com. envíos',
                      value: AppFormatters.currency(resumen.comisionEnvios),
                    ),
                  ),
                  Expanded(
                    child: _VendedorStat(
                      label: 'Total comisión',
                      value: AppFormatters.currency(resumen.totalComision),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (resumen.pedidos.isEmpty && resumen.envios.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  'Todavía no hay ventas ni envíos asignados a este vendedor.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF7A6354)),
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (resumen.pedidos.isNotEmpty) ...[
                      const Text(
                        'Ventas realizadas',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final p in resumen.pedidos) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${p.folioLabel} · ${p.clienteNombre}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.deepCocoa,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${p.totalRoscas} rosca(s) · ${AppFormatters.shortDate(p.fechaEntrega)}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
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
                                      AppFormatters.currency(p.total),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      'Com: ${AppFormatters.currency(p.comisionTotal)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.statusDeliveredFg,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                    if (resumen.envios.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'Envíos a domicilio (En ruta)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final p in resumen.envios) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${p.folioLabel} · ${p.clienteNombre}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.deepCocoa,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${p.direccionEntrega ?? 'Envío a domicilio'} · ${p.estado.label}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xFF7A6354),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '+${AppFormatters.currency(p.comisionEnvio)}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.statusOnRouteFg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
