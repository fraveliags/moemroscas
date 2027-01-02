import 'package:flutter/material.dart';

import '../config/app_security.dart';
import '../theme/app_theme.dart';

/// Vista reutilizable de bloqueo por clave de administrador para secciones
/// sensibles (Inventario, Vendedores, Catálogo).
class AdminPinLockView extends StatefulWidget {
  const AdminPinLockView({
    super.key,
    required this.fieldKey,
    required this.subtitle,
    required this.buttonLabel,
    required this.onUnlocked,
  });

  final Key fieldKey;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onUnlocked;

  @override
  State<AdminPinLockView> createState() => _AdminPinLockViewState();
}

class _AdminPinLockViewState extends State<AdminPinLockView> {
  final TextEditingController _pinCtrl = TextEditingController();
  bool _obscurePin = true;
  String? _pinError;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  void _tryUnlock() {
    final entered = _pinCtrl.text.trim();
    if (entered.isEmpty) {
      setState(() => _pinError = 'Ingresa la clave de acceso.');
      return;
    }
    if (AppSecurity.validateAdminPin(entered)) {
      FocusScope.of(context).unfocus();
      _pinCtrl.clear();
      setState(() => _pinError = null);
      widget.onUnlocked();
    } else {
      setState(() => _pinError = 'Clave incorrecta. Intenta de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  Text(
                    widget.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF7A6354),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    key: widget.fieldKey,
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
                    onSubmitted: (_) => _tryUnlock(),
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
                    onPressed: _tryUnlock,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: Text(widget.buttonLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
