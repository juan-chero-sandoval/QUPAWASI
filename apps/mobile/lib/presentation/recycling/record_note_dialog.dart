import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_modal_sheet.dart';
import 'record_detail_view_model.dart';

Future<void> showRecordNoteModal(
  BuildContext context, {
  required RecordDetailViewModel viewModel,
  required String initialNote,
}) => showAppModalSheet<void>(
  context: context,
  builder: (_) =>
      RecordNoteDialog(viewModel: viewModel, initialNote: initialNote),
);

class RecordNoteDialog extends StatefulWidget {
  const RecordNoteDialog({
    super.key,
    required this.viewModel,
    required this.initialNote,
  });

  final RecordDetailViewModel viewModel;
  final String initialNote;

  @override
  State<RecordNoteDialog> createState() => _RecordNoteDialogState();
}

class _RecordNoteDialogState extends State<RecordNoteDialog> {
  late final controller = TextEditingController(text: widget.initialNote);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.viewModel,
    builder: (context, _) {
      final saving = widget.viewModel.isSavingNote;
      return AppModalSheet(
        title: 'Editar nota',
        subtitle: 'Solo cambia la nota.',
        icon: Icons.edit_note,
        canClose: !saving,
        footer: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final ok = await widget.viewModel.updateNote(
                          controller.text,
                        );
                        if (ok && context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                child: Text(saving ? 'Guardando…' : 'Guardar nota'),
              ),
            ),
          ],
        ),
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 200,
          minLines: 2,
          maxLines: 4,
          enabled: !saving,
          decoration: InputDecoration(
            labelText: 'Nota',
            errorText: widget.viewModel.noteError,
          ),
        ),
      );
    },
  );
}
