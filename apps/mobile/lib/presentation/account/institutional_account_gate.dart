import '../../core/widgets/web_icon.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../domain/policies/institutional_account_policy.dart';

/// Do not construct account services until the session passes the domain check.
class InstitutionalAccountGate extends StatefulWidget {
  const InstitutionalAccountGate({
    super.key,
    required this.email,
    required this.onSignOut,
    required this.builder,
  });

  final String? email;
  final Future<void> Function() onSignOut;
  final WidgetBuilder builder;

  @override
  State<InstitutionalAccountGate> createState() =>
      _InstitutionalAccountGateState();
}

class _InstitutionalAccountGateState extends State<InstitutionalAccountGate> {
  bool _busy = false;
  String? _error;

  Future<void> _changeAccount() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSignOut();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo cerrar la sesión. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (InstitutionalAccountPolicy.allows(widget.email)) {
      return widget.builder(context);
    }
    final scheme = Theme.of(context).colorScheme;
    return AppPage(
      title: 'Cuenta no institucional',
      simulated: false,
      children: [
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              const Center(
                child: IconBadge(icon: Icons.warning_amber_rounded, size: 56),
              ),
              Text(
                'Q´UPA WASI UNP es solo para cuentas @${InstitutionalAccountPolicy.domain}. Iniciaste sesión con ${widget.email ?? 'una cuenta sin correo'}.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              if (_error != null)
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm + 4),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _error!,
                    semanticsLabel: _error,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              FilledButton.icon(
                onPressed: _busy ? null : _changeAccount,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const WebIcon(Icons.logout),
                label: Text(
                  _busy
                      ? 'Cerrando sesión…'
                      : 'Cerrar sesión y usar otra cuenta',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
