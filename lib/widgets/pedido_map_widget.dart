import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../utils/map_launcher.dart';

class MapPickResult {
  const MapPickResult({
    required this.coords,
    this.resolvedAddress,
  });

  final LatLng coords;
  final String? resolvedAddress;
}

class PedidoMapWidget extends StatefulWidget {
  const PedidoMapWidget({
    super.key,
    this.selectedPoint,
    this.currentLocation,
    this.cityHint,
    this.direccion,
    this.ubicacionUrl,
    this.interactive = true,
    this.searchingAddress = false,
    this.locatingUser = false,
    this.height = 240,
    this.onPointSelected,
    this.onSearchAddress,
    this.onCenterMyLocation,
    this.onFullScreenPicked,
  });

  final LatLng? selectedPoint;
  final LatLng? currentLocation;
  final String? cityHint;
  final String? direccion;
  final String? ubicacionUrl;
  final bool interactive;
  final bool searchingAddress;
  final bool locatingUser;
  final double height;
  final ValueChanged<LatLng>? onPointSelected;
  final VoidCallback? onSearchAddress;
  final VoidCallback? onCenterMyLocation;
  final ValueChanged<MapPickResult>? onFullScreenPicked;

  static const LatLng defaultCenter = LatLng(19.4326, -99.1332);

  @override
  State<PedidoMapWidget> createState() => _PedidoMapWidgetState();
}

class _PedidoMapWidgetState extends State<PedidoMapWidget> {
  final MapController _mapController = MapController();
  bool _mapReady = false;
  LatLng? _pendingMoveCenter;
  double? _pendingMoveZoom;

