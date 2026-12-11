import '../../core/widgets/web_icon.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_modal_sheet.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/brand_surfaces.dart';
import '../../core/widgets/state_message.dart';
import '../../domain/entities/remote_catalog.dart';
import '../common/confirm_local.dart';
import 'connected_catalog_view_model.dart';
import 'widgets/reward_icon_options.dart';
import 'widgets/reward_category_icon.dart';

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
    final saved = await showAppModalSheet<bool>(
      context: context,
      routeSettings: RouteSettings(
        name: '/admin/${_vm.kind.name}/${id ?? 'new'}',
      ),
      builder: (_) => ConnectedCatalogForm(
        repository: widget.repository,
        kind: _vm.kind,
        id: id,
        asModal: true,
      ),
    );
    if (mounted && saved == true) {
      await _vm.load();
    } else if (mounted) {
      await _vm.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final isPoints = _vm.kind == RemoteCatalogKind.points;
        return AppPage(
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
            label: Text(isPoints ? 'Nuevo tacho' : 'Nueva recompensa'),
          ),
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final kind in RemoteCatalogKind.values)
                  ChoiceChip(
                    avatar: WebIcon(
                      kind == RemoteCatalogKind.points
                          ? Icons.location_on_outlined
                          : Icons.card_giftcard_outlined,
                      size: 18,
                    ),
                    label: Text(
                      kind == RemoteCatalogKind.points
                          ? 'Tachos'
                          : 'Recompensas',
                    ),
                    selected: _vm.kind == kind,
                    onSelected: _vm.loading ? null : (_) => _vm.load(kind),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (_vm.loading)
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.md),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Cargando catálogo',
                ),
              ),
            if (_vm.error case final error?)
              StateMessage(
                icon: Icons.error_outline,
                title: 'No se pudo cargar',
                message: error,
                actionLabel: 'Reintentar',
                onAction: _vm.load,
              )
            else if (!_vm.loading && _vm.items.isEmpty)
              StateMessage(
                icon: isPoints
                    ? Icons.location_on_outlined
                    : Icons.card_giftcard_outlined,
                title: 'El catálogo está vacío.',
              )
            else
              Column(
                children: [
                  for (final item in _vm.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: AppCard(
                        onTap: () => _edit(item.id),
                        child: Row(
                          children: [
                            IconBadge(
                              icon: isPoints
                                  ? Icons.location_on_outlined
                                  : rewardIconFor(item.values),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isPoints
                                        ? ((item.values['hours'] as String?)
                                                      ?.isNotEmpty ==
                                                  true
                                              ? item.values['hours'] as String
                                              : 'Tacho registrado')
                                        : '${item.values['cost'] ?? 0} EcoPuntos',
                                    style: TextStyle(
                                      color: palette.textMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            StatusPill(
                              label: item.enabled ? 'Activo' : 'Desactivado',
                              icon: item.enabled
                                  ? Icons.check_rounded
                                  : Icons.block_rounded,
                              highlighted: item.enabled,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class ConnectedCatalogForm extends StatefulWidget {
  const ConnectedCatalogForm({
    super.key,
    required this.repository,
    required this.kind,
    this.id,
    this.asModal = false,
  });

  final RemoteCatalogRepository repository;
  final RemoteCatalogKind kind;
  final String? id;
  final bool asModal;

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
  String _icon = 'gift';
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
    _icon = values['icon'] as String? ?? 'gift';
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
          'icon': _icon,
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
    final accepted = await confirmLocal(
      context,
      '¿Eliminar del catálogo?',
      'Si tiene historial, se desactivará para conservar los registros existentes.',
      'Eliminar',
      destructive: true,
    );
    if (!mounted || !accepted) return;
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

  Widget _buildContent(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_vm.loading || _vm.working)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.md),
            child: LinearProgressIndicator(
              semanticsLabel: 'Procesando catálogo',
            ),
          ),
        if (_vm.error case final error?) ...[
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            margin: const EdgeInsets.only(bottom: AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(error, style: TextStyle(color: scheme.onErrorContainer)),
                if (!_filled) ...[
                  const SizedBox(height: AppSpacing.xs),
                  TextButton(
                    onPressed: _vm.loading ? null : _vm.load,
                    child: const Text('Reintentar'),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_vm.missing)
          const StateMessage(
            icon: Icons.search_off,
            title: 'Este elemento ya no existe.',
          ),
        if (_filled && !_vm.missing)
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_validationError case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.sm + 4),
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        error,
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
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
                  DropdownButtonFormField<String>(
                    initialValue: _icon,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Icono de recompensa',
                    ),
                    items: [
                      if (!rewardIconOptions.containsKey(_icon))
                        DropdownMenuItem(
                          value: _icon,
                          child: const Text('Icono actual'),
                        ),
                      for (final entry in rewardIconOptions.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Row(
                            children: [
                              WebIcon(entry.value.icon),
                              const SizedBox(width: 12),
                              Flexible(child: Text(entry.value.label)),
                            ],
                          ),
                        ),
                    ],
                    onChanged: _vm.working
                        ? null
                        : (value) => setState(() => _icon = value ?? 'gift'),
                  ),
                  const SizedBox(height: AppSpacing.md),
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
                  const SizedBox(height: AppSpacing.md),
                ],
                AppCard(
                  padding: EdgeInsets.zero,
                  child: SwitchListTile(
                    title: const Text('Activo'),
                    value: _enabled,
                    onChanged: _vm.working
                        ? null
                        : (value) => setState(() => _enabled = value),
                  ),
                ),
                if (widget.id != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(color: scheme.error),
                    ),
                    onPressed: _vm.working ? null : _delete,
                    icon: const WebIcon(Icons.delete_outline),
                    label: const Text('Eliminar del catálogo'),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) {
      final title =
          '${widget.id == null ? 'Nuevo' : 'Editar'} ${_point ? 'tacho' : 'premio'}';
      final saveAction = _filled && !_vm.missing
          ? SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _vm.working ? null : _save,
                icon: _vm.working
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const WebIcon(Icons.check_rounded),
                label: Text(_vm.working ? 'Guardando…' : 'Guardar'),
              ),
            )
          : null;
      final content = _buildContent(context);
      return PopScope(
        canPop: !_vm.working,
        child: widget.asModal
            ? AppModalSheet(
                title: title,
                icon: _point
                    ? Icons.location_on_outlined
                    : Icons.card_giftcard_outlined,
                canClose: !_vm.working,
                footer: saveAction,
                child: content,
              )
            : AppPage(
                title: title,
                simulated: false,
                showBack: true,
                bottomAction: saveAction,
                children: [content],
              ),
      );
    },
  );
}
