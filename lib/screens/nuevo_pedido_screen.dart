import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../models/compra_inventario.dart';
import '../models/pedido.dart';
import '../models/tamano_rosca.dart';
import '../models/tipo_relleno.dart';
import '../models/vendedor.dart';
import '../services/location_service.dart';
import '../services/rosca_repository.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/map_launcher.dart';
import '../widgets/common_widgets.dart';
import '../widgets/pedido_map_widget.dart';

class NuevoPedidoScreen extends StatefulWidget {
  const NuevoPedidoScreen({
    super.key,
    required this.repository,
    required this.catalogVersion,
    this.inventoryVersion = 0,
    required this.onPedidoCreated,
    this.onGoToInventario,
  });

  final RoscaRepository repository;
  final int catalogVersion;
  final int inventoryVersion;
  final void Function(Pedido pedido) onPedidoCreated;
  final VoidCallback? onGoToInventario;

  @override
  State<NuevoPedidoScreen> createState() => _NuevoPedidoScreenState();
}

class _NuevoPedidoScreenState extends State<NuevoPedidoScreen> {
  final _formKey = GlobalKey<FormState>();

  // Catálogo, vendedores e inventario
  List<TamanoRosca> _tamanos = [];
  List<TipoRelleno> _rellenos = [];
  List<Vendedor> _vendedores = [];
  ResumenFinanciero? _resumenInventario;
  bool _loadingCatalog = true;
  String? _catalogError;

  static const String _customRellenoValue = '__custom__';

  // Constructor de ítem actual
  TamanoRosca? _selectedTamano;
  TipoRelleno? _selectedRelleno;
  bool _esCombinada = false;
  String? _combinadoRelleno1Key;
  String? _combinadoRelleno2Key;
  bool _precioExtraCombinadoEditado = false;
  final TextEditingController _combinadoRelleno1CustomCtrl =
      TextEditingController();
  final TextEditingController _combinadoRelleno2CustomCtrl =
      TextEditingController();
  final TextEditingController _precioExtraCombinadoCtrl =
      TextEditingController(text: '0');
  Vendedor? _selectedVendedor;
  int _cantidadActual = 1;
  final TextEditingController _notasItemCtrl = TextEditingController();

  // Carrito de roscas del pedido
  final List<PedidoItem> _items = [];

  // Datos del cliente, entrega y pago
  final TextEditingController _clienteNombreCtrl = TextEditingController();
  final TextEditingController _clienteTelefonoCtrl = TextEditingController();
  final TextEditingController _direccionCtrl = TextEditingController();
  final TextEditingController _ubicacionUrlCtrl = TextEditingController();
  final TextEditingController _costoEnvioCtrl = TextEditingController(text: '0');
  final TextEditingController _anticipoCtrl = TextEditingController(text: '0');
  final TextEditingController _notasPedidoCtrl = TextEditingController();

  // Foto de referencia de decoración
  final ImagePicker _imagePicker = ImagePicker();
  Uint8List? _fotoBytes;
  String? _fotoFileName;

  // Ubicación en mapa interactivo y búsqueda inteligente
  LatLng? _selectedCoords;
  LatLng? _currentLocation;
  String? _cityHint;
  bool _searchingAddress = false;
  bool _locatingUser = false;
  bool _autoLocationAttempted = false;
  bool _resolvingMapUrl = false;
  List<PlaceSuggestion> _addressSuggestions = const [];
  Timer? _addressSearchDebounce;
  int _addressSearchGen = 0;

  TipoEntrega _tipoEntrega = TipoEntrega.recogeTienda;
  DateTime _fechaEntrega = _defaultDeliveryDateTime();
  bool _pagado = false;
  MetodoPago _metodoPagoAnticipo = MetodoPago.efectivo;
  bool _submitting = false;

