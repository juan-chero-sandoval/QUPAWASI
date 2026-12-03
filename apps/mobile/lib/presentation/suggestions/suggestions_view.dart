import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/dependencies.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/state_message.dart';
import '../common/confirm_local.dart';
import '../recycling/record_format.dart';
import 'suggestions_view_model.dart';

class SuggestionsView extends StatelessWidget {
  const SuggestionsView({super.key});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        SuggestionsViewModel(context.read<AppDependencies>().local.suggestions),
    child: const _SuggestionsBody(),
  );
}

class _SuggestionsBody extends StatefulWidget {
  const _SuggestionsBody();
  @override
  State<_SuggestionsBody> createState() => _SuggestionsBodyState();
}

class _SuggestionsBodyState extends State<_SuggestionsBody> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SuggestionsViewModel>();
    final palette = AppPalette.of(context);
    return AppPage(
      title: 'Sugerencias',
      showBack: true,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _text,
                minLines: 3,
                maxLines: 6,
                maxLength: 500,
                enabled: !vm.busy,
                decoration: InputDecoration(
                  labelText: 'Mensaje local',
                  helperText: 'Entre 5 y 500 caracteres',
                  errorText: vm.fieldError,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: vm.busy
                    ? null
                    : () async {
                        final saved = await vm.save(_text.text);
                        if (context.mounted && saved) {
                          _text.clear();
                          AppToast.success(
                            context,
                            'Guardada en este dispositivo',
                          );
                        }
                      },
                child: const Text('Guardar localmente'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (vm.loading)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (vm.error != null)
          StateMessage(
            icon: Icons.error_outline,
            title: 'No se pudo cargar',
            message: vm.error!,
            actionLabel: 'Reintentar',
            onAction: vm.busy ? null : vm.load,
          ),
        if (!vm.loading && vm.error == null && vm.items.isEmpty)
          const StateMessage(
            icon: Icons.inbox_outlined,
            title: 'Aún no tienes sugerencias locales.',
          ),
        for (final item in vm.items)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm + 4),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(item.message),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    RecordFormat.dateTime(context, item.createdAt),
                    style: TextStyle(color: palette.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: AppSpacing.sm + 4),
                  OutlinedButton(
                    onPressed: vm.busy
                        ? null
                        : () async {
                            if (await confirmLocal(
                              context,
                              'Eliminar sugerencia',
                              item.message,
                              'Eliminar',
                              destructive: true,
                            )) {
                              await vm.delete(item.id);
                            }
                          },
                    child: const Text('Eliminar sugerencia'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
