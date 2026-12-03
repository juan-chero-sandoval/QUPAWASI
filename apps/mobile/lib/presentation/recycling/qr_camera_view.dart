import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/connection_status_chip.dart';
import '../../core/widgets/web_icon.dart';

/// Escáner QR a pantalla completa estilo Yape:
/// visor centrado con esquinas luminosas, fondo oscurecido, controles
/// flotantes de volver/linterna y guía inferior sin obstruir la cámara.
class QrCameraView extends StatefulWidget {
  const QrCameraView({super.key, this.simulated = true, this.scannerBuilder});

  final bool simulated;

  /// Permite sustituir la vista nativa de cámara en pruebas de widget.
  final Widget Function(
    BuildContext context,
    Rect scanWindow,
    void Function(String raw) onCodeDetected,
  )?
  scannerBuilder;

  @override
  State<QrCameraView> createState() => _QrCameraViewState();
}

class _QrCameraViewState extends State<QrCameraView>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final controller = MobileScannerController(
    autoStart: false,
    formats: [BarcodeFormat.qrCode],
  );
  late final AnimationController _scanLineController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  bool finished = false;
  bool _torchOn = false;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.scannerBuilder == null) {
      unawaited(start());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _scanLineController.stop();
    } else if (!_scanLineController.isAnimating && error == null) {
      _scanLineController.repeat(reverse: true);
    }
  }

  Future<void> start() async {
    try {
      await controller.start();
      if (mounted && !MediaQuery.disableAnimationsOf(context)) {
        _scanLineController.repeat(reverse: true);
      }
    } catch (_) {
      if (mounted) {
        _scanLineController.stop();
        setState(
          () => error = 'No se pudo activar la cámara. Revisa el permiso en Ajustes y reintenta.',
        );
      }
    }
  }

  Future<void> _toggleTorch() async {
    if (widget.scannerBuilder != null) {
      setState(() => _torchOn = !_torchOn);
      return;
    }
    try {
      await controller.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = controller.value.torchState == TorchState.on);
      }
    } catch (_) {
      // Algunos dispositivos o emuladores no cuentan con flash físico.
    }
  }

  void _handleCode(String raw) {
    if (finished) return;
    finished = true;
    _scanLineController.stop();
    if (widget.scannerBuilder == null) {
      unawaited(controller.stop());
    }
    Navigator.of(context).pop(raw);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.scannerBuilder != null) return;
    // El diálogo de permiso también genera inactive. No reiniciar sin permiso.
    if (!controller.value.hasCameraPermission) return;
    if (state == AppLifecycleState.resumed && !finished) {
      unawaited(start());
    } else if (state != AppLifecycleState.resumed) {
      _scanLineController.stop();
      unawaited(controller.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanLineController.dispose();
    unawaited(controller.dispose());
    super.dispose();
  }

  Rect _computeScanWindow(Size size) {
    final shortest = math.min(size.width, size.height);
    final box = (shortest * 0.68).clamp(180.0, 290.0);
    final top = ((size.height - box) * 0.42)
        .clamp(76.0, math.max(76.0, size.height - box - 140))
        .toDouble();
    final left = (size.width - box) / 2;
    return Rect.fromLTWH(left, top, box, box);
  }

  @override
  Widget build(BuildContext context) {
    const darkSurface = Color(0xFF07130E);
    const panelSurface = Color(0xE60E2119);
    final accent = AppPalette.light.accent;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: darkSurface,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final scanWindow = _computeScanWindow(size);
            final compactHeight = size.height < 520;

            return Stack(
              fit: StackFit.expand,
              children: [
                if (error != null)
                  ColoredBox(
                    color: darkSurface,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: _CameraErrorCard(
                          message: error!,
                          onRetry: () {
                            setState(() => error = null);
                            unawaited(start());
                          },
                        ),
                      ),
                    ),
                  )
                else if (widget.scannerBuilder != null)
                  widget.scannerBuilder!(context, scanWindow, _handleCode)
                else
                  MobileScanner(
                    controller: controller,
                    scanWindow: scanWindow,
                    errorBuilder: (context, exception) => ColoredBox(
                      color: darkSurface,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: _CameraErrorCard(
                            message: 'Cámara no disponible. Habilita el permiso de cámara en Ajustes y reintenta.',
                            onRetry: () {
                              setState(() => error = null);
                              unawaited(start());
                            },
                          ),
                        ),
                      ),
                    ),
                    onDetect: (capture) {
                      final raw = capture.barcodes
                          .map((b) => b.rawValue)
                          .whereType<String>()
                          .firstOrNull;
                      if (raw != null) _handleCode(raw);
                    },
                  ),
                if (error == null)
                  IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _scanLineController,
                      builder: (context, _) => CustomPaint(
                        size: size,
                        painter: _YapeQrOverlayPainter(
                          scanWindow: scanWindow,
                          accent: accent,
                          scanProgress: reduceMotion
                              ? 0.5
                              : _scanLineController.value,
                          showScanLine: !reduceMotion,
                        ),
                      ),
                    ),
                  ),
                // Barra superior flotante transparente.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          _ScannerCircleButton(
                            tooltip: 'Volver',
                            icon: Icons.arrow_back,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          const Expanded(
                            child: Text(
                              'Escanear QR',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Outfit',
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          if (widget.simulated) ...[
                            const ConnectionStatusChip(),
                            const SizedBox(width: 4),
                          ],
                          ValueListenableBuilder<MobileScannerState>(
                            valueListenable: controller,
                            builder: (context, state, _) {
                              final active = widget.scannerBuilder != null
                                  ? _torchOn
                                  : state.torchState == TorchState.on;
                              return _ScannerCircleButton(
                                tooltip: active
                                    ? 'Apagar linterna'
                                    : 'Encender linterna',
                                icon: active
                                    ? Icons.flash_on_rounded
                                    : Icons.flash_off_rounded,
                                highlighted: active,
                                onPressed: _toggleTorch,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Panel inferior flotante estilo Yape.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.screen,
                            AppSpacing.sm,
                            AppSpacing.screen,
                            compactHeight ? AppSpacing.sm : AppSpacing.lg,
                          ),
                          child: Container(
                            padding: EdgeInsets.all(
                              compactHeight ? AppSpacing.sm + 4 : AppSpacing.md,
                            ),
                            decoration: BoxDecoration(
                              color: panelSurface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: ExcludeSemantics(
                                        child: WebIcon(
                                          Icons.qr_code_scanner_rounded,
                                          size: 20,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Centra el QR del tacho',
                                            style: TextStyle(
                                              fontFamily: 'Outfit',
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                          if (!compactHeight)
                                            Text(
                                              'La lectura es automática al enfocar el código.',
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: Colors.white.withValues(
                                                  alpha: 0.80,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm + 4),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    ValueListenableBuilder<MobileScannerState>(
                                      valueListenable: controller,
                                      builder: (context, state, _) {
                                        final active =
                                            widget.scannerBuilder != null
                                            ? _torchOn
                                            : state.torchState == TorchState.on;
                                        return OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: active
                                                ? AppPalette.light.onAccent
                                                : Colors.white,
                                            backgroundColor: active
                                                ? accent
                                                : Colors.white.withValues(
                                                    alpha: 0.08,
                                                  ),
                                            side: BorderSide(
                                              color: active
                                                  ? accent
                                                  : Colors.white.withValues(
                                                      alpha: 0.28,
                                                    ),
                                            ),
                                            minimumSize: const Size(48, 48),
                                          ),
                                          onPressed: _toggleTorch,
                                          icon: Icon(
                                            active
                                                ? Icons.flashlight_on_rounded
                                                : Icons.flashlight_off_rounded,
                                            size: 18,
                                          ),
                                          label: Text(
                                            active
                                                ? 'Linterna activa'
                                                : 'Linterna',
                                          ),
                                        );
                                      },
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor: Colors.white
                                            .withValues(alpha: 0.08),
                                        side: BorderSide(
                                          color: Colors.white.withValues(
                                            alpha: 0.28,
                                          ),
                                        ),
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: () {
                                        setState(() => error = null);
                                        if (widget.scannerBuilder == null) {
                                          unawaited(start());
                                        }
                                      },
                                      icon: const WebIcon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                      label: const Text('Reintentar cámara'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ScannerCircleButton extends StatelessWidget {
  const _ScannerCircleButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.highlighted = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final accent = AppPalette.light.accent;
    return Material(
      color: highlighted ? accent : Colors.black.withValues(alpha: 0.48),
      shape: CircleBorder(
        side: BorderSide(
          color: highlighted ? accent : Colors.white.withValues(alpha: 0.22),
        ),
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        color: highlighted ? AppPalette.light.onAccent : Colors.white,
        icon: WebIcon(
          icon,
          size: 22,
          color: highlighted ? AppPalette.light.onAccent : Colors.white,
        ),
      ),
    );
  }
}

class _CameraErrorCard extends StatelessWidget {
  const _CameraErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final accent = AppPalette.light.accent;
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: const Color(0xFF10251C),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
            ),
            child: ExcludeSemantics(
              child: WebIcon(
                Icons.camera_alt_outlined,
                color: accent,
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: AppPalette.light.onAccent,
            ),
            onPressed: onRetry,
            icon: const WebIcon(Icons.refresh_rounded),
            label: const Text('Activar cámara'),
          ),
        ],
      ),
    );
  }
}

class _YapeQrOverlayPainter extends CustomPainter {
  const _YapeQrOverlayPainter({
    required this.scanWindow,
    required this.accent,
    required this.scanProgress,
    required this.showScanLine,
  });

  final Rect scanWindow;
  final Color accent;
  final double scanProgress;
  final bool showScanLine;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = Radius.circular(24);
    final cutout = RRect.fromRectAndRadius(scanWindow, radius);

    // Máscara oscura exterior con ventana transparente centrada.
    final scrimPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(cutout),
    );
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.62),
    );

    // Borde sutil del marco de enfoque.
    canvas.drawRRect(
      cutout,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Esquinas luminosas estilo Yape.
    final cornerLength = (scanWindow.width * 0.14).clamp(24.0, 38.0);
    const cornerRadius = 22.0;
    final bracketPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    final l = scanWindow.left;
    final t = scanWindow.top;
    final r = scanWindow.right;
    final b = scanWindow.bottom;

    // Superior izquierda
    canvas.drawPath(
      Path()
        ..moveTo(l, t + cornerLength)
        ..lineTo(l, t + cornerRadius)
        ..quadraticBezierTo(l, t, l + cornerRadius, t)
        ..lineTo(l + cornerLength, t),
      bracketPaint,
    );
    // Superior derecha
    canvas.drawPath(
      Path()
        ..moveTo(r - cornerLength, t)
        ..lineTo(r - cornerRadius, t)
        ..quadraticBezierTo(r, t, r, t + cornerRadius)
        ..lineTo(r, t + cornerLength),
      bracketPaint,
    );
    // Inferior izquierda
    canvas.drawPath(
      Path()
        ..moveTo(l, b - cornerLength)
        ..lineTo(l, b - cornerRadius)
        ..quadraticBezierTo(l, b, l + cornerRadius, b)
        ..lineTo(l + cornerLength, b),
      bracketPaint,
    );
    // Inferior derecha
    canvas.drawPath(
      Path()
        ..moveTo(r - cornerLength, b)
        ..lineTo(r - cornerRadius, b)
        ..quadraticBezierTo(r, b, r, b - cornerRadius)
        ..lineTo(r, b - cornerLength),
      bracketPaint,
    );

    // Línea láser animada dentro del visor (desactivada con movimiento reducido).
    if (showScanLine) {
      final inset = 16.0;
      final y =
          scanWindow.top +
          inset +
          (scanWindow.height - inset * 2) * scanProgress;
      final lineRect = Rect.fromLTWH(
        scanWindow.left + inset,
        y - 1.5,
        scanWindow.width - inset * 2,
        3,
      );
      final linePaint = Paint()
        ..shader = LinearGradient(
          colors: [
            accent.withValues(alpha: 0.0),
            accent.withValues(alpha: 0.95),
            accent.withValues(alpha: 0.0),
          ],
        ).createShader(lineRect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(lineRect, const Radius.circular(2)),
        linePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_YapeQrOverlayPainter oldDelegate) =>
      oldDelegate.scanWindow != scanWindow ||
      oldDelegate.accent != accent ||
      oldDelegate.scanProgress != scanProgress ||
      oldDelegate.showScanLine != showScanLine;
}
