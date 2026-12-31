import 'package:material_ui/material_ui.dart';

import 'core/theme/theme.dart';
import 'features/auth/cashew_app_controller.dart';
import 'features/auth/server_setup_auth_screen.dart';
import 'features/shell/cashew_main_shell.dart';

class CashewApp extends StatelessWidget {
  const CashewApp({super.key, required this.controller});

  final CashewAppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          key: ValueKey(controller.isAuthenticated),
          title: '金小满',
          debugShowCheckedModeBanner: false,
          theme: CashewTheme.light(),
          darkTheme: CashewTheme.dark(),
          themeMode: controller.themePreference.themeMode,
          scrollBehavior: const _CashewScrollBehavior(),
          home: _buildHome(),
        );
      },
    );
  }

  Widget _buildHome() {
    if (controller.isInitializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!controller.isAuthenticated) {
      return ServerSetupAuthScreen(controller: controller);
    }
    return CashewMainShell(controller: controller);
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
