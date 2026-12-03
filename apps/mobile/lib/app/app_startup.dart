import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Keeps initialization errors recoverable without deleting local data.
class AppStartup extends StatefulWidget {
  const AppStartup({super.key, required this.load});

  final Future<Widget> Function() load;

  @override
  State<AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<AppStartup> {
  late Future<Widget> _loading = Future.sync(widget.load);

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
    future: _loading,
    builder: (context, snapshot) {
      if (snapshot.hasData) return snapshot.data!;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child:
                    snapshot.connectionState == ConnectionState.done &&
                        snapshot.hasError
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'No se pudo abrir Q’UPA WASI. Tus datos no se han borrado.',
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => setState(() {
                              _loading = Future.sync(widget.load);
                            }),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(
                        semanticsLabel: 'Abriendo Q’UPA WASI',
                      ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
