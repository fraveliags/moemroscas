import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme/app_theme.dart';
import '../utils/map_launcher.dart';

class PedidoMapWidget extends StatefulWidget {
  const PedidoMapWidget({
    super.key,
    this.selectedPoint,
    this.direccion,
    this.ubicacionUrl,
    this.interactive = true,
    this.searchingAddress = false,
    this.height = 210,
    this.onPointSelected,
    this.onSearchAddress,
  });

  final LatLng? selectedPoint;
  final String? direccion;
  final String? ubicacionUrl;
  final bool interactive;
  final bool searchingAddress;
  final double height;
  final ValueChanged<LatLng>? onPointSelected;
  final VoidCallback? onSearchAddress;

  static const LatLng defaultCenter = LatLng(19.4326, -99.1332);

  @override
  State<PedidoMapWidget> createState() => _PedidoMapWidgetState();
}

class _PedidoMapWidgetState extends State<PedidoMapWidget> {
  final MapController _mapController = MapController();

  @override
  void didUpdateWidget(covariant PedidoMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.selectedPoint;
    if (next != null && next != oldWidget.selectedPoint) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(next, 16);
        } catch (_) {
          // El controlador puede no estar listo todavía en el primer frame
        }
      });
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

  @override
  Widget build(BuildContext context) {
    final point = widget.selectedPoint;
    final initialCenter = point ?? PedidoMapWidget.defaultCenter;
    final initialZoom = point != null ? 16.0 : 12.0;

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

                // Indicador superior izquierdo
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
                            color: Colors.white.withValues(alpha: 0.92),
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
                              if (widget.searchingAddress)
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
                                      : (widget.interactive
                                          ? (point != null
                                              ? 'Ubicación fijada · Toca para mover'
                                              : 'Toca el mapa para fijar ubicación')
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
                    ],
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
                          : 'Busca el domicilio escrito o toca en el mapa',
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
                      icon: const Icon(Icons.my_location_outlined, size: 16),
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
