import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'router/app_router.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/in_app_notification_host.dart';

// Variables globales para compatibilidad en toda la aplicación
final ValueNotifier<ThemeMode> appThemeMode = ThemeController.themeMode;
final ValueNotifier<AppThemePreference> appThemePreference = ThemeController.preference;
final ValueNotifier<String> appLanguage = ValueNotifier('Spanish');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await AuthService.instance.initializeSupabase();
  ThemeController.init();
  runApp(const AppMercadito());
}

class AppMercadito extends StatelessWidget {
  const AppMercadito({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.themeMode,
      builder: (context, currentMode, _) {
        return MaterialApp.router(
          title: 'El Mercadito',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: currentMode,
          routerConfig: appRouter,
          builder: (context, child) {
            return InAppNotificationHost(
              navigatorKey: rootNavigatorKey,
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
    );
  }
}
