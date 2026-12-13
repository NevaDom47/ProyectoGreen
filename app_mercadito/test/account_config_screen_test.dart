import 'package:app_mercadito/screens/account_config_screen.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountConfigScreen Widget Tests', () {
    testWidgets('renders read-only avatar without edit icon or avatar-change action in Light & Dark themes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const AccountConfigScreen(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Configuración de cuenta'), findsOneWidget);
        expect(find.text('Mateo Estrada'), findsWidgets);
        expect(find.byType(CircleAvatar), findsOneWidget);

        // No pencil edit button or edit avatar action allowed
        expect(find.byIcon(Icons.edit), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);

        // Tapping the display avatar must not open any snackbar or edit dialog
        await tester.tap(find.byType(CircleAvatar));
        await tester.pumpAndSettle();
        expect(find.textContaining('avatar'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
