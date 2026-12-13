import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/screens/splash_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/router/app_router.dart';
import 'package:app_mercadito/main.dart';

void main() {
  group('SplashScreen Widget Tests', () {
    testWidgets('SplashScreen renders logo, title, tagline, and skip button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SplashScreen(),
        ),
      );

      // Verify the essential brand elements exist on screen
      expect(find.text('Accede a la frescura del campo en un clic'), findsOneWidget);
      expect(find.text('Conexión directa productor - comprador'), findsNothing);
      expect(find.text('Saltar'), findsOneWidget);
      expect(find.text('© 2026 El Mercadito S.A.'), findsOneWidget);

      // Verify official logo SVG is loaded
      final logoFinder = find.byWidgetPredicate(
        (widget) => widget is SvgPicture,
      );
      expect(logoFinder, findsOneWidget);
    });

    testWidgets('SplashScreen renders correctly in dark theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const SplashScreen(),
        ),
      );

      expect(find.text('Accede a la frescura del campo en un clic'), findsOneWidget);
      expect(find.text('Saltar'), findsOneWidget);
    });

    testWidgets('App starts at SplashScreen and transitions to LoginScreen on skip', (tester) async {
      appRouter.go('/splash');
      await tester.pumpWidget(const AppMercadito());
      await tester.pump();

      // Initially at SplashScreen
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Accede a la frescura del campo en un clic'), findsOneWidget);

      // Tapping "Saltar" navigates immediately to LoginScreen
      final skipButton = find.text('Saltar');
      expect(skipButton, findsOneWidget);
      await tester.tap(skipButton);
      await tester.pumpAndSettle();

      // Now at LoginScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Accede a la Frescura del Campo'), findsOneWidget);
      expect(find.text('Iniciar Sesión'), findsOneWidget);
    });

    testWidgets('SplashScreen automatically transitions to LoginScreen after animation completes', (tester) async {
      appRouter.go('/splash');
      await tester.pumpWidget(const AppMercadito());
      await tester.pump();

      expect(find.byType(SplashScreen), findsOneWidget);

      // Advance time for the 2600ms animation
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pumpAndSettle();

      // Successfully transitioned to LoginScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Accede a la Frescura del Campo'), findsOneWidget);
    });

    testWidgets('LoginScreen displays official El Mercadito and vector Google logo in light and dark modes', (tester) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            themeMode: mode,
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            home: const LoginScreen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Accede a la Frescura del Campo'), findsOneWidget);
        expect(find.text('Iniciar con Google'), findsOneWidget);

        final googleLogoFinder = find.byKey(const Key('google_login_logo_svg'));
        expect(googleLogoFinder, findsOneWidget);

        final googleLogo = tester.widget<SvgPicture>(googleLogoFinder);
        expect(googleLogo.width, 24);
        expect(googleLogo.height, 24);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
