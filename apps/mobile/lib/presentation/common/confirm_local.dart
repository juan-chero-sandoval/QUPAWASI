import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_modal_sheet.dart';

Future<bool> confirmLocal(
  BuildContext context,
  String title,
  String message,
  String action, {
  IconData icon = Icons.info_outline,
  bool destructive = false,
}) async =>
    await showAppModalSheet<bool>(
      context: context,
      builder: (sheetContext) {
        final error = Theme.of(sheetContext).colorScheme.error;
        final onError = Theme.of(sheetContext).colorScheme.onError;
        return AppModalSheet(
          title: title,
          icon: destructive ? Icons.warning_amber_rounded : icon,
          footer: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(sheetContext, false),
                  child: const Text('Volver'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: destructive
                      ? FilledButton.styleFrom(
                          backgroundColor: error,
                          foregroundColor: onError,
                        )
                      : null,
                  onPressed: () => Navigator.pop(sheetContext, true),
                  child: Text(action),
                ),
              ),
            ],
          ),
          child: Text(
            message,
            style: Theme.of(sheetContext).textTheme.bodyLarge,
          ),
        );
      },
    ) ??
    false;