  void _safeMove(LatLng target, double zoom) {
    if (!_mapReady) {
      _pendingMoveCenter = target;
      _pendingMoveZoom = zoom;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.move(target, zoom);
      } catch (_) {}
    });
  }

  @override
  void didUpdateWidget(covariant PedidoMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextPoint = widget.selectedPoint;
    if (nextPoint != null && nextPoint != oldWidget.selectedPoint) {
      _safeMove(nextPoint, 16);
      return;
    }
    final nextCurrent = widget.currentLocation;
    if (nextPoint == null &&
        nextCurrent != null &&
        nextCurrent != oldWidget.currentLocation) {
      _safeMove(nextCurrent, 15);
    }
  }

  void _openInGoogleMaps() {
    MapLauncher.openLocation(
      context,
      ubicacionUrl: widget.ubicacionUrl,
      direccionEntrega: widget.direccion,
      coords: widget.selectedPoint,
    );
  }

  void _handleMyLocationTap() {
    final current = widget.currentLocation ?? DeviceLocationService.cachedCoords;
    if (current != null) {
      _safeMove(current, 16);
    }
    widget.onCenterMyLocation?.call();
  }

  Future<void> _openFullScreenPicker() async {
    final result = await Navigator.of(context).push<MapPickResult>(
      MaterialPageRoute<MapPickResult>(
        fullscreenDialog: true,
        builder: (_) => _FullScreenMapPickerPage(
          initialSelectedPoint: widget.selectedPoint,
          initialCurrentLocation:
              widget.currentLocation ?? DeviceLocationService.cachedCoords,
          initialAddress: widget.direccion ?? '',
          cityHint: widget.cityHint,
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (widget.onFullScreenPicked != null) {
      widget.onFullScreenPicked!(result);
    } else {
      widget.onPointSelected?.call(result.coords);
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = widget.selectedPoint;
    final current = widget.currentLocation ?? DeviceLocationService.cachedCoords;
    final initialCenter = point ?? current ?? PedidoMapWidget.defaultCenter;
    final initialZoom = point != null
        ? 16.0
        : (current != null ? 15.0 : 12.0);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderWarm),
        color: AppTheme.softSand,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widget.height,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: initialCenter,
                    initialZoom: initialZoom,
                    onMapReady: () {
                      _mapReady = true;
                      if (_pendingMoveCenter != null) {
                        final target = _pendingMoveCenter!;
                        final zoom = _pendingMoveZoom ?? 15.0;
                        _pendingMoveCenter = null;
                        _pendingMoveZoom = null;
                        _safeMove(target, zoom);
                      }
                    },
                    interactionOptions: InteractionOptions(
                      flags: widget.interactive
                          ? InteractiveFlag.all & ~InteractiveFlag.rotate
                          : InteractiveFlag.none,
                    ),
                    onTap: (_, latLng) {
                      if (widget.interactive) {
                        widget.onPointSelected?.call(latLng);
                      } else {
                        _openInGoogleMaps();
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.moemroscas',
                      errorTileCallback: (_, _, _) {},
                    ),
                    if (current != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: current,
                            width: 26,
                            height: 26,
                            child: const _CurrentLocationDot(),
                          ),
                        ],
                      ),
                    if (point != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: point,
                            width: 44,
                            height: 44,
                            alignment: Alignment.topCenter,
                            child: const Icon(
                              Icons.location_on,
                              size: 42,
                              color: Color(0xFFDC2626),
                              shadows: [
                                Shadow(
                                  blurRadius: 6,
                                  color: Colors.black38,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),

                // Indicador superior izquierdo y botón ampliar mapa
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: const [
                              BoxShadow(
                                blurRadius: 4,
                                color: Colors.black12,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.searchingAddress ||
                                  widget.locatingUser)
                                const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                Icon(
                                  point != null
                                      ? Icons.location_on
                                      : Icons.touch_app_outlined,
                                  size: 14,
                                  color: point != null
                                      ? const Color(0xFFDC2626)
                                      : AppTheme.primaryGold,
                                ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  widget.searchingAddress
                                      ? 'Buscando domicilio...'
                                      : widget.locatingUser
                                          ? 'Obteniendo tu ubicación...'
                                          : (widget.interactive
                                              ? (point != null
                                                  ? 'Pin fijado · Toca para mover'
                                                  : 'Toca el mapa para fijar el pin')
                                              : 'Toca para abrir en Google Maps'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.deepCocoa,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.interactive) ...[
                        const SizedBox(width: 6),
                        _MapOverlayIconButton(
                          tooltip: 'Ampliar mapa y buscar',
                          icon: Icons.open_in_full_rounded,
                          onPressed: _openFullScreenPicker,
                        ),
                      ],
                    ],
                  ),
                ),

                // Botón flotante Mi Ubicación (abajo izquierda)
                if (widget.interactive)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: _MapOverlayIconButton(
                      tooltip: 'Centrar en mi ubicación actual',
                      icon: Icons.my_location_rounded,
                      iconColor: const Color(0xFF2563EB),
                      loading: widget.locatingUser,
                      onPressed: _handleMyLocationTap,
                    ),
                  ),

                // Botón flotante para abrir directo en Google Maps
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.deepCocoa,
                      elevation: 2,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: _openInGoogleMaps,
                    icon: const Icon(
                      Icons.map_outlined,
                      size: 16,
                      color: AppTheme.primaryGold,
                    ),
                    label: const Text('Abrir Google Maps'),
                  ),
                ),
              ],
            ),
          ),

          // Barra inferior de acciones del mapa (modo creación de pedido)
          if (widget.interactive)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      point != null
                          ? 'Pin: ${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}'
                          : (current != null
                              ? 'Mapa centrado en tu zona · Toca o amplía'
                              : 'Busca el domicilio o toca en el mapa'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF7A6354),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.onSearchAddress != null) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: widget.searchingAddress
                          ? null
                          : widget.onSearchAddress,
                      icon: const Icon(Icons.search_rounded, size: 16),
                      label: const Text('Ubicar domicilio'),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CurrentLocationDot extends StatelessWidget {
  const _CurrentLocationDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF2563EB).withValues(alpha: 0.22),
      ),
      padding: const EdgeInsets.all(5),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF2563EB),
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [
            BoxShadow(
              blurRadius: 4,
              color: Colors.black26,
            ),
          ],
        ),
      ),
    );
  }
}

