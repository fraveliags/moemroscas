import 'package:flutter/material.dart';

import '../models/gasto_insumo.dart';
import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common_widgets.dart';

class GastosInsumosScreen extends StatefulWidget {
  const GastosInsumosScreen({
    super.key,
    required this.repository,
    this.refreshVersion = 0,
    this.onGastosChanged,
    this.embedded = false,
  });

  final RoscaRepository repository;
  final int refreshVersion;
  final VoidCallback? onGastosChanged;
  final bool embedded;

  @override
  State<GastosInsumosScreen> createState() => _GastosInsumosScreenState();
}

class _GastosInsumosScreenState extends State<GastosInsumosScreen> {
  List<GastoInsumo> _gastos = [];
  bool _loading = true;
  String? _error;
  String? _filtroCategoria;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant GastosInsumosScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repository.fetchGastosInsumos();
      if (!mounted) return;
      setState(() {
        _gastos = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar los gastos en insumos: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openForm([GastoInsumo? existing]) async {
    final saved = await showModalBottomSheet<GastoInsumo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _GastoInsumoFormSheet(existing: existing),
    );

    if (saved == null) return;

    try {
      if (existing == null) {
        await widget.repository.createGastoInsumo(saved);
        if (mounted) {
          showAppSnackBar(
            context,
            'Gasto "${saved.concepto}" registrado (${AppFormatters.currency(saved.monto)})',
          );
        }
      } else {
        await widget.repository.updateGastoInsumo(saved);
        if (mounted) {
          showAppSnackBar(context, 'Gasto actualizado');
        }
      }
      widget.onGastosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Error al guardar gasto: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _delete(GastoInsumo item) async {
    final confirmed = await showConfirmDeleteDialog(
      context: context,
      title: 'Eliminar gasto en insumo',
      message:
          '¿Seguro que deseas eliminar "${item.concepto}" (${AppFormatters.currency(item.monto)})?',
    );
    if (!confirmed) return;

    try {
      await widget.repository.deleteGastoInsumo(item.id);
      if (mounted) {
        showAppSnackBar(context, 'Gasto eliminado');
      }
      widget.onGastosChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al eliminar: $e', isError: true);
      }
    }
  }

  List<GastoInsumo> get _filteredGastos {
    if (_filtroCategoria == null) return _gastos;
    return _gastos.where((g) => g.categoria == _filtroCategoria).toList();
  }

  double get _totalGeneral =>
      _gastos.fold<double>(0, (sum, g) => sum + g.monto);

  double get _totalFiltrado =>
      _filteredGastos.fold<double>(0, (sum, g) => sum + g.monto);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('Gastos en Insumos'),
              actions: [
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_gastos_insumos',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo gasto'),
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
    if (_gastos.isEmpty) {
      return EmptyStateView(
        icon: Icons.receipt_long_outlined,
        title: 'Aún no hay gastos en insumos',
        subtitle:
            'Registra tus compras de rellenos, cajas, bolsas, etiquetas y demás insumos para calcular la ganancia real.',
        actionLabel: 'Registrar gasto',
        onAction: () => _openForm(),
      );
    }

    final filtered = _filteredGastos;

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.softSand,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.borderWarm),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.shopping_basket_outlined,
                          color: AppTheme.primaryGold,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _filtroCategoria == null
                                    ? 'Total gastado en insumos'
                                    : 'Gasto en $_filtroCategoria',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF7A6354),
                                ),
                              ),
                              Text(
                                '${filtered.length} registro(s)',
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
                          AppFormatters.currency(
                            _filtroCategoria == null
                                ? _totalGeneral
                                : _totalFiltrado,
                          ),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryGold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          selected: _filtroCategoria == null,
                          label: Text('Todos (${_gastos.length})'),
                          onSelected: (_) =>
                              setState(() => _filtroCategoria = null),
                        ),
                        const SizedBox(width: 8),
                        for (final cat in GastoInsumo.categorias) ...[
                          FilterChip(
                            selected: _filtroCategoria == cat,
                            label: Text(cat),
                            onSelected: (_) => setState(() {
                              _filtroCategoria =
                                  _filtroCategoria == cat ? null : cat;
                            }),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyStateView(
                icon: Icons.filter_alt_off_outlined,
                title: 'Sin gastos en esta categoría',
                subtitle: 'Prueba seleccionando otra categoría o registra un nuevo gasto.',
                actionLabel: 'Ver todos',
                onAction: () => setState(() => _filtroCategoria = null),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  return _GastoCard(
                    gasto: item,
                    onEdit: () => _openForm(item),
                    onDelete: () => _delete(item),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _GastoCard extends StatelessWidget {
  const _GastoCard({
    required this.gasto,
    required this.onEdit,
    required this.onDelete,
  });

  final GastoInsumo gasto;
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
                  child: Icon(
                    GastoInsumo.iconForCategoria(gasto.categoria),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gasto.concepto,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${gasto.categoria} · ${AppFormatters.shortDate(gasto.fechaGasto)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF7A6354),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (gasto.notas != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          gasto.notas!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontStyle: FontStyle.italic,
                            color: AppTheme.deepCocoa,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppFormatters.currency(gasto.monto),
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.statusPreparingFg,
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
                  tooltip: 'Eliminar gasto',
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

class _GastoInsumoFormSheet extends StatefulWidget {
  const _GastoInsumoFormSheet({this.existing});

  final GastoInsumo? existing;

  @override
  State<_GastoInsumoFormSheet> createState() => _GastoInsumoFormSheetState();
}

class _GastoInsumoFormSheetState extends State<_GastoInsumoFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _conceptoCtrl;
  late final TextEditingController _montoCtrl;
  late final TextEditingController _notasCtrl;
  late String _categoria;
  late DateTime _fechaGasto;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _conceptoCtrl = TextEditingController(text: e?.concepto ?? '');
    _montoCtrl = TextEditingController(
      text: e != null ? e.monto.toStringAsFixed(2) : '',
    );
    _notasCtrl = TextEditingController(text: e?.notas ?? '');
    _categoria = e?.categoria ?? GastoInsumo.categorias.first;
    _fechaGasto = e?.fechaGasto ?? DateTime.now();
  }

  @override
  void dispose() {
    _conceptoCtrl.dispose();
    _montoCtrl.dispose();
    _notasCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaGasto,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
      helpText: 'Fecha del gasto',
    );
    if (picked == null) return;
    setState(() {
      _fechaGasto = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _fechaGasto.hour,
        _fechaGasto.minute,
      );
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final monto = double.parse(_montoCtrl.text.trim().replaceAll(',', '.'));
    final result = GastoInsumo(
      id: widget.existing?.id ?? '',
      concepto: _conceptoCtrl.text.trim(),
      categoria: _categoria,
      monto: monto,
      fechaGasto: _fechaGasto,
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
                isEditing ? 'Editar gasto en insumo' : 'Registrar gasto en insumo',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.deepCocoa,
                    ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _conceptoCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Concepto del gasto *',
                  hintText: 'Ej. Nutella 3kg, Cajas medianas, Queso crema',
                  prefixIcon: Icon(Icons.shopping_basket_outlined),
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Ingresa el concepto del gasto'
                    : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'Categoría',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.deepCocoa,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: GastoInsumo.categorias.map((cat) {
                  return ChoiceChip(
                    selected: _categoria == cat,
                    avatar: Icon(GastoInsumo.iconForCategoria(cat), size: 16),
                    label: Text(cat),
                    onSelected: (_) => setState(() => _categoria = cat),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _montoCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monto gastado (MXN) *',
                  hintText: 'Ej. 350.00',
                  prefixIcon: Icon(Icons.attach_money),
                ),
                validator: (v) {
                  final parsed = double.tryParse(
                    (v ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed <= 0) {
                    return 'Ingresa un monto mayor a 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(
                  'Fecha del gasto: ${AppFormatters.shortDate(_fechaGasto)}',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notasCtrl,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notas (opcional)',
                  hintText: 'Ej. Comprado en Costco / tienda de materias primas',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  isEditing ? 'Guardar cambios' : 'Guardar gasto',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
