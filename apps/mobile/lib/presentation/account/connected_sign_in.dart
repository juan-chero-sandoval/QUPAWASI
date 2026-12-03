import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';

import 'package:flutter_svg/flutter_svg.dart';

import '../../domain/policies/institutional_account_policy.dart';
import '../../data/remote/supabase_account_repository.dart';

class ConnectedSignIn extends StatefulWidget {
  const ConnectedSignIn({
    super.key,
    required this.googleSignIn,
    this.authError,
  });

  final Future<bool> Function() googleSignIn;
  final String? authError;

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
  Widget build(BuildContext context) => AppPage(
    title: 'Q’UPA WASI',
    simulated: false,
    children: [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Center(
              child: SvgPicture.asset(
                'assets/branding/web-icon.svg',
                width: 100,
                height: 100,
                semanticsLabel: 'QUPAWASI',
              ),
            ),
            Text(
              'Bienvenido a Q´UPA WASI',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text(
              'Usa tu cuenta @${InstitutionalAccountPolicy.domain}.',
              textAlign: TextAlign.center,
            ),
            FilledButton(
              onPressed: _busy ? null : _google,
              child: Text(_busy ? 'Redirigiendo…' : 'Continuar con Google'),
            ),
            if (_googleOpened)
              Semantics(
                liveRegion: true,
                child: const Text(
                  'Completa el acceso en el navegador y vuelve a la app.',
                ),
              ),
            if ((_error ?? widget.authError) case final error?)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
