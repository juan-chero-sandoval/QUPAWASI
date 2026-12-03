import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../presentation/common/connection_view_model.dart';

/// Only an actual connectivity failure needs a persistent status label.
class ConnectionStatusChip extends StatelessWidget {
  const ConnectionStatusChip({super.key});
  @override
  Widget build(BuildContext context) {
    final offline =
        context.watch<ConnectionViewModel?>()?.state == InternetState.offline;
    if (!offline) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: const Chip(
        avatar: Icon(Icons.wifi_off_rounded, size: 16),
        label: Text('Sin conexión'),
      ),
    );
  }
}
