import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/tamano_rosca.dart';
import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common_widgets.dart';

class TamanosScreen extends StatefulWidget {
  const TamanosScreen({
    super.key,
    required this.repository,
    this.onCatalogChanged,
    this.embedded = false,
  });

  final RoscaRepository repository;
  final VoidCallback? onCatalogChanged;
  final bool embedded;

  @override
  State<TamanosScreen> createState() => _TamanosScreenState();
}

class _TamanosScreenState extends State<TamanosScreen> {
  List<TamanoRosca> _tamanos = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repository.fetchTamanos();
      if (!mounted) return;
      setState(() {
        _tamanos = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar los tamaños: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openForm([TamanoRosca? existing]) async {
    final saved = await showModalBottomSheet<TamanoRosca>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _TamanoFormSheet(
        existing: existing,
        nextOrder: _tamanos.length + 1,
      ),
    );

    if (saved == null) return;

    try {
      if (existing == null) {
        await widget.repository.createTamano(saved);
        if (mounted) showAppSnackBar(context, 'Tamaño "${saved.nombre}" creado');
      } else {
        await widget.repository.updateTamano(saved);
        if (mounted) {
          showAppSnackBar(context, 'Tamaño "${saved.nombre}" actualizado');
        }
      }
      widget.onCatalogChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al guardar tamaño: $e', isError: true);
      }
    }
  }

  Future<void> _toggleActivo(TamanoRosca item, bool value) async {
    try {
      await widget.repository.updateTamano(item.copyWith(activo: value));
      widget.onCatalogChanged?.call();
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

  Future<void> _delete(TamanoRosca item) async {
    final confirmed = await showConfirmDeleteDialog(
      context: context,
      title: 'Eliminar tamaño',
      message:
          '¿Seguro que deseas eliminar "${item.nombre}"? Los pedidos anteriores conservarán su historial.',
    );
    if (!confirmed) return;

    try {
      await widget.repository.deleteTamano(item.id);
      if (mounted) {
        showAppSnackBar(context, 'Tamaño "${item.nombre}" eliminado');
      }
      widget.onCatalogChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al eliminar: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('Tamaños de Rosca'),
              actions: [
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_tamanos',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo tamaño'),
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
    if (_tamanos.isEmpty) {
      return EmptyStateView(
        icon: Icons.donut_large_outlined,
        title: 'Aún no hay tamaños registrados',
        subtitle:
            'Agrega los tamaños de rosca que vas a vender (Chica, Mediana, Grande, etc.) con su precio base.',
        actionLabel: 'Agregar tamaño',
        onAction: () => _openForm(),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: _tamanos.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = _tamanos[index];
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
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.softSand,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.donut_large,
                            color: AppTheme.primaryGold,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.nombre,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.deepCocoa,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    AppFormatters.currency(item.precioBase),
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primaryGold,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.descripcion != null &&
                                  item.descripcion!.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  item.descripcion!,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF7A6354),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _MiniInfoChip(
                                    icon: Icons.shopping_bag_outlined,
                                    label:
                                        'Compra: ${AppFormatters.currency(item.precioCompra)}',
                                  ),
                                  _MiniInfoChip(
                                    icon: Icons.badge_outlined,
                                    label:
                                        'Comisión: ${AppFormatters.currency(item.comisionVenta)}',
                                  ),
                                  _MiniInfoChip(
                                    icon: Icons.trending_up_outlined,
                                    label:
                                        'Ganancia: ${AppFormatters.currency(item.gananciaBase)}',
                                  ),
                                  _MiniInfoChip(
                                    icon: Icons.people_outline,
                                    label: '${item.porciones} porciones',
                                  ),
                                  _MiniInfoChip(
                                    icon: Icons.child_care_outlined,
                                    label: '${item.cantidadMunecos} muñecos',
                                  ),
                                  if (!item.activo)
                                    const _MiniInfoChip(
                                      icon: Icons.visibility_off_outlined,
                                      label: 'Inactivo',
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Switch.adaptive(
                          value: item.activo,
                          onChanged: (v) => _toggleActivo(item, v),
                        ),
                        Expanded(
                          child: Text(
                            item.activo ? 'Disponible' : 'Pausado',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _openForm(item),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Editar'),
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          onPressed: () => _delete(item),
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
            ),
          );
        },
      ),
    );
  }
}

class _MiniInfoChip extends StatelessWidget {
  const _MiniInfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.softSand,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.deepCocoa),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.deepCocoa,
            ),
          ),
        ],
      ),
    );
  }
}

class _TamanoFormSheet extends StatefulWidget {
  const _TamanoFormSheet({this.existing, required this.nextOrder});

  final TamanoRosca? existing;
  final int nextOrder;

  @override
  State<_TamanoFormSheet> createState() => _TamanoFormSheetState();
}

