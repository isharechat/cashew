import 'package:material_ui/material_ui.dart';

import 'core/storage/storage.dart';
import 'core/theme/theme.dart';
import 'features/auth/cashew_app_controller.dart';
import 'features/auth/server_setup_auth_screen.dart';
import 'features/shell/cashew_main_shell.dart';

class CashewApp extends StatefulWidget {
  const CashewApp({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<CashewApp> createState() => _CashewAppState();
}

class _CashewAppState extends State<CashewApp> {
  static final ThemeData _lightTheme = CashewTheme.light();
  static final ThemeData _darkTheme = CashewTheme.dark();

  late bool _isInitializing;
  late bool _isAuthenticated;
  late AppThemePreference _themePreference;

  @override
  void initState() {
    super.initState();
    _syncSnapshot();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(CashewApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _syncSnapshot();
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _syncSnapshot() {
    _isInitializing = widget.controller.isInitializing;
    _isAuthenticated = widget.controller.isAuthenticated;
    _themePreference = widget.controller.themePreference;
  }

  void _onControllerChanged() {
    final nextInit = widget.controller.isInitializing;
    final nextAuth = widget.controller.isAuthenticated;
    final nextTheme = widget.controller.themePreference;
    if (nextInit != _isInitializing ||
        nextAuth != _isAuthenticated ||
        nextTheme != _themePreference) {
      setState(() {
        _isInitializing = nextInit;
        _isAuthenticated = nextAuth;
        _themePreference = nextTheme;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      key: ValueKey(_isAuthenticated),
      title: '金小满',
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: _themePreference.themeMode,
      scrollBehavior: const _CashewScrollBehavior(),
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    if (_isInitializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_isAuthenticated) {
      return ServerSetupAuthScreen(controller: widget.controller);
    }
    return CashewMainShell(controller: widget.controller);
  }
}

class _CashewScrollBehavior extends MaterialScrollBehavior {
  const _CashewScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (getPlatform(context) != TargetPlatform.android) {
      return super.buildOverscrollIndicator(context, child, details);
    }
    if (MediaQuery.disableAnimationsOf(context)) return child;

    final colors = context.cashewColors;
    // Paint the feedback over the edge without transforming the viewport.
    return GlowingOverscrollIndicator(
      axisDirection: details.direction,
      color: Color.lerp(colors.canvas, colors.brandText, 0.55)!,
      child: child,
    );
  }
}
