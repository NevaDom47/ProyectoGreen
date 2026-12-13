import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/screens/forgot_password_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';

Widget _buildRouterApp({ThemeMode themeMode = ThemeMode.light}) {
  final router = GoRouter(
    initialLocation: '/forgot-password',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
    ],
  );
  return MaterialApp.router(
    themeMode: themeMode,
    theme: ThemeData.light(),
    darkTheme: ThemeData.dark(),
    routerConfig: router,
  );
}

void main() {
  group('ForgotPasswordScreen Username & Email Recovery Tests', () {
    testWidgets('Email method validates email and advances to OTP code verification step',
        (WidgetTester tester) async {
      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      expect(find.text('Método de recuperación'), findsOneWidget);
      expect(find.text('Enviar código de verificación'), findsOneWidget);
      expect(find.byKey(const Key('forgot_new_password_input')), findsNothing);

      // Invalid email shows error
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'no-es-correo',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot_submit_button')));
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Por favor ingresa un correo electrónico válido.'),
        findsOneWidget,
      );

      // Valid email advances to OTP code step
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'maria@campo.do',
      );
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Verificar código'), findsWidgets);
      expect(
        find.textContaining('maria@campo.do', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('Username method shows password fields right there and resets password directly without OTP',
        (WidgetTester tester) async {
      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      // Switch listbox to Nombre de usuario
      await tester.tap(find.byKey(const Key('forgot_method_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nombre de usuario').last);
      await tester.pumpAndSettle();

      // Password fields and Restablecer Contraseña button appear immediately
      expect(find.byKey(const Key('forgot_new_password_input')), findsOneWidget);
      expect(
        find.byKey(const Key('forgot_confirm_password_input')),
        findsOneWidget,
      );
      expect(find.text('Restablecer Contraseña'), findsOneWidget);
      expect(find.text('0/15'), findsOneWidget);

      // Sanitizes spaces/symbols and caps at 15 chars
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'juan perez!@#12345',
      );
      await tester.pumpAndSettle();
      final credField = tester.widget<TextField>(
        find.byKey(const Key('forgot_credential_input')),
      );
      expect(credField.controller?.text, 'juanperez12345');
      expect(find.text('14/15'), findsOneWidget);

      // Validates min 4 chars + password mismatch
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'abc',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_new_password_input')),
        'password123',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_confirm_password_input')),
        'otra_clave',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot_submit_button')));
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('El nombre de usuario debe tener al menos 4 caracteres.'),
        findsOneWidget,
      );
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);

      // Valid username and matching passwords reset directly to success step
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'agro_juan_01',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_confirm_password_input')),
        'password123',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot_submit_button')));
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('¡Contraseña restablecida!'), findsOneWidget);
      expect(find.text('Verificar código'), findsNothing);
    });

    testWidgets('Username reset layout renders without overflow on 320x640 dark mode',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildRouterApp(themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('forgot_method_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nombre de usuario').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('forgot_new_password_input')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
