import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_modal_sheet.dart';
import '../../domain/entities/app_preferences.dart';
import '../settings/app_settings_view_model.dart';

Future<void> showAliasDialog(BuildContext context) {
  final alias = context.read<AppSettingsViewModel>().alias;
  return showAppModalSheet<void>(
    context: context,
    builder: (_) => _AliasSheet(initial: alias),
  );
}

class _AliasSheet extends StatefulWidget {
  const _AliasSheet({required this.initial});

  final String initial;

  @override
  State<_AliasSheet> createState() => _AliasSheetState();
}

class _AliasSheetState extends State<_AliasSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = await context.read<AppSettingsViewModel>().setAlias(
      _controller.text,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = context.select<AppSettingsViewModel, bool>(
      (vm) => vm.isSaving,
    );
    return AppModalSheet(
      title: 'Editar alias',
      subtitle: 'Visible solo en este dispositivo',
      icon: Icons.edit_outlined,
      canClose: !isSaving,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: isSaving ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: FilledButton(
              onPressed: isSaving ? null : _save,
              child: Text(isSaving ? 'Guardando…' : 'Guardar'),
            ),
          ),
        ],
      ),
      child: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: LocalAlias.maxLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: 'Nombre',
          helperText: 'No uses tu nombre completo ni tu código.',
          errorText: _error,
        ),
      ),
    );
  }
}
