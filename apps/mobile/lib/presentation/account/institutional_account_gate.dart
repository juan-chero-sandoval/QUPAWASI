import '../../core/widgets/web_icon.dart';

import 'package:flutter/material.dart';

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
    return AppPage(
      title: 'Cuenta no institucional',
      simulated: false,
      children: [
        const WebIcon(Icons.warning_amber_rounded, size: 40),
        Text(
          'Q´UPA WASI UNP es solo para cuentas @${InstitutionalAccountPolicy.domain}. Iniciaste sesión con ${widget.email ?? 'una cuenta sin correo'}.',
        ),
        if (_error != null) Text(_error!, semanticsLabel: _error),
        FilledButton(
          onPressed: _busy ? null : _changeAccount,
          child: Text(
            _busy ? 'Cerrando sesión…' : 'Cerrar sesión y usar otra cuenta',
          ),
        ),
      ],
    );
  }
}