  static DateTime _defaultDeliveryDateTime() {
    final now = DateTime.now();
    final tomorrow = now.add(const Duration(days: 1));
    return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 16, 0);
  }

  @override
  void initState() {
    super.initState();
    _loadCatalog();
    _loadCachedLocation();
  }

  @override
  void didUpdateWidget(covariant NuevoPedidoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.catalogVersion != widget.catalogVersion ||
        oldWidget.inventoryVersion != widget.inventoryVersion) {
      _loadCatalog();
    }
  }

  @override
  void dispose() {
    _addressSearchDebounce?.cancel();
    _combinadoRelleno1CustomCtrl.dispose();
    _combinadoRelleno2CustomCtrl.dispose();
    _precioExtraCombinadoCtrl.dispose();
    _notasItemCtrl.dispose();
    _clienteNombreCtrl.dispose();
    _clienteTelefonoCtrl.dispose();
    _direccionCtrl.dispose();
    _ubicacionUrlCtrl.dispose();
    _costoEnvioCtrl.dispose();
    _anticipoCtrl.dispose();
    _notasPedidoCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _loadingCatalog = true;
      _catalogError = null;
    });
    try {
      final results = await Future.wait([
        widget.repository.fetchTamanos(onlyActive: true),
        widget.repository.fetchRellenos(onlyActive: true),
        widget.repository.fetchResumenInventario(),
        widget.repository.fetchVendedores(onlyActive: true),
      ]);
      if (!mounted) return;
      final tamanos = results[0] as List<TamanoRosca>;
      final rellenos = results[1] as List<TipoRelleno>;
      final resumen = results[2] as ResumenFinanciero;
      final vendedores = results[3] as List<Vendedor>;
      setState(() {
        _tamanos = tamanos;
        _rellenos = rellenos;
        _resumenInventario = resumen;
        _vendedores = vendedores;
        _selectedTamano = tamanos.any((t) => t.id == _selectedTamano?.id)
            ? tamanos.firstWhere((t) => t.id == _selectedTamano?.id)
            : (tamanos.isNotEmpty ? tamanos.first : null);
        _selectedRelleno = rellenos.any((r) => r.id == _selectedRelleno?.id)
            ? rellenos.firstWhere((r) => r.id == _selectedRelleno?.id)
            : (rellenos.isNotEmpty ? rellenos.first : null);
        if (_combinadoRelleno1Key != null &&
            _combinadoRelleno1Key != _customRellenoValue &&
            !rellenos.any((r) => r.id == _combinadoRelleno1Key)) {
          _combinadoRelleno1Key = null;
        }
        if (_combinadoRelleno2Key != null &&
            _combinadoRelleno2Key != _customRellenoValue &&
            !rellenos.any((r) => r.id == _combinadoRelleno2Key)) {
          _combinadoRelleno2Key = null;
        }
        _selectedVendedor = vendedores.any((v) => v.id == _selectedVendedor?.id)
            ? vendedores.firstWhere((v) => v.id == _selectedVendedor?.id)
            : null;
        _loadingCatalog = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _catalogError = 'No se pudo cargar el catálogo: $e';
        _loadingCatalog = false;
      });
    }
  }

  int _disponibleRestantePara(String tamanoId) {
    final stockActual =
        _resumenInventario?.disponiblesParaTamano(tamanoId) ?? 0;
    final enCarrito = _items
        .where((i) => i.tamanoId == tamanoId)
        .fold<int>(0, (sum, i) => sum + i.cantidad);
    return stockActual - enCarrito;
  }

  double _costoCompraPara(String tamanoId) =>
      _resumenInventario?.costoPromedioParaTamano(tamanoId) ?? 0;

  TipoRelleno? _rellenoByKey(String? key) {
    if (key == null || key == _customRellenoValue) return null;
    for (final r in _rellenos) {
      if (r.id == key) return r;
    }
    return null;
  }

  String _formatEditableMoney(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  double get _precioExtraCombinadoValor {
    final parsed = double.tryParse(
          _precioExtraCombinadoCtrl.text.trim().replaceAll(',', '.'),
        ) ??
        0;
    return parsed < 0 ? 0 : parsed;
  }

  void _syncPrecioExtraCombinadoSugerido() {
    if (_precioExtraCombinadoEditado) return;
    final extra1 = _rellenoByKey(_combinadoRelleno1Key)?.precioExtra ?? 0;
    final extra2 = _rellenoByKey(_combinadoRelleno2Key)?.precioExtra ?? 0;
    final sugerido = extra1 >= extra2 ? extra1 : extra2;
    _precioExtraCombinadoCtrl.text = _formatEditableMoney(sugerido);
  }

  void _activarCombinada() {
    setState(() {
      _esCombinada = true;
      final conSabor = _rellenos.where((r) => r.precioExtra > 0).toList();
      final fuente = conSabor.isNotEmpty ? conSabor : _rellenos;

      _combinadoRelleno1Key ??=
          fuente.isNotEmpty ? fuente.first.id : _customRellenoValue;
      if (_combinadoRelleno2Key == null) {
        if (fuente.length >= 2) {
          _combinadoRelleno2Key = fuente[1].id;
        } else if (_rellenos.length >= 2) {
          final otro = _rellenos.firstWhere(
            (r) => r.id != _combinadoRelleno1Key,
            orElse: () => _rellenos.first,
          );
          _combinadoRelleno2Key = otro.id;
        } else {
          _combinadoRelleno2Key = _customRellenoValue;
        }
      }
      _syncPrecioExtraCombinadoSugerido();
    });
  }

  String _nombreRellenoCombinado(
    String? key,
    TextEditingController customCtrl,
  ) {
    if (key == _customRellenoValue) {
      return customCtrl.text.trim();
    }
    return _rellenoByKey(key)?.nombre.trim() ?? '';
  }

  double get _precioUnitarioActual {
    final base = _selectedTamano?.precioBase ?? 0;
    final extra = _esCombinada
        ? _precioExtraCombinadoValor
        : (_selectedRelleno?.precioExtra ?? 0);
    return base + extra;
  }

  double get _subtotalRoscas =>
      _items.fold<double>(0, (sum, item) => sum + item.subtotal);

  double get _costoEnvioValor {
    if (_tipoEntrega != TipoEntrega.domicilio) return 0;
    final parsed =
        double.tryParse(_costoEnvioCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  double get _totalPedido => _subtotalRoscas + _costoEnvioValor;

  double get _costoTotalPedido =>
      _items.fold<double>(0, (sum, item) => sum + item.costoTotal);

  double get _comisionTotalPedido => _selectedVendedor == null
      ? 0
      : _items.fold<double>(0, (sum, item) => sum + item.comisionTotal);

  /// El costo de envío se entrega íntegro al vendedor que lleve el pedido en ruta.
  double get _gananciaEstimadaPedido =>
      _subtotalRoscas - _costoTotalPedido - _comisionTotalPedido;

  double get _anticipoValor {
    if (_pagado) return _totalPedido;
    return double.tryParse(_anticipoCtrl.text.trim().replaceAll(',', '.')) ?? 0;
  }

  double get _saldoPendiente {
    final saldo = _totalPedido - _anticipoValor;
    return saldo < 0 ? 0 : saldo;
  }

  void _agregarRosca() {
    final tamano = _selectedTamano;
    if (tamano == null) {
      showAppSnackBar(
        context,
        'Primero debes dar de alta al menos un tamaño de rosca',
        isError: true,
      );
      return;
    }

    final disponibles = _disponibleRestantePara(tamano.id);
    final cubiertasConStock = disponibles > 0
        ? (_cantidadActual <= disponibles ? _cantidadActual : disponibles)
        : 0;
    final piezasEnBackorder = _cantidadActual - cubiertasConStock;

    String? rellenoId;
    String rellenoNombre;
    double extraRelleno;

    if (_esCombinada) {
      final nombre1 = _nombreRellenoCombinado(
        _combinadoRelleno1Key,
        _combinadoRelleno1CustomCtrl,
      );
      final nombre2 = _nombreRellenoCombinado(
        _combinadoRelleno2Key,
        _combinadoRelleno2CustomCtrl,
      );
      if (nombre1.isEmpty || nombre2.isEmpty) {
        showAppSnackBar(
          context,
          'Captura los dos rellenos para la rosca combinada.',
          isError: true,
        );
        return;
      }
      rellenoId = null;
      rellenoNombre = PedidoItem.buildCombinadaLabel(nombre1, nombre2);
      extraRelleno = _precioExtraCombinadoValor;
    } else {
      final relleno = _selectedRelleno;
      rellenoId = relleno?.id;
      rellenoNombre = relleno?.nombre ?? 'Sin relleno (Tradicional)';
      extraRelleno = relleno?.precioExtra ?? 0;
    }

    final precioUnitario = tamano.precioBase + extraRelleno;
    final subtotal = precioUnitario * _cantidadActual;
    final costoUnitario = _costoCompraPara(tamano.id);
    final costoTotal = costoUnitario * _cantidadActual;
    final comisionUnitaria = tamano.comisionVenta;
    final comisionTotal = comisionUnitaria * _cantidadActual;

    final cantAgregada = _cantidadActual;
    setState(() {
      _items.add(
        PedidoItem(
          tamanoId: tamano.id,
          rellenoId: rellenoId,
          tamanoNombre: tamano.nombre,
          rellenoNombre: rellenoNombre,
          precioUnitario: precioUnitario,
          costoUnitario: costoUnitario,
          comisionUnitaria: comisionUnitaria,
          cantidad: _cantidadActual,
          subtotal: subtotal,
          costoTotal: costoTotal,
          comisionTotal: comisionTotal,
          notasItem: _notasItemCtrl.text.trim().isEmpty
              ? null
              : _notasItemCtrl.text.trim(),
        ),
      );
      _cantidadActual = 1;
      _notasItemCtrl.clear();
    });

    if (piezasEnBackorder <= 0) {
      showAppSnackBar(context, 'Rosca agregada al pedido');
    } else if (cubiertasConStock == 0) {
      showAppSnackBar(
        context,
        'Agregada en backorder ($cantAgregada× ${tamano.nombre}) · Pendiente de surtir',
      );
    } else {
      showAppSnackBar(
        context,
        'Agregadas $cantAgregada× ${tamano.nombre} ($cubiertasConStock de stock, $piezasEnBackorder en backorder)',
      );
    }
  }

  void _removeItem(int index) {
    setState(() {
      _items.removeAt(index);
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaEntrega,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      helpText: 'Fecha de entrega',
    );
    if (picked == null) return;
    setState(() {
      _fechaEntrega = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _fechaEntrega.hour,
        _fechaEntrega.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_fechaEntrega),
      helpText: 'Hora de entrega',
    );
    if (picked == null) return;
    setState(() {
      _fechaEntrega = DateTime(
        _fechaEntrega.year,
        _fechaEntrega.month,
        _fechaEntrega.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _loadCachedLocation() async {
    final saved = await DeviceLocationService.loadSavedCoords();
    if (!mounted) return;
    if (saved != null) {
      setState(() {
        _currentLocation = saved;
        _cityHint = DeviceLocationService.cachedCity;
      });
    }
  }

  Future<void> _initLocationIfNeeded() async {
    if (_autoLocationAttempted) return;
    _autoLocationAttempted = true;
    await _obtenerUbicacionActual(silent: true);
  }

  bool _locatingInBackground = false;

  Future<void> _obtenerUbicacionActual({bool silent = false}) async {
    if (_locatingUser || _locatingInBackground) return;
    if (silent) {
      _locatingInBackground = true;
    } else {
      setState(() => _locatingUser = true);
    }
    try {
      final result = await DeviceLocationService.getCurrentLocation(
        requestPermission: true,
      );
      if (!mounted) return;
      if (result.coords != null) {
        final coords = result.coords!;
        setState(() => _currentLocation = coords);
        if (!silent) {
          showAppSnackBar(
            context,
            'Mapa centrado en tu ubicación actual',
          );
        }
        // Detectar ciudad en segundo plano para mejorar búsquedas locales
        if (_cityHint == null || _cityHint!.isEmpty) {
          final rev = await MapLauncher.reverseGeocode(coords);
          if (mounted && rev?.city != null && rev!.city!.isNotEmpty) {
            setState(() => _cityHint = rev.city);
            await DeviceLocationService.saveCityHint(rev.city);
          }
        }
      } else if (!silent && result.errorMessage != null) {
        showAppSnackBar(
          context,
          result.errorMessage!,
          isError: true,
        );
      }
    } finally {
      _locatingInBackground = false;
      if (mounted && _locatingUser) setState(() => _locatingUser = false);
    }
  }

  void _onDireccionChanged(String value) {
    setState(() {});
    _addressSearchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 3) {
      if (_addressSuggestions.isNotEmpty || _searchingAddress) {
        setState(() {
          _addressSuggestions = const [];
          _searchingAddress = false;
        });
      }
      return;
    }

    _addressSearchDebounce = Timer(const Duration(milliseconds: 450), () {
      _buscarSugerenciasDireccion(trimmed);
    });
  }

  Future<void> _buscarSugerenciasDireccion(String query) async {
    final gen = ++_addressSearchGen;
    setState(() => _searchingAddress = true);
    try {
      final results = await MapLauncher.searchPlaces(
        query,
        proximity: _currentLocation ?? _selectedCoords,
        cityHint: _cityHint,
        limit: 6,
      );
      if (!mounted || gen != _addressSearchGen) return;
      setState(() {
        _addressSuggestions = results;
      });
    } finally {
      if (mounted && gen == _addressSearchGen) {
        setState(() => _searchingAddress = false);
      }
    }
  }

  void _seleccionarSugerencia(PlaceSuggestion item) {
    _addressSearchDebounce?.cancel();
    _addressSearchGen++;
    FocusScope.of(context).unfocus();
    setState(() {
      _direccionCtrl.text = item.fullAddress;
      _direccionCtrl.selection = TextSelection.collapsed(
        offset: _direccionCtrl.text.length,
      );
      _selectedCoords = item.coords;
      _ubicacionUrlCtrl.text = MapLauncher.googleMapsUrlForCoords(item.coords);
      _addressSuggestions = const [];
      _searchingAddress = false;
    });
  }

  Future<void> _onMapaTocado(LatLng latLng) async {
    setState(() {
      _selectedCoords = latLng;
      _ubicacionUrlCtrl.text = MapLauncher.googleMapsUrlForCoords(latLng);
      _addressSuggestions = const [];
    });

    // Si todavía no hay dirección escrita, autocompletarla con geocodificación inversa
    if (_direccionCtrl.text.trim().isEmpty) {
      final rev = await MapLauncher.reverseGeocode(latLng);
      if (!mounted) return;
      if (rev != null &&
          rev.formattedAddress.isNotEmpty &&
          _direccionCtrl.text.trim().isEmpty) {
        setState(() {
          _direccionCtrl.text = rev.formattedAddress;
        });
      }
    }
  }

  Future<void> _onUbicacionUrlChanged(String value) async {
    final trimmed = value.trim();
    final parsed = MapLauncher.tryParseCoordinates(trimmed);
    setState(() {
      if (parsed != null) {
        _selectedCoords = parsed;
      }
    });

    if (parsed == null && MapLauncher.isShortGoogleMapsUrl(trimmed)) {
      if (_resolvingMapUrl) return;
      setState(() => _resolvingMapUrl = true);
      try {
        final resolved = await MapLauncher.resolveShortMapUrl(trimmed);
        if (!mounted) return;
        if (resolved != null) {
          setState(() {
            _selectedCoords = resolved;
          });
          if (_direccionCtrl.text.trim().isEmpty) {
            final rev = await MapLauncher.reverseGeocode(resolved);
            if (!mounted) return;
            if (rev != null &&
                rev.formattedAddress.isNotEmpty &&
                _direccionCtrl.text.trim().isEmpty) {
              setState(() => _direccionCtrl.text = rev.formattedAddress);
            }
          }
          if (!mounted) return;
          showAppSnackBar(
            context,
            'Ubicación del enlace de Google Maps detectada en el mapa',
          );
        }
      } finally {
        if (mounted) setState(() => _resolvingMapUrl = false);
      }
    }
  }

  Future<void> _ubicarDireccionEnMapa() async {
    final address = _direccionCtrl.text.trim();
    if (address.isEmpty) {
      showAppSnackBar(
        context,
        'Escribe primero la dirección de entrega para ubicarla en el mapa',
        isError: true,
      );
      return;
    }

    _addressSearchDebounce?.cancel();
    final gen = ++_addressSearchGen;
    setState(() => _searchingAddress = true);
    try {
      final results = await MapLauncher.searchPlaces(
        address,
        proximity: _currentLocation ?? _selectedCoords,
        cityHint: _cityHint,
        limit: 6,
      );
      if (!mounted || gen != _addressSearchGen) return;
      if (results.isNotEmpty) {
        final best = results.first;
        setState(() {
          _selectedCoords = best.coords;
          _ubicacionUrlCtrl.text =
              MapLauncher.googleMapsUrlForCoords(best.coords);
          // Si hay varias opciones, mantener la lista visible por si desea elegir otra
          _addressSuggestions = results.length > 1 ? results : const [];
        });
        showAppSnackBar(
          context,
          results.length > 1
              ? 'Domicilio ubicado (${results.length} coincidencias cercanas). Puedes elegir otra opción o ajustar el pin.'
              : 'Domicilio ubicado en el mapa. Puedes ajustar el pin o abrir Google Maps.',
        );
      } else {
        setState(() => _addressSuggestions = const []);
        showAppSnackBar(
          context,
          'No se encontró el punto exacto; amplía el mapa para fijar el pin o pega el link de Google Maps.',
          isError: true,
        );
      }
    } finally {
      if (mounted && gen == _addressSearchGen) {
        setState(() => _searchingAddress = false);
      }
    }
  }

  Future<void> _pickFotoReferencia(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _fotoBytes = bytes;
        _fotoFileName = picked.name;
      });
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          'No se pudo seleccionar la foto: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _submitPedido() async {
    if (_items.isEmpty) {
      showAppSnackBar(
        context,
        'Agrega al menos una rosca antes de registrar el pedido',
        isError: true,
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final anticipo = _pagado
        ? _totalPedido
        : (double.tryParse(_anticipoCtrl.text.trim().replaceAll(',', '.')) ??
            0);

    if (anticipo < 0) {
      showAppSnackBar(
        context,
        'El anticipo no puede ser negativo',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      String? fotoReferenciaUrl;
      if (_fotoBytes != null) {
        fotoReferenciaUrl = await widget.repository.uploadFotoReferencia(
          bytes: _fotoBytes!,
          fileName: _fotoFileName ?? 'rosca.jpg',
        );
      }

      final vendedor = _selectedVendedor;
      final itemsToSave = _items.map((item) {
        if (vendedor == null) {
          return item.copyWith(comisionUnitaria: 0, comisionTotal: 0);
        }
        return item;
      }).toList();

      final input = NuevoPedidoInput(
        clienteNombre: _clienteNombreCtrl.text.trim(),
        clienteTelefono: _clienteTelefonoCtrl.text.trim(),
        tipoEntrega: _tipoEntrega,
        direccionEntrega: _direccionCtrl.text.trim(),
        ubicacionUrl: _ubicacionUrlCtrl.text.trim(),
        fotoReferenciaUrl: fotoReferenciaUrl,
        fechaEntrega: _fechaEntrega,
        items: itemsToSave,
        costoEnvio: _costoEnvioValor,
        anticipo: anticipo > _totalPedido ? _totalPedido : anticipo,
        metodoPagoAnticipo:
            (_pagado || anticipo > 0) ? _metodoPagoAnticipo : null,
        pagado: _pagado || anticipo >= _totalPedido,
        vendedorId: vendedor?.id,
        vendedorNombre: vendedor?.nombre,
        notas: _notasPedidoCtrl.text.trim(),
      );

      final created = await widget.repository.createPedido(input);
      if (!mounted) return;

      // Limpiar formulario para siguiente pedido
      _addressSearchDebounce?.cancel();
      setState(() {
        _items.clear();
        _clienteNombreCtrl.clear();
        _clienteTelefonoCtrl.clear();
        _direccionCtrl.clear();
        _ubicacionUrlCtrl.clear();
        _selectedCoords = null;
        _addressSuggestions = const [];
        _fotoBytes = null;
        _fotoFileName = null;
        _costoEnvioCtrl.text = '0';
        _anticipoCtrl.text = '0';
        _notasPedidoCtrl.clear();
        _notasItemCtrl.clear();
        _esCombinada = false;
        _combinadoRelleno1Key = null;
        _combinadoRelleno2Key = null;
        _combinadoRelleno1CustomCtrl.clear();
        _combinadoRelleno2CustomCtrl.clear();
        _precioExtraCombinadoCtrl.text = '0';
        _precioExtraCombinadoEditado = false;
        _selectedVendedor = null;
        _tipoEntrega = TipoEntrega.recogeTienda;
        _fechaEntrega = _defaultDeliveryDateTime();
        _pagado = false;
        _metodoPagoAnticipo = MetodoPago.efectivo;
        _cantidadActual = 1;
        _submitting = false;
      });

      showAppSnackBar(
        context,
        vendedor != null
            ? 'Pedido ${created.folioLabel} registrado · Comisión ${AppFormatters.currency(created.comisionTotal)} para ${vendedor.nombre}'
            : 'Pedido ${created.folioLabel} registrado (En espera)',
      );
      widget.onPedidoCreated(created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showAppSnackBar(
        context,
        'No se pudo guardar el pedido: $e',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Levantar Pedido'),
        actions: [
          IconButton(
            tooltip: 'Recargar catálogo',
            onPressed: _loadCatalog,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loadingCatalog) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_catalogError != null) {
      return EmptyStateView(
        icon: Icons.error_outline,
        title: 'Error cargando catálogo',
        subtitle: _catalogError!,
        actionLabel: 'Reintentar',
        onAction: _loadCatalog,
      );
    }
    if (_tamanos.isEmpty) {
      return const EmptyStateView(
        icon: Icons.donut_large_outlined,
        title: 'Primero registra los tamaños de rosca',
        subtitle:
            'Ve a la pestaña "Tamaños" para dar de alta al menos un tamaño activo antes de levantar pedidos.',
      );
    }

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        key: const Key('nuevo_pedido_scroll'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // -----------------------------------------------------------------
          // 1. ARMAR ROSCA
          // -----------------------------------------------------------------
          const SectionHeader(
            title: '1. Arma tu rosca',
            icon: Icons.bakery_dining_outlined,
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Tamaño de rosca',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _tamanos.map((tamano) {
                      final selected = _selectedTamano?.id == tamano.id;
                      final disp = _disponibleRestantePara(tamano.id);
                      final enBackorder = disp <= 0;
                      final backorderCount = disp < 0 ? -disp : 0;
                      return ChoiceChip(
                        selected: selected,
                        avatar: Icon(
                          enBackorder
                              ? Icons.schedule_rounded
                              : Icons.check_circle_outline,
                          size: 16,
                          color: enBackorder
                              ? AppTheme.statusPreparingFg
                              : (disp <= 3
                                  ? AppTheme.statusPreparingFg
                                  : AppTheme.statusDeliveredFg),
                        ),
                        label: Text(
                          enBackorder
                              ? (backorderCount > 0
                                  ? '${tamano.nombre} · ${AppFormatters.currency(tamano.precioBase)} · BO $backorderCount'
                                  : '${tamano.nombre} · ${AppFormatters.currency(tamano.precioBase)} · Backorder')
                              : '${tamano.nombre} · ${AppFormatters.currency(tamano.precioBase)} · $disp',
                          overflow: TextOverflow.ellipsis,
                        ),
                        onSelected: (_) => setState(() {
                          _selectedTamano = tamano;
                        }),
                      );
                    }).toList(),
                  ),
                  if (_selectedTamano != null) ...[
                    const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final selected = _selectedTamano!;
                        final disp = _disponibleRestantePara(selected.id);
                        final costoCompra = _costoCompraPara(selected.id);
                        final sinStock = disp <= 0;
                        final backorderActual = disp < 0 ? -disp : 0;
                        final excedeStock =
                            !sinStock && _cantidadActual > disp;
                        final stockBajo =
                            !sinStock && !excedeStock && disp <= 3;

                        final bgColor = (sinStock || excedeStock || stockBajo)
                            ? AppTheme.statusPreparingBg
                            : AppTheme.statusDeliveredBg;
                        final fgColor = (sinStock || excedeStock || stockBajo)
                            ? AppTheme.statusPreparingFg
                            : AppTheme.statusDeliveredFg;

                        final String tituloEstado;
                        if (backorderActual > 0) {
                          tituloEstado =
                              'En backorder: $backorderActual pieza(s) vendidas sin stock · ${selected.porciones} porc. · ${selected.cantidadMunecos} muñ.';
                        } else if (sinStock) {
                          tituloEstado =
                              'Sin stock (se registrará en backorder) · ${selected.porciones} porc. · ${selected.cantidadMunecos} muñ.';
                        } else if (excedeStock) {
                          final faltan = _cantidadActual - disp;
                          tituloEstado =
                              'Disponibles: $disp · $faltan pieza(s) irán a backorder';
                        } else {
                          tituloEstado =
                              'Disponibles: $disp pieza(s) · ${selected.porciones} porc. · ${selected.cantidadMunecos} muñ.';
                        }

                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: bgColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                (sinStock || excedeStock)
                                    ? Icons.schedule_rounded
                                    : Icons.inventory_2_outlined,
                                size: 18,
                                color: fgColor,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tituloEstado,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: fgColor,
                                      ),
                                    ),
                                    if (sinStock || excedeStock)
                                      const Text(
                                        'Puedes levantar el pedido normalmente; se acumulará en el resumen de Backorder hasta surtir.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppTheme.deepCocoa,
                                        ),
                                      ),
                                    if (costoCompra > 0)
                                      Text(
                                        'Costo compra: ${AppFormatters.currency(costoCompra)} · Ganancia est.: ${AppFormatters.currency(_precioUnitarioActual - costoCompra)}/pz',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppTheme.deepCocoa,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if ((sinStock || excedeStock) &&
                                  widget.onGoToInventario != null)
                                TextButton(
                                  onPressed: widget.onGoToInventario,
                                  child: const Text('Surtir'),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Tipo de relleno',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_rellenos.isEmpty)
                        ChoiceChip(
                          selected: !_esCombinada,
                          label: const Text(
                            'Sin relleno (Tradicional) · \$0.00',
                            overflow: TextOverflow.ellipsis,
                          ),
                          onSelected: (_) =>
                              setState(() => _esCombinada = false),
                        )
                      else ...[
                        ..._rellenos.map((relleno) {
                          final selected =
                              !_esCombinada && _selectedRelleno?.id == relleno.id;
                          final extraText = relleno.precioExtra == 0
                              ? 'Incluido'
                              : '+${AppFormatters.currency(relleno.precioExtra)}';
                          return ChoiceChip(
                            selected: selected,
                            label: Text('${relleno.nombre} ($extraText)'),
                            onSelected: (_) => setState(() {
                              _esCombinada = false;
                              _selectedRelleno = relleno;
                            }),
                          );
                        }),
                        if (_rellenos.every((r) => r.precioExtra > 0))
                          ChoiceChip(
                            selected: !_esCombinada && _selectedRelleno == null,
                            label: const Text('Sin relleno (Tradicional)'),
                            onSelected: (_) => setState(() {
                              _esCombinada = false;
                              _selectedRelleno = null;
                            }),
                          ),
                      ],
                      ChoiceChip(
                        key: const Key('relleno_combinada_chip'),
                        selected: _esCombinada,
                        avatar: Icon(
                          Icons.call_split_rounded,
                          size: 16,
                          color: _esCombinada
                              ? AppTheme.deepCocoa
                              : AppTheme.primaryGold,
                        ),
                        label: const Text('Combinada (2 rellenos)'),
                        onSelected: (_) => _activarCombinada(),
                      ),
                    ],
                  ),
                  if (_esCombinada) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.warmCream,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.primaryGold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.call_split_rounded,
                                size: 17,
                                color: AppTheme.primaryGold,
                              ),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Selecciona o captura los 2 rellenos',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.deepCocoa,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            key: const Key('combinada_relleno_1_dropdown'),
                            initialValue: _combinadoRelleno1Key,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Relleno 1 (mitad 1) *',
                              prefixIcon: Icon(Icons.looks_one_outlined),
                              isDense: true,
                            ),
                            items: [
                              for (final r in _rellenos)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    r.precioExtra == 0
                                        ? '${r.nombre} (Incluido)'
                                        : '${r.nombre} (+${AppFormatters.currency(r.precioExtra)})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              const DropdownMenuItem(
                                value: _customRellenoValue,
                                child: Text('Otro relleno (escribir)...'),
                              ),
                            ],
                            onChanged: (val) => setState(() {
                              _combinadoRelleno1Key = val;
                              _syncPrecioExtraCombinadoSugerido();
                            }),
                          ),
                          if (_combinadoRelleno1Key == _customRellenoValue) ...[
                            const SizedBox(height: 8),
                            TextFormField(
                              key: const Key('combinada_relleno_1_custom'),
                              controller: _combinadoRelleno1CustomCtrl,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Escribe el relleno 1 *',
                                hintText: 'Ej. Cajeta, Zarzamora, Lotus',
                                isDense: true,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            key: const Key('combinada_relleno_2_dropdown'),
                            initialValue: _combinadoRelleno2Key,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Relleno 2 (mitad 2) *',
                              prefixIcon: Icon(Icons.looks_two_outlined),
                              isDense: true,
                            ),
                            items: [
                              for (final r in _rellenos)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    r.precioExtra == 0
                                        ? '${r.nombre} (Incluido)'
                                        : '${r.nombre} (+${AppFormatters.currency(r.precioExtra)})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              const DropdownMenuItem(
                                value: _customRellenoValue,
                                child: Text('Otro relleno (escribir)...'),
                              ),
                            ],
                            onChanged: (val) => setState(() {
                              _combinadoRelleno2Key = val;
                              _syncPrecioExtraCombinadoSugerido();
                            }),
                          ),
                          if (_combinadoRelleno2Key == _customRellenoValue) ...[
                            const SizedBox(height: 8),
                            TextFormField(
                              key: const Key('combinada_relleno_2_custom'),
                              controller: _combinadoRelleno2CustomCtrl,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Escribe el relleno 2 *',
                                hintText: 'Ej. Queso crema, Crema pastelera',
                                isDense: true,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          TextFormField(
                            key: const Key('combinada_precio_extra_field'),
                            controller: _precioExtraCombinadoCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {
                              _precioExtraCombinadoEditado = true;
                            }),
                            decoration: InputDecoration(
                              labelText: 'Precio extra combinado (MXN)',
                              prefixText: '\$ ',
                              prefixIcon: const Icon(Icons.attach_money),
                              isDense: true,
                              helperText:
                                  'Editable · Precio unitario total: ${AppFormatters.currency(_precioUnitarioActual)}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text(
                        'Cantidad:',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.deepCocoa,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        decoration: BoxDecoration(
                          color: AppTheme.softSand,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: _cantidadActual > 1
                                  ? () => setState(() => _cantidadActual--)
                                  : null,
                              icon: const Icon(Icons.remove),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                '$_cantidadActual',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setState(() => _cantidadActual++),
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'Subtotal',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF7A6354),
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                AppFormatters.currency(
                                  _precioUnitarioActual * _cantidadActual,
                                ),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryGold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notasItemCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Notas para esta rosca (opcional)',
                      hintText: 'Ej. Sin ate verde, 2 muñecos extra',
                      prefixIcon: Icon(Icons.edit_note_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _selectedTamano != null ? _agregarRosca : null,
                    icon: Icon(
                      (_selectedTamano != null &&
                              _disponibleRestantePara(_selectedTamano!.id) <
                                  _cantidadActual)
                          ? Icons.schedule_rounded
                          : Icons.add_shopping_cart,
                    ),
                    label: Text(
                      (_selectedTamano != null &&
                              _disponibleRestantePara(_selectedTamano!.id) <
                                  _cantidadActual)
                          ? 'Agregar al pedido (Backorder)'
                          : 'Agregar rosca al pedido',
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // -----------------------------------------------------------------
          // 2. CARRITO DEL PEDIDO
          // -----------------------------------------------------------------
          SectionHeader(
            title: '2. Roscas en el pedido (${_items.length})',
            icon: Icons.shopping_bag_outlined,
            trailing: _items.isNotEmpty
                ? Text(
                    AppFormatters.currency(_totalPedido),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primaryGold,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          if (_items.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: const [
                    Icon(Icons.info_outline, color: Color(0xFF7A6354)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Aún no agregas roscas. Selecciona un tamaño, relleno y pulsa "Agregar rosca al pedido".',
                        style: TextStyle(color: Color(0xFF7A6354)),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (int i = 0; i < _items.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: AppTheme.softSand,
                        foregroundColor: AppTheme.deepCocoa,
                        child: Text(
                          '${_items[i].cantidad}x',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      title: Text(
                        '${_items[i].tamanoNombre} · ${_items[i].rellenoNombre}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${AppFormatters.currency(_items[i].precioUnitario)} c/u',
                          ),
                          if (_items[i].notasItem != null)
                            Text(
                              'Nota: ${_items[i].notasItem!}',
                              style: const TextStyle(
                                fontStyle: FontStyle.italic,
                                color: AppTheme.primaryGold,
                              ),
                            ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppFormatters.currency(_items[i].subtotal),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.deepCocoa,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Quitar',
                            onPressed: () => _removeItem(i),
                            icon: const Icon(
                              Icons.close,
                              size: 20,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: 18),

          // -----------------------------------------------------------------
          // 3. DATOS DEL CLIENTE, VENDEDOR Y ENTREGA
          // -----------------------------------------------------------------
          const SectionHeader(
            title: '3. Cliente, vendedor y entrega',
            icon: Icons.person_outline,
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_vendedores.isNotEmpty) ...[
                    const Text(
                      'Vendedor que realiza la venta',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.deepCocoa,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          selected: _selectedVendedor == null,
                          label: const Text('Venta directa'),
                          onSelected: (_) =>
                              setState(() => _selectedVendedor = null),
                        ),
                        ..._vendedores.map((v) {
                          return ChoiceChip(
                            selected: _selectedVendedor?.id == v.id,
                            avatar: const Icon(Icons.badge_outlined, size: 16),
                            label: Text(v.nombre),
                            onSelected: (_) =>
                                setState(() => _selectedVendedor = v),
                          );
                        }),
                      ],
                    ),
                    if (_selectedVendedor != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.softSand,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.badge_outlined,
                              size: 16,
                              color: AppTheme.primaryGold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Comisión automática para ${_selectedVendedor!.nombre}: ${AppFormatters.currency(_comisionTotalPedido)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.deepCocoa,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                  ],
                  TextFormField(
                    controller: _clienteNombreCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del cliente *',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Ingresa el nombre del cliente'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _clienteTelefonoCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Teléfono / WhatsApp',
                      hintText: 'Ej. 55 1234 5678',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<TipoEntrega>(
                    segments: const [
                      ButtonSegment(
                        value: TipoEntrega.recogeTienda,
                        icon: Icon(Icons.storefront_outlined),
                        label: Text('Recoge en tienda'),
                      ),
                      ButtonSegment(
                        value: TipoEntrega.domicilio,
                        icon: Icon(Icons.delivery_dining_outlined),
                        label: Text('A domicilio'),
                      ),
                    ],
                    selected: {_tipoEntrega},
                    onSelectionChanged: (set) {
                      final next = set.first;
                      setState(() => _tipoEntrega = next);
                      if (next == TipoEntrega.domicilio) {
                        _initLocationIfNeeded();
                      }
                    },
                  ),
                  if (_tipoEntrega == TipoEntrega.domicilio) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _direccionCtrl,
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: _onDireccionChanged,
                      decoration: InputDecoration(
                        labelText: 'Dirección de entrega *',
                        hintText: _cityHint != null
                            ? 'Calle, número, colonia (buscando en $_cityHint...)'
                            : 'Calle, número, colonia y referencias',
                        prefixIcon: const Icon(Icons.location_on_outlined),
                        suffixIcon: _searchingAddress
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : (_direccionCtrl.text.trim().isNotEmpty
                                ? IconButton(
                                    tooltip: 'Ubicar domicilio en el mapa',
                                    onPressed: _ubicarDireccionEnMapa,
                                    icon: const Icon(
                                      Icons.search,
                                      color: AppTheme.primaryGold,
                                    ),
                                  )
                                : null),
                      ),
                      validator: (v) {
                        if (_tipoEntrega == TipoEntrega.domicilio &&
                            (v == null || v.trim().isEmpty)) {
                          return 'Ingresa la dirección de entrega';
                        }
                        return null;
                      },
                    ),
                    if (_addressSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.borderWarm),
                          boxShadow: const [
                            BoxShadow(
                              blurRadius: 8,
                              color: Colors.black12,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 6, 4, 2),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.near_me_outlined,
                                    size: 14,
                                    color: AppTheme.primaryGold,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      _cityHint != null
                                          ? 'Sugerencias cercanas ($_cityHint)'
                                          : 'Sugerencias de dirección',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF7A6354),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Cerrar sugerencias',
                                    onPressed: () => setState(
                                      () => _addressSuggestions = const [],
                                    ),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _addressSuggestions.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final item = _addressSuggestions[index];
                                final dist = item.formattedDistance;
                                return ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  leading: const Icon(
                                    Icons.location_on_outlined,
                                    size: 20,
                                    color: AppTheme.primaryGold,
                                  ),
                                  title: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    item.subtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: dist != null
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.softSand,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            dist,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.deepCocoa,
                                            ),
                                          ),
                                        )
                                      : null,
                                  onTap: () => _seleccionarSugerencia(item),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    PedidoMapWidget(
                      selectedPoint: _selectedCoords,
                      currentLocation: _currentLocation,
                      cityHint: _cityHint,
                      direccion: _direccionCtrl.text.trim(),
                      ubicacionUrl: _ubicacionUrlCtrl.text.trim(),
                      interactive: true,
                      searchingAddress: _searchingAddress || _resolvingMapUrl,
                      locatingUser: _locatingUser,
                      onSearchAddress: _ubicarDireccionEnMapa,
                      onCenterMyLocation: () =>
                          _obtenerUbicacionActual(silent: false),
                      onPointSelected: _onMapaTocado,
                      onFullScreenPicked: (picked) {
                        setState(() {
                          _selectedCoords = picked.coords;
                          _ubicacionUrlCtrl.text =
                              MapLauncher.googleMapsUrlForCoords(picked.coords);
                          _addressSuggestions = const [];
                          if (picked.resolvedAddress != null &&
                              picked.resolvedAddress!.trim().isNotEmpty) {
                            _direccionCtrl.text =
                                picked.resolvedAddress!.trim();
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _ubicacionUrlCtrl,
                      keyboardType: TextInputType.url,
                      onChanged: _onUbicacionUrlChanged,
                      decoration: InputDecoration(
                        labelText: 'Ubicación en mapa (link o coordenadas)',
                        hintText:
                            'Se llena al tocar el mapa o pega link de Google Maps',
                        prefixIcon: const Icon(Icons.map_outlined),
                        suffixIcon: _resolvingMapUrl
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : ((_ubicacionUrlCtrl.text.trim().isNotEmpty ||
                                    _direccionCtrl.text.trim().isNotEmpty)
                                ? IconButton(
                                    tooltip: 'Abrir en Google Maps',
                                    onPressed: () => MapLauncher.openLocation(
                                      context,
                                      ubicacionUrl:
                                          _ubicacionUrlCtrl.text.trim(),
                                      direccionEntrega:
                                          _direccionCtrl.text.trim(),
                                      coords: _selectedCoords,
                                    ),
                                    icon: const Icon(
                                      Icons.open_in_new,
                                      color: AppTheme.primaryGold,
                                    ),
                                  )
                                : null),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _costoEnvioCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Costo de envío (MXN)',
                        hintText: 'Ej. 50.00 (se asignará al vendedor en ruta)',
                        prefixIcon: Icon(Icons.delivery_dining_outlined),
                      ),
                      validator: (v) {
                        if (_tipoEntrega != TipoEntrega.domicilio) return null;
                        if (v == null || v.trim().isEmpty) return null;
                        final parsed = double.tryParse(
                          v.trim().replaceAll(',', '.'),
                        );
                        if (parsed == null || parsed < 0) {
                          return 'Ingresa un costo de envío válido';
                        }
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined, size: 18),
                          label: Text(AppFormatters.shortDate(_fechaEntrega)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickTime,
                          icon: const Icon(Icons.schedule_outlined, size: 18),
                          label: Text(AppFormatters.time12h(_fechaEntrega)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // -----------------------------------------------------------------
          // 4. PAGO Y NOTAS GENERALES
          // -----------------------------------------------------------------
          const SectionHeader(
            title: '4. Pago y notas',
            icon: Icons.payments_outlined,
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Pedido liquidado (Pagado completo)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    value: _pagado,
                    onChanged: (v) => setState(() {
                      _pagado = v;
                      if (v) {
                        _anticipoCtrl.text = _totalPedido.toStringAsFixed(2);
                      }
                    }),
                  ),
                  if (!_pagado) ...[
                    const SizedBox(height: 6),
                    TextFormField(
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
                    if (_totalPedido > 0) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            label: const Text('Sin anticipo (\$0)'),
                            onPressed: () =>
                                setState(() => _anticipoCtrl.text = '0'),
                          ),
                          ActionChip(
                            label: Text(
                              '50% (${AppFormatters.currency(_totalPedido / 2)})',
                            ),
                            onPressed: () => setState(
                              () => _anticipoCtrl.text =
                                  (_totalPedido / 2).toStringAsFixed(2),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (_pagado || _anticipoValor > 0) ...[
                    const SizedBox(height: 12),
                    Text(
                      _pagado
                          ? 'Método de pago recibido'
                          : 'Método de pago del anticipo',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: AppTheme.deepCocoa,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<MetodoPago>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: MetodoPago.efectivo,
                          icon: Icon(Icons.payments_outlined, size: 17),
                          label: Text('Efectivo'),
                        ),
                        ButtonSegment(
                          value: MetodoPago.transferencia,
                          icon: Icon(Icons.account_balance_outlined, size: 17),
                          label: Text('Transferencia'),
                        ),
                      ],
                      selected: {_metodoPagoAnticipo},
                      onSelectionChanged: (set) =>
                          setState(() => _metodoPagoAnticipo = set.first),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.softSand,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        if (_costoEnvioValor > 0) ...[
                          _PaymentRow(
                            label: 'Subtotal roscas',
                            value: AppFormatters.currency(_subtotalRoscas),
                          ),
                          const SizedBox(height: 4),
                          _PaymentRow(
                            label: 'Costo de envío (comisión reparto)',
                            value: AppFormatters.currency(_costoEnvioValor),
                          ),
                          const SizedBox(height: 4),
                        ],
                        _PaymentRow(
                          label: 'Total del pedido',
                          value: AppFormatters.currency(_totalPedido),
                          bold: true,
                        ),
                        const SizedBox(height: 4),
                        _PaymentRow(
                          label: 'Anticipo',
                          value: AppFormatters.currency(_anticipoValor),
                        ),
                        const Divider(height: 14),
                        _PaymentRow(
                          label: 'Saldo pendiente',
                          value: AppFormatters.currency(_saldoPendiente),
                          bold: true,
                          highlightColor: _saldoPendiente == 0
                              ? AppTheme.statusDeliveredFg
                              : AppTheme.statusPreparingFg,
                        ),
                        if (_selectedVendedor != null) ...[
                          const SizedBox(height: 4),
                          _PaymentRow(
                            label: 'Comisión (${_selectedVendedor!.nombre})',
                            value: AppFormatters.currency(_comisionTotalPedido),
                            highlightColor: AppTheme.primaryGold,
                          ),
                        ],
                        if (_costoTotalPedido > 0 ||
                            _comisionTotalPedido > 0) ...[
                          const SizedBox(height: 4),
                          _PaymentRow(
                            label: 'Ganancia estimada del pedido',
                            value: AppFormatters.currency(
                              _gananciaEstimadaPedido,
                            ),
                            highlightColor: _gananciaEstimadaPedido >= 0
                                ? AppTheme.statusDeliveredFg
                                : const Color(0xFFDC2626),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notasPedidoCtrl,
                    maxLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Notas generales del pedido (opcional)',
                      hintText: 'Ej. Avisar por WhatsApp cuando esté lista',
                      prefixIcon: Icon(Icons.notes_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Foto de referencia de decoración (opcional)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: AppTheme.deepCocoa,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Sube la foto que mandó el cliente para asegurar la decoración correcta.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7A6354),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_fotoBytes != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _fotoBytes!,
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _pickFotoReferencia(ImageSource.gallery),
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: const Text('Cambiar foto'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                          ),
                          onPressed: () => setState(() {
                            _fotoBytes = null;
                            _fotoFileName = null;
                          }),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Quitar'),
                        ),
                      ],
                    ),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _pickFotoReferencia(ImageSource.gallery),
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: const Text('Galería'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _pickFotoReferencia(ImageSource.camera),
                            icon: const Icon(
                              Icons.camera_alt_outlined,
                              size: 18,
                            ),
                            label: const Text('Cámara'),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          FilledButton.icon(
            onPressed: _submitting ? null : _submitPedido,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _submitting
                  ? 'Guardando pedido...'
                  : 'Registrar pedido (${AppFormatters.currency(_totalPedido)})',
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.highlightColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: AppTheme.deepCocoa,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            fontSize: bold ? 15.5 : 14,
            color: highlightColor ?? AppTheme.deepCocoa,
          ),
        ),
      ],
    );
  }
}
