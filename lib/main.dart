import 'package:flutter/material.dart';

import 'state/obd_app_controller.dart';
import 'ui/app_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ForLimsObdApp());
}

class ForLimsObdApp extends StatefulWidget {
  const ForLimsObdApp({super.key, this.controller});

  final ObdAppController? controller;

  @override
  State<ForLimsObdApp> createState() => _ForLimsObdAppState();
}

class _ForLimsObdAppState extends State<ForLimsObdApp> {
  late final ObdAppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ObdAppController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF00B4D8),
      brightness: Brightness.dark,
    );

    return MaterialApp(
      title: 'ForLims OBD-II',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
        ),
      ),
      home: AppShell(controller: _controller),
    );
  }
}