class _MapOverlayIconButton extends StatelessWidget {
  const _MapOverlayIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconColor = AppTheme.deepCocoa,
    this.loading = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color iconColor;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.96),
      elevation: 2,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, size: 19, color: iconColor),
      ),
    );
  }
}

class _FullScreenMapPickerPage extends StatefulWidget {
  const _FullScreenMapPickerPage({
    required this.initialSelectedPoint,
    required this.initialCurrentLocation,
    required this.initialAddress,
    this.cityHint,
  });

  final LatLng? initialSelectedPoint;
  final LatLng? initialCurrentLocation;
  final String initialAddress;
  final String? cityHint;

  @override
  State<_FullScreenMapPickerPage> createState() =>
      _FullScreenMapPickerPageState();
}

class _FullScreenMapPickerPageState extends State<_FullScreenMapPickerPage> {
  final MapController _mapController = MapController();
  late final TextEditingController _searchCtrl;
  Timer? _debounce;
  int _searchGeneration = 0;

  LatLng? _selectedPoint;
  LatLng? _currentLocation;
  String? _cityHint;
  String? _resolvedAddress;
  bool _searching = false;
  bool _locating = false;
  bool _resolvingPin = false;
  List<PlaceSuggestion> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _selectedPoint = widget.initialSelectedPoint;
    _currentLocation = widget.initialCurrentLocation;
    _cityHint = widget.cityHint ?? DeviceLocationService.cachedCity;
    _resolvedAddress = widget.initialAddress.trim().isEmpty
        ? null
        : widget.initialAddress.trim();
    _searchCtrl = TextEditingController(text: widget.initialAddress);

