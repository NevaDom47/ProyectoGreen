import 'package:app_mercadito/screens/two_factor_auth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  Widget buildTestApp({ThemeMode themeMode = ThemeMode.light}) {
    final router = GoRouter(
      initialLocation: '/2fa-config',
      routes: [
        GoRoute(
          path: '/2fa-config',
          builder: (context, state) => const TwoFactorAuthScreen(),
        ),
        GoRoute(
          path: '/2fa-sms',
          builder: (context, state) => const Scaffold(body: Text('SMS_ROUTE')),
        ),
        GoRoute(
          path: '/2fa-email',
          builder: (context, state) => const Scaffold(body: Text('EMAIL_ROUTE')),
        ),
        GoRoute(
          path: '/2fa-authenticator',
          builder: (context, state) => const Scaffold(body: Text('APP_ROUTE')),
        ),
      ],
    );

    return MaterialApp.router(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }

  group('TwoFactorAuthScreen', () {
    testWidgets('muestra SMS y App inactivas y selecciona Correo electrónico por defecto', (tester) async {
      await tester.pumpWidget(buildTestApp(themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();

      expect(find.text('Mensaje de texto (SMS)'), findsOneWidget);
      expect(find.text('Correo electrónico'), findsOneWidget);
      expect(find.text('App de autenticación'), findsOneWidget);
      expect(find.text('Próximamente'), findsNWidgets(2));

      // Tocar las opciones inactivas no debe cambiar el destino al continuar
      await tester.tap(find.text('Mensaje de texto (SMS)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App de autenticación'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('CONTINUAR'));
      await tester.pumpAndSettle();

      expect(find.text('EMAIL_ROUTE'), findsOneWidget);
      expect(find.text('SMS_ROUTE'), findsNothing);
      expect(find.text('APP_ROUTE'), findsNothing);
    });

    testWidgets('renderiza sin errores en modo claro', (tester) async {
      await tester.pumpWidget(buildTestApp(themeMode: ThemeMode.light));
      await tester.pumpAndSettle();

      expect(find.text('Opcion 2FA'), findsOneWidget);
      expect(find.text('CONTINUAR'), findsOneWidget);
    });
  });
}
