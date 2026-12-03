import '../../core/widgets/web_icon.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_toast.dart';
import '../../domain/entities/remote_catalog.dart';
import 'connected_catalog_view_model.dart';

class ConnectedCatalogView extends StatefulWidget {
  const ConnectedCatalogView({super.key, required this.repository});
  final RemoteCatalogRepository repository;
  @override
  State<ConnectedCatalogView> createState() => _ConnectedCatalogViewState();
}

class _ConnectedCatalogViewState extends State<ConnectedCatalogView> {
  late final _vm = ConnectedCatalogListViewModel(widget.repository)..load();
  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _edit([String? id]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        settings: RouteSettings(name: '/admin/${_vm.kind.name}/${id ?? 'new'}'),
        builder: (_) => ConnectedCatalogForm(
          repository: widget.repository,
          kind: _vm.kind,
          id: id,
        ),
      ),
    );
    if (mounted) await _vm.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) => AppPage(
      title: 'Administración',
      simulated: false,
      showBack: true,
      actions: [
        IconButton(
          tooltip: 'Actualizar catálogo',
          onPressed: _vm.loading ? null : _vm.load,
          icon: const WebIcon(Icons.refresh),
        ),
      ],
      bottomAction: FilledButton.icon(
        onPressed: _vm.loading ? null : () => _edit(),
        icon: const WebIcon(Icons.add),
        label: Text(
          _vm.kind == RemoteCatalogKind.points
              ? 'Nuevo tacho'
              : 'Nueva recompensa',
        ),
      ),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final kind in RemoteCatalogKind.values)
              ChoiceChip(
                label: Text(
                  kind == RemoteCatalogKind.points ? 'Tachos' : 'Recompensas',
                ),
                selected: _vm.kind == kind,
                onSelected: _vm.loading ? null : (_) => _vm.load(kind),
              ),
          ],
        ),
        if (_vm.loading)
          const LinearProgressIndicator(semanticsLabel: 'Cargando catálogo'),
        if (_vm.error case final error?) ...[
          Text(error),
          TextButton(onPressed: _vm.load, child: const Text('Reintentar')),
        ] else if (!_vm.loading && _vm.items.isEmpty)
          const Text('El catálogo está vacío.'),
        for (final item in _vm.items)
          ListTile(
            title: Text(item.title),
            subtitle: Text(item.enabled ? 'Activo' : 'Desactivado'),
            trailing: const WebIcon(Icons.chevron_right),
            onTap: () => _edit(item.id),
          ),
      ],
    ),
  );
}

class ConnectedCatalogForm extends StatefulWidget {
  const ConnectedCatalogForm({
    super.key,
    required this.repository,
    required this.kind,
    this.id,
  });
  final RemoteCatalogRepository repository;
  final RemoteCatalogKind kind;
  final String? id;
  @override
  State<ConnectedCatalogForm> createState() => _ConnectedCatalogFormState();
}

class _ConnectedCatalogFormState extends State<ConnectedCatalogForm> {
  late final _vm = ConnectedCatalogViewModel(
    widget.repository,
    widget.kind,
    id: widget.id,
  );
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  bool _filled = false;
  bool _enabled = true;
  String _category = '';
  String? _validationError;
  bool get _point => widget.kind == RemoteCatalogKind.points;
  @override
  void initState() {
    super.initState();
    for (final field in [
      'name',
      'note',
      'hours',
      'lat',
      'lng',
      'title',
      'detail',
      'partner',
      'cost',
      'stock',
    ]) {
      _fields[field] = TextEditingController();
    }
    _vm.addListener(_sync);
    _vm.load();
  }

  void _sync() {
    if (_filled || _vm.loading || _vm.error != null || _vm.missing) return;
    final values = _vm.item?.values ?? {};
    for (final field in _fields.keys) {
      _fields[field]!.text = values[field]?.toString() ?? '';
    }
    _enabled = values['enabled'] as bool? ?? true;
    final category = values['category_id'] as String?;
    _category = _vm.categories.containsKey(category) ? category! : '';
    _filled = true;
  }