    if (_currentLocation == null) {
      _refreshCurrentLocation(moveIfNoPin: true);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshCurrentLocation({
    bool moveIfNoPin = false,
    bool forceMove = false,
    bool setAsPin = false,
  }) async {
    setState(() => _locating = true);
    final res = await DeviceLocationService.getCurrentLocation(
      requestPermission: true,
    );
    if (!mounted) return;
    setState(() => _locating = false);

    if (res.coords != null) {
      final coords = res.coords!;
      setState(() => _currentLocation = coords);
      if (forceMove || (moveIfNoPin && _selectedPoint == null)) {
        try {
          _mapController.move(coords, 16);
        } catch (_) {}
      }
      if (setAsPin) {
        await _selectPin(coords, moveCamera: true);
      }
      if (_cityHint == null) {
        final rev = await MapLauncher.reverseGeocode(coords);
        if (mounted && rev?.city != null) {
          _cityHint = rev!.city;
          await DeviceLocationService.saveCityHint(rev.city);
        }
      }
    } else if (res.errorMessage != null && (forceMove || setAsPin)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.errorMessage!)),
      );
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 420), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 3) return;
    final gen = ++_searchGeneration;
    setState(() => _searching = true);
    final results = await MapLauncher.searchPlaces(
      trimmed,
      proximity: _currentLocation ?? _selectedPoint,
      cityHint: _cityHint,
      limit: 6,
    );
    if (!mounted || gen != _searchGeneration) return;
    setState(() {
      _suggestions = results;
      _searching = false;
    });
  }

  Future<void> _selectSuggestion(PlaceSuggestion item) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedPoint = item.coords;
      _resolvedAddress = item.fullAddress;
      _searchCtrl.text = item.fullAddress;
      _suggestions = const [];
    });
    try {
      _mapController.move(item.coords, 16.5);
    } catch (_) {}
  }

  Future<void> _selectPin(LatLng coords, {bool moveCamera = false}) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedPoint = coords;
      _suggestions = const [];
      _resolvingPin = true;
    });
    if (moveCamera) {
      try {
        _mapController.move(coords, 16.5);
      } catch (_) {}
    }
    final rev = await MapLauncher.reverseGeocode(coords);
    if (!mounted) return;
    setState(() {
      _resolvingPin = false;
      if (rev != null && rev.formattedAddress.isNotEmpty) {
        _resolvedAddress = rev.formattedAddress;
      }
    });
  }

  void _zoomBy(double delta) {
    try {
      final cam = _mapController.camera;
      final nextZoom = (cam.zoom + delta).clamp(4.0, 19.0);
      _mapController.move(cam.center, nextZoom);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter =
        _selectedPoint ?? _currentLocation ?? PedidoMapWidget.defaultCenter;
    final initialZoom =
        _selectedPoint != null ? 16.0 : (_currentLocation != null ? 15.0 : 12.0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Seleccionar ubicación'),
        actions: [
          TextButton.icon(
            onPressed: _locating
                ? null
                : () => _refreshCurrentLocation(
                      forceMove: true,
                      setAsPin: true,
                    ),
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Usar donde estoy'),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: initialZoom,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onTap: (_, latLng) => _selectPin(latLng),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.moemroscas',
                errorTileCallback: (_, _, _) {},
              ),
              if (_currentLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentLocation!,
                      width: 28,
                      height: 28,
                      child: const _CurrentLocationDot(),
                    ),
                  ],
                ),
              if (_selectedPoint != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selectedPoint!,
                      width: 48,
                      height: 48,
                      alignment: Alignment.topCenter,
                      child: const Icon(
                        Icons.location_on,
                        size: 46,
                        color: Color(0xFFDC2626),
                        shadows: [
                          Shadow(
                            blurRadius: 6,
                            color: Colors.black38,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // Barra de búsqueda con sugerencias
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(14),
                  color: Colors.white,
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onChanged: _onSearchChanged,
                    onSubmitted: _runSearch,
                    decoration: InputDecoration(
                      hintText: 'Buscar calle, colonia, lugar o pegar link...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      suffixIcon: _searching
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
                          : (_searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _suggestions = const []);
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null),
                    ),
                  ),
                ),
                if (_suggestions.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(maxHeight: 260),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          blurRadius: 10,
                          color: Colors.black26,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: _suggestions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = _suggestions[index];
                        final dist = item.formattedDistance;
                        return ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.location_on_outlined,
                            color: AppTheme.primaryGold,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            item.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: dist != null
                              ? Text(
                                  dist,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF7A6354),
                                  ),
                                )
                              : null,
                          onTap: () => _selectSuggestion(item),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Controles de zoom + Mi ubicación (derecha)
          Positioned(
            right: 12,
            bottom: 148,
            child: Column(
              children: [
                _MapOverlayIconButton(
                  tooltip: 'Acercar',
                  icon: Icons.add_rounded,
                  onPressed: () => _zoomBy(1),
                ),
                const SizedBox(height: 8),
                _MapOverlayIconButton(
                  tooltip: 'Alejar',
                  icon: Icons.remove_rounded,
                  onPressed: () => _zoomBy(-1),
                ),
                const SizedBox(height: 12),
                _MapOverlayIconButton(
                  tooltip: 'Centrar en mi ubicación',
                  icon: Icons.my_location_rounded,
                  iconColor: const Color(0xFF2563EB),
                  loading: _locating,
                  onPressed: () => _refreshCurrentLocation(forceMove: true),
                ),
              ],
            ),
          ),

          // Panel inferior con dirección detectada y botón confirmar
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(16),
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            color: Color(0xFFDC2626),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _resolvingPin
                                ? const Text(
                                    'Obteniendo dirección del punto...',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF7A6354),
                                    ),
                                  )
                                : Text(
                                    _selectedPoint == null
                                        ? 'Toca cualquier punto del mapa o busca una dirección arriba'
                                        : (_resolvedAddress ??
                                            '${_selectedPoint!.latitude.toStringAsFixed(5)}, ${_selectedPoint!.longitude.toStringAsFixed(5)}'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.deepCocoa,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _selectedPoint == null
                            ? null
                            : () {
                                Navigator.of(context).pop(
                                  MapPickResult(
                                    coords: _selectedPoint!,
                                    resolvedAddress: _resolvedAddress,
                                  ),
                                );
                              },
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('Confirmar esta ubicación'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
