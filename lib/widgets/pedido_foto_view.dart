import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PedidoFotoView extends StatelessWidget {
  const PedidoFotoView({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;

  Uint8List? _tryDecodeDataUri(String value) {
    if (!value.startsWith('data:')) return null;
    final commaIdx = value.indexOf(',');
    if (commaIdx == -1) return null;
    try {
      return base64Decode(value.substring(commaIdx + 1));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final memoryBytes = _tryDecodeDataUri(url);

    Widget imageWidget;
    if (memoryBytes != null) {
      imageWidget = Image.memory(
        memoryBytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _errorPlaceholder(),
      );
    } else {
      imageWidget = Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: width,
            height: height,
            color: AppTheme.softSand,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
        errorBuilder: (_, _, _) => _errorPlaceholder(),
      );
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: imageWidget,
    );
  }

  Widget _errorPlaceholder() {
    return Container(
      width: width,
      height: height,
      color: AppTheme.softSand,
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Color(0xFF7A6354)),
          SizedBox(height: 4),
          Text(
            'No se pudo cargar la foto',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF7A6354)),
          ),
        ],
      ),
    );
  }
}

void showPedidoFotoDialog(
  BuildContext context, {
  required String url,
  String? title,
}) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.black,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title ?? 'Foto de referencia',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: PedidoFotoView(
                url: url,
                fit: BoxFit.contain,
                borderRadius: BorderRadius.zero,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}
