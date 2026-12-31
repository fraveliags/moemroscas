import 'package:flutter/material.dart';

import '../models/tipo_relleno.dart';
import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common_widgets.dart';

class RellenosScreen extends StatefulWidget {
  const RellenosScreen({
    super.key,
    required this.repository,
    this.onCatalogChanged,
    this.embedded = false,
  });

  final RoscaRepository repository;
  final VoidCallback? onCatalogChanged;
  final bool embedded;

  @override
  State<RellenosScreen> createState() => _RellenosScreenState();
}

class _RellenosScreenState extends State<RellenosScreen> {
  List<TipoRelleno> _rellenos = [];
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
      final data = await widget.repository.fetchRellenos();
      if (!mounted) return;
      setState(() {
        _rellenos = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar los rellenos: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openForm([TipoRelleno? existing]) async {
    final saved = await showModalBottomSheet<TipoRelleno>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.warmCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _RellenoFormSheet(existing: existing),
    );

    if (saved == null) return;

    try {
      if (existing == null) {
        await widget.repository.createRelleno(saved);
        if (mounted) {
          showAppSnackBar(context, 'Relleno "${saved.nombre}" creado');
        }
      } else {
        await widget.repository.updateRelleno(saved);
        if (mounted) {
          showAppSnackBar(context, 'Relleno "${saved.nombre}" actualizado');
        }
      }
      widget.onCatalogChanged?.call();
      await _load();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al guardar relleno: $e', isError: true);
      }
    }
  }

  Future<void> _toggleActivo(TipoRelleno item, bool value) async {
    try {
      await widget.repository.updateRelleno(item.copyWith(activo: value));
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

  Future<void> _delete(TipoRelleno item) async {
    final confirmed = await showConfirmDeleteDialog(
      context: context,
      title: 'Eliminar relleno',
      message:
          '¿Seguro que deseas eliminar "${item.nombre}"? Los pedidos anteriores conservarán su historial.',
    );
    if (!confirmed) return;

    try {
      await widget.repository.deleteRelleno(item.id);
      if (mounted) {
        showAppSnackBar(context, 'Relleno "${item.nombre}" eliminado');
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
              title: const Text('Tipos de Relleno'),
              actions: [
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_rellenos',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo relleno'),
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
    if (_rellenos.isEmpty) {
      return EmptyStateView(
        icon: Icons.cake_outlined,
        title: 'Aún no hay tipos de relleno',
        subtitle:
            'Da de alta los rellenos disponibles (Nutella, Queso crema, Cajeta, Sin relleno, etc.) y su costo adicional.',
        actionLabel: 'Agregar relleno',
        onAction: () => _openForm(),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: _rellenos.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = _rellenos[index];
          final priceLabel = item.precioExtra == 0
              ? 'Sin costo extra'
              : '+${AppFormatters.currency(item.precioExtra)}';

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
                            Icons.icecream_outlined,
                            color: AppTheme.primaryGold,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: item.precioExtra == 0
                                          ? AppTheme.statusDeliveredBg
                                          : AppTheme.statusPreparingBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      priceLabel,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: item.precioExtra == 0
                                            ? AppTheme.statusDeliveredFg
                                            : AppTheme.statusPreparingFg,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (item.descripcion != null &&
                                  item.descripcion!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  item.descripcion!,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF7A6354),
                                  ),
                                ),
                              ],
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

class _RellenoFormSheet extends StatefulWidget {
  const _RellenoFormSheet({this.existing});

  final TipoRelleno? existing;

  @override
  State<_RellenoFormSheet> createState() => _RellenoFormSheetState();
}

class _RellenoFormSheetState extends State<_RellenoFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombreCtrl;
  late final TextEditingController _descripcionCtrl;
  late final TextEditingController _precioExtraCtrl;
  late bool _activo;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nombreCtrl = TextEditingController(text: e?.nombre ?? '');
    _descripcionCtrl = TextEditingController(text: e?.descripcion ?? '');
    _precioExtraCtrl = TextEditingController(
      text: e != null ? e.precioExtra.toStringAsFixed(2) : '0.00',
    );
    _activo = e?.activo ?? true;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _descripcionCtrl.dispose();
    _precioExtraCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final precioExtra = double.parse(
      _precioExtraCtrl.text.trim().replaceAll(',', '.'),
    );

    final result = TipoRelleno(
      id: widget.existing?.id ?? '',
      nombre: _nombreCtrl.text.trim(),
      descripcion: _descripcionCtrl.text.trim(),
      precioExtra: precioExtra,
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
                isEditing ? 'Editar tipo de relleno' : 'Nuevo tipo de relleno',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.deepCocoa,
                    ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nombreCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nombre del relleno *',
                  hintText: 'Ej. Nutella, Queso crema con zarzamora',
                  prefixIcon: Icon(Icons.icecream_outlined),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Ingresa un nombre' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _precioExtraCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Costo adicional (MXN) *',
                  hintText: '0.00 si no tiene costo extra',
                  prefixIcon: Icon(Icons.add_circle_outline),
                ),
                validator: (v) {
                  final parsed = double.tryParse(
                    (v ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed < 0) {
                    return 'Ingresa un monto válido (0 o mayor)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descripcionCtrl,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                  hintText: 'Ingredientes o detalles del relleno',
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
                label: Text(isEditing ? 'Guardar cambios' : 'Crear relleno'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