class _TamanoFormSheetState extends State<_TamanoFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombreCtrl;
  late final TextEditingController _descripcionCtrl;
  late final TextEditingController _precioCtrl;
  late final TextEditingController _precioCompraCtrl;
  late final TextEditingController _comisionCtrl;
  late final TextEditingController _porcionesCtrl;
  late final TextEditingController _munecosCtrl;
  late bool _activo;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nombreCtrl = TextEditingController(text: e?.nombre ?? '');
    _descripcionCtrl = TextEditingController(text: e?.descripcion ?? '');
    _precioCtrl = TextEditingController(
      text: e != null ? e.precioBase.toStringAsFixed(2) : '',
    );
    _precioCompraCtrl = TextEditingController(
      text: e != null ? e.precioCompra.toStringAsFixed(2) : '',
    );
    _comisionCtrl = TextEditingController(
      text: e != null ? e.comisionVenta.toStringAsFixed(2) : '0.00',
    );
    _porcionesCtrl = TextEditingController(
      text: (e?.porciones ?? 8).toString(),
    );
    _munecosCtrl = TextEditingController(
      text: (e?.cantidadMunecos ?? 4).toString(),
    );
    _activo = e?.activo ?? true;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _descripcionCtrl.dispose();
    _precioCtrl.dispose();
    _precioCompraCtrl.dispose();
    _comisionCtrl.dispose();
    _porcionesCtrl.dispose();
    _munecosCtrl.dispose();
    super.dispose();
  }

  double get _precioVentaActual =>
      double.tryParse(_precioCtrl.text.trim().replaceAll(',', '.')) ?? 0;

  double get _precioCompraActual =>
      double.tryParse(_precioCompraCtrl.text.trim().replaceAll(',', '.')) ?? 0;

  double get _comisionActual =>
      double.tryParse(_comisionCtrl.text.trim().replaceAll(',', '.')) ?? 0;

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final precio = double.parse(_precioCtrl.text.trim().replaceAll(',', '.'));
    final precioCompra = _precioCompraCtrl.text.trim().isEmpty
        ? 0.0
        : double.parse(_precioCompraCtrl.text.trim().replaceAll(',', '.'));
    final comisionVenta = _comisionCtrl.text.trim().isEmpty
        ? 0.0
        : double.parse(_comisionCtrl.text.trim().replaceAll(',', '.'));
    final porciones = int.parse(_porcionesCtrl.text.trim());
    final munecos = int.parse(_munecosCtrl.text.trim());

    final result = TamanoRosca(
      id: widget.existing?.id ?? '',
      nombre: _nombreCtrl.text.trim(),
      descripcion: _descripcionCtrl.text.trim(),
      porciones: porciones,
      cantidadMunecos: munecos,
      precioBase: precio,
      precioCompra: precioCompra,
      comisionVenta: comisionVenta,
      activo: _activo,
      orden: widget.existing?.orden ?? widget.nextOrder,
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
                isEditing ? 'Editar tamaño de rosca' : 'Nuevo tamaño de rosca',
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
                  labelText: 'Nombre del tamaño *',
                  hintText: 'Ej. Mediana, Grande, Jumbo',
                  prefixIcon: Icon(Icons.donut_large_outlined),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Ingresa un nombre' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _precioCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Precio base (MXN) *',
                  hintText: 'Precio de venta, ej. 360.00',
                  prefixIcon: Icon(Icons.attach_money),
                ),
                validator: (v) {
                  final parsed = double.tryParse(
                    (v ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed < 0) {
                    return 'Ingresa un precio válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _precioCompraCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Precio de compra (MXN) *',
                  hintText: 'Costo en Panaderia Yolis, ej. 195.00',
                  prefixIcon: Icon(Icons.shopping_bag_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Ingresa el precio de compra';
                  }
                  final parsed = double.tryParse(
                    v.trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed < 0) {
                    return 'Ingresa un costo válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _comisionCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Comisión por venta (MXN) *',
                  hintText: 'Pago al vendedor por cada rosca, ej. 30.00',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) {
                  final parsed = double.tryParse(
                    (v ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed < 0) {
                    return 'Ingresa una comisión válida (0 o mayor)';
                  }
                  return null;
                },
              ),
              if (_precioVentaActual > 0 || _precioCompraActual > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.softSand,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Ganancia venta directa:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.deepCocoa,
                              ),
                            ),
                          ),
                          Text(
                            AppFormatters.currency(
                              _precioVentaActual - _precioCompraActual,
                            ),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color:
                                  (_precioVentaActual - _precioCompraActual) >=
                                          0
                                      ? AppTheme.statusDeliveredFg
                                      : const Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                      if (_comisionActual > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Ganancia neta (con vendedor):',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF7A6354),
                                ),
                              ),
                            ),
                            Text(
                              AppFormatters.currency(
                                _precioVentaActual -
                                    _precioCompraActual -
                                    _comisionActual,
                              ),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: (_precioVentaActual -
                                            _precioCompraActual -
                                            _comisionActual) >=
                                        0
                                    ? AppTheme.statusDeliveredFg
                                    : const Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _porcionesCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Porciones *',
                        prefixIcon: Icon(Icons.people_outline),
                      ),
                      validator: (v) {
                        final parsed = int.tryParse((v ?? '').trim());
                        if (parsed == null || parsed <= 0) {
                          return 'Mín. 1';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _munecosCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Muñecos *',
                        prefixIcon: Icon(Icons.child_care_outlined),
                      ),
                      validator: (v) {
                        final parsed = int.tryParse((v ?? '').trim());
                        if (parsed == null || parsed < 0) {
                          return 'Mín. 0';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descripcionCtrl,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                  hintText: 'Ej. Ideal para reuniones de 10 a 12 personas',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Disponible para pedidos'),
                value: _activo,
                onChanged: (v) => setState(() => _activo = v),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(isEditing ? 'Guardar cambios' : 'Crear tamaño'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
