import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'screens/dashboard.screen.dart';
import 'services/backend.process.dart';
import 'package:path/path.dart' as p;

final backendManager = BackendProcessManager();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Auto-spawn token_backend.exe silently in the background
  await backendManager.startIfNeeded();

  // 2. Configure desktop window behavior
  await windowManager.ensureInitialized();
  const windowOptions = WindowOptions(
    size: Size(1280, 820),
    minimumSize: Size(960, 640),
    center: true,
    title: 'Token Counter — LM Studio Telemetry',
  );

  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(const ProviderScope(child: TokenCounterApp()));
}

class TokenCounterApp extends StatefulWidget {
  const TokenCounterApp({super.key});

  @override
  State<TokenCounterApp> createState() => _TokenCounterAppState();
}

class _TokenCounterAppState extends State<TokenCounterApp>
    with WindowListener, TrayListener {
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    _initSystemTray();
  }

  Future<void> _initSystemTray() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final iconPath = Platform.isWindows
        ? p.join(exeDir, 'data', 'flutter_assets', 'assets', 'app_icon.ico')
        : 'assets/app_icon.png';

    await trayManager.setIcon(iconPath);
    await trayManager.setToolTip('Token Counter — LM Studio Telemetry');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show_window', label: 'Open Dashboard'),
          MenuItem.separator(),
          MenuItem(key: 'quit_app', label: 'Quit Token Counter'),
        ],
      ),
    );
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  // Intercept the top-right 'X' button -> hide to tray instead of killing tracking
  @override
  Future<void> onWindowClose() async {
    await windowManager.hide();
  }

  @override
  void onTrayIconMouseDown() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() async {
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    if (menuItem.key == 'show_window') {
      await windowManager.show();
      await windowManager.focus();
    } else if (menuItem.key == 'quit_app') {
      await backendManager.stop();
      await trayManager.destroy();
      await windowManager.destroy();
      exit(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Token Counter — LM Studio Telemetry',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF6366F1),
        scaffoldBackgroundColor: const Color(0xFF0F1117),
        cardTheme: CardThemeData(
          color: const Color(0xFF181B24),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
      ),
      home: const DashboardScreen(),
    );
  }
}