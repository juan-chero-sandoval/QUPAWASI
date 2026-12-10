import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/brand_surfaces.dart';
import '../../core/widgets/web_icon.dart';
import '../../data/remote/supabase_account_repository.dart';
import '../../domain/policies/institutional_account_policy.dart';

class ConnectedSignIn extends StatefulWidget {
  const ConnectedSignIn({
    super.key,
    required this.googleSignIn,
    this.authError,
    this.isOffline = false,
  });

  final Future<bool> Function() googleSignIn;
  final String? authError;
  final bool isOffline;

  @override
  State<ConnectedSignIn> createState() => _ConnectedSignInState();
}

class _ConnectedSignInState extends State<ConnectedSignIn> {
  String? _error;
  bool _busy = false;
  bool _googleOpened = false;

  Future<void> _google() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _googleOpened = false;
    });
    try {
      final opened = await widget.googleSignIn();
      if (!mounted) return;
      setState(() {
        _googleOpened = opened;
        if (!opened) _error = 'No se pudo abrir Google. Reintenta.';
      });
    } on AccountFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No se pudo abrir Google. Revisa la conexión y reintenta.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    return AppPage(
      title: 'Q’UPA WASI',
      simulated: false,
      bottomAction: FilledButton.icon(
        onPressed: _busy ? null : _google,
        icon: _busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const WebIcon(Icons.public, size: 20),
        label: Text(_busy ? 'Redirigiendo…' : 'Continuar con Google'),
      ),
      children: [
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [palette.iconBadge, palette.surface],
                    ),
                  ),
                  child: SvgPicture.asset(
                    'assets/branding/web-icon.svg',
                    width: 88,
                    height: 88,
                    semanticsLabel: 'QUPAWASI',
                  ),
                ),
              ),
              Text(
                'Bienvenido a Q´UPA WASI',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Center(
                child: StatusPill(
                  label: 'Usa tu cuenta @${InstitutionalAccountPolicy.domain}.',
                  icon: Icons.shield_outlined,
                ),
              ),
              Text(
                'Escanea los tachos del campus, acumula EcoPuntos y canjea recompensas.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textMuted, fontSize: 14),
              ),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm + 4),
                decoration: BoxDecoration(
                  color: palette.notice,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: palette.brand.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: WebIcon(
                        widget.isOffline
                            ? Icons.wifi_off_rounded
                            : Icons.info_outline,
                        size: 18,
                        color: palette.brand,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Se requiere conexión a Internet para iniciar sesión. Una vez dentro, podrás registrar tus reciclajes sin conexión.',
                        style: TextStyle(
                          color: palette.onNotice,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_googleOpened)
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm + 4),
                    decoration: BoxDecoration(
                      color: palette.notice,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Completa el acceso en el navegador y vuelve a la app.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.onNotice,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              if ((_error ?? widget.authError) case final error?)
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm + 4),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
