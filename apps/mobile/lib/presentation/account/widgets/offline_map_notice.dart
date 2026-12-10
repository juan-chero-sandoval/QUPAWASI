import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/web_icon.dart';

/// Aviso superpuesto dentro del área del mapa cuando no hay conexión a Internet
/// para evitar que el contenedor sin mosaicos parezca roto o sin cargar.
class OfflineMapNotice extends StatelessWidget {
  const OfflineMapNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Positioned(
      left: 12,
      right: 12,
      bottom: 12,
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + 4,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: palette.surface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: WebIcon(
                  Icons.wifi_off_rounded,
                  size: 18,
                  color: palette.brand,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Mapa geográfico no disponible sin conexión a Internet.',
                      style: TextStyle(
                        color: palette.text,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Puedes consultar la lista de tachos y usar el botón de escaneo.',
                      style: TextStyle(color: palette.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