  @override
  void dispose() {
    _vm.removeListener(_sync);
    _vm.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _text(String field) => _fields[field]!.text.trim();
  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _validationError = null);
    try {
      double? coordinate(String field) {
        if (_text(field).isEmpty) return null;
        final value = double.tryParse(_text(field));
        if (value == null) {
          throw const FormatException('Las coordenadas deben ser números.');
        }
        return value;
      }

      final input = RemoteCatalogInput(widget.kind, {
        'enabled': _enabled,
        if (_point) ...{
          'name': _text('name'),
          'note': _text('note'),
          'hours': _text('hours'),
          'lat': coordinate('lat'),
          'lng': coordinate('lng'),
        } else ...{
          'title': _text('title'),
          'detail': _text('detail'),
          'partner': _text('partner'),
          'cost': int.tryParse(_text('cost')) ?? -1,
          'stock': _text('stock').isEmpty
              ? null
              : int.tryParse(_text('stock')) ?? -1,
          'category_id': _category.isEmpty ? null : _category,
        },
      });
      if (await _vm.save(input) && mounted) Navigator.pop(context, true);
    } on FormatException catch (error) {
      setState(() => _validationError = error.message);
    }
  }

  Future<void> _delete() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Eliminar del catálogo?'),
        content: const Text(
          'Si tiene historial, se desactivará para conservar los registros existentes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    if (await _vm.delete() && mounted) {
      AppToast.success(
        context,
        _vm.deactivated
            ? 'Desactivado; historial conservado'
            : 'Eliminado del catálogo',
      );
      Navigator.pop(context, true);
    }
  }

  Widget _field(
    String field,
    String label, {
    bool number = false,
    bool required = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: TextFormField(
      controller: _fields[field],
      enabled: !_vm.working,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.text,
      maxLength: number
          ? 30
          : field == 'name' || field == 'title'
          ? 100
          : 500,
      decoration: InputDecoration(labelText: label),
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? 'Completa este campo.'
          : null,
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) => PopScope(
      canPop: !_vm.working,
      child: AppPage(
        title:
            '${widget.id == null ? 'Nuevo' : 'Editar'} ${_point ? 'tacho' : 'premio'}',
        simulated: false,
        showBack: true,
        bottomAction: _filled && !_vm.missing
            ? FilledButton(
                onPressed: _vm.working ? null : _save,
                child: Text(_vm.working ? 'Guardando…' : 'Guardar'),
              )
            : null,
        children: [
          if (_vm.loading || _vm.working)
            const LinearProgressIndicator(
              semanticsLabel: 'Procesando catálogo',
            ),
          if (_vm.error case final error?) ...[
            Text(error),
            if (!_filled)
              TextButton(
                onPressed: _vm.loading ? null : _vm.load,
                child: const Text('Reintentar'),
              ),
          ],
          if (_vm.missing) const Text('Este elemento ya no existe.'),
          if (_filled && !_vm.missing)
            Form(
              key: _form,
              child: Column(
                children: [
                  if (_validationError case final error?)
                    Semantics(liveRegion: true, child: Text(error)),
                  if (_point) ...[
                    _field('name', 'Nombre', required: true),
                    _field('note', 'Descripción'),
                    _field('hours', 'Horario'),
                    _field('lat', 'Latitud (opcional)', number: true),
                    _field('lng', 'Longitud (opcional)', number: true),
                  ] else ...[
                    _field('title', 'Nombre', required: true),
                    _field('detail', 'Descripción'),
                    _field('partner', 'Aliado'),
                    _field(
                      'cost',
                      'Costo en EcoPuntos',
                      number: true,
                      required: true,
                    ),
                    _field('stock', 'Stock (vacío: sin límite)', number: true),
                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Categoría'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Sin categoría'),
                        ),
                        for (final entry in _vm.categories.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                      ],
                      onChanged: _vm.working
                          ? null
                          : (value) => setState(() => _category = value ?? ''),
                    ),
                  ],
                  SwitchListTile(
                    title: const Text('Activo'),
                    value: _enabled,
                    onChanged: _vm.working
                        ? null
                        : (value) => setState(() => _enabled = value),
                  ),
                  if (widget.id != null)
                    TextButton.icon(
                      onPressed: _vm.working ? null : _delete,
                      icon: const WebIcon(Icons.delete_outline),
                      label: const Text('Eliminar del catálogo'),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
